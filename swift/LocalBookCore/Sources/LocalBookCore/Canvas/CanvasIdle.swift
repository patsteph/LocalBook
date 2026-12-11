import Foundation

/// What the map does while its owner is away (the old canvas_idle_research): draws the confident connections it
/// found as curator edges, a few per pass, and looks one gap up on the web, one per pass, with a long cool-down. The
/// choices are made here, pure and tested; the clock, the idle check and the network live in the engine.
///
/// Offline-first: nothing here needs the network. The web lookup is the engine's, is optional, and skips when it
/// gets nothing back.
public enum CanvasIdle {
    /// A connection the pass may draw on its own: the old IDLE_MIN_SCORE.
    public static let minScore = 0.65
    /// At most this many new connections per notebook per pass (the old MAX_NEW_EDGES_PER_NB).
    public static let maxNewEdges = 4
    /// One pass per half hour, the first after ten minutes of quiet; web research only after half an hour away,
    /// and then at most every three hours (the old RESEARCH_COOLDOWN_S).
    public static let passEvery: TimeInterval = 1_800
    public static let quietBeforeConnections: TimeInterval = 600
    public static let awayBeforeResearch: TimeInterval = 1_800
    public static let researchCooldown: TimeInterval = 3 * 3_600
    public static let maxResults = 3
    public static let origin = "idle_research"

    static func joinedPairs(_ edges: [CanvasEdge]) -> Set<String> {
        Set(edges.filter { $0.state != "candidate" }.map { [$0.source, $0.target].sorted().joined(separator: "|") })
    }

    /// The connections to draw this pass: the strongest candidates at or above `minScore`, between nodes still on the
    /// map, not already joined, at most `maxNewEdges`, as dashed curator edges that say where they came from.
    public static func curatorEdges(candidates: [CanvasCandidates.Candidate], layout: CanvasLayout, now: Date = Date()) -> [CanvasEdge] {
        let ids = Set(layout.nodes.map(\.id))
        var joined = joinedPairs(layout.edges)
        var out: [CanvasEdge] = []
        for c in candidates.sorted(by: { $0.score > $1.score || ($0.score == $1.score && $0.id < $1.id) }) where c.score >= minScore {
            guard ids.contains(c.a), ids.contains(c.b) else { continue }
            let key = [c.a, c.b].sorted().joined(separator: "|")
            guard !joined.contains(key) else { continue }
            joined.insert(key)
            out.append(CanvasEdge(source: c.a, target: c.b, state: "curator", label: c.label,
                                  meta: ["origin": origin, "score": String(format: "%.2f", c.score)], createdAt: CanvasStore.stamp(now)))
            if out.count >= maxNewEdges { break }
        }
        return out
    }

    /// The node a researched edge should point to from `id`: its strongest candidate partner at or above `minScore`.
    public static func bestPartner(for id: String, candidates: [CanvasCandidates.Candidate]) -> (id: String, score: Double)? {
        candidates.filter { ($0.a == id || $0.b == id) && $0.score >= minScore }
            .max { $0.score < $1.score || ($0.score == $1.score && $0.id > $1.id) }
            .map { ($0.a == id ? $0.b : $0.a, $0.score) }
    }

    /// The gap to look up this pass: the first (most recent) gap whose question is on the map and has not been
    /// researched yet. Returns the gap and its node.
    public static func nextGap(_ gaps: [CanvasGaps.Gap], layout: CanvasLayout) -> (gap: CanvasGaps.Gap, node: CanvasNode)? {
        for g in gaps {
            guard let n = layout.node(CanvasNode.derivedId(refType: "exploration_query", refId: g.refId)) else { continue }
            if n.snapshot.metadata?.researchInsight != nil { continue }
            if layout.edges.contains(where: { $0.state == "researched" && ($0.source == n.id || $0.target == n.id) }) { continue }
            return (g, n)
        }
        return nil
    }

    /// With no gap to research: the loose question (no card yet, nothing found for it before) that leans most
    /// towards something that IS in a card, so a lookup can say what joins them.
    public static func topOrphan(layout: CanvasLayout, candidates: [CanvasCandidates.Candidate]) -> (node: CanvasNode, partner: String, score: Double)? {
        let orphans = Set(layout.nodes.filter { $0.kind == CanvasNode.chatKind && $0.topicId == nil && $0.snapshot.metadata?.researchInsight == nil }.map(\.id))
        var best: (node: CanvasNode, partner: String, score: Double)?
        for c in candidates where c.score >= minScore {
            let aIn = orphans.contains(c.a), bIn = orphans.contains(c.b)
            guard aIn != bIn, let n = layout.node(aIn ? c.a : c.b) else { continue }      // exactly one loose end
            let partner = aIn ? c.b : c.a
            guard layout.node(partner)?.topicId != nil else { continue }                  // the other end sits in a card
            if best == nil || c.score > best!.score { best = (n, partner, c.score) }
        }
        return best
    }

    /// The query for a lookup: the question itself, trimmed to a search-engine length.
    public static func query(for question: String) -> String {
        let q = question.replacingOccurrences(of: "@research", with: "").replacingOccurrences(of: "@curator", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(q.prefix(200))
    }

    /// One line from a hit: "title — snippet", at most 280 characters (the old insight).
    public static func insight(title: String, snippet: String) -> String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines), s = snippet.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = s.isEmpty ? t : (t.isEmpty ? s : t + " — " + s)
        return line.count > 280 ? String(line.prefix(279)) + "…" : line
    }

    /// The edge a lookup draws: from the question to the node it points at, carrying what was found.
    public static func researchedEdge(from node: String, to partner: String, insight: String, url: String, query: String, reason: String, now: Date = Date()) -> CanvasEdge {
        CanvasEdge(id: CanvasEdge.pairId(node, partner, "researched"), source: node, target: partner, state: "researched", label: "researched",
                   meta: ["origin": origin, "insight": insight, "url": url, "query": query, "reason": reason], createdAt: CanvasStore.stamp(now))
    }

    /// Writes a lookup's finding onto its node, so the chip can show it.
    public static func noting(_ layout: CanvasLayout, node id: String, insight: String, url: String) -> CanvasLayout {
        var out = layout
        guard let i = out.nodes.firstIndex(where: { $0.id == id }) else { return out }
        var meta = out.nodes[i].snapshot.metadata ?? CanvasNode.Meta()
        meta.researchInsight = insight; meta.researchUrl = url
        out.nodes[i].snapshot.metadata = meta
        out.nodes[i].updatedAt = CanvasStore.stamp()
        return out
    }
}
