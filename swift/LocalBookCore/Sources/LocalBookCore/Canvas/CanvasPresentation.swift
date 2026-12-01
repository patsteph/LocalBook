import Foundation

/// How the map reads: the facts the old Journey Canvas derived from the whole layout and drew on each chip and card,
/// and the two reversible lenses (collapsed cards, a time window) that hide without removing. Pure, so it is tested.
public enum CanvasPresentation {
    // MARK: the edge language (the old journey-canvas spec, one entry per state)

    public struct EdgeStyle: Sendable, Hashable {
        public let state: String
        public let label: String          // the legend's word for it
        public let hex: String            // the old app's stroke colour
        public let width: Double
        public let dash: [Double]
        public let directed: Bool         // an arrow at the target: made-from and researched point somewhere
        public let animated: Bool
    }
    public static let edgeStyles: [EdgeStyle] = [
        EdgeStyle(state: "candidate", label: "Candidate", hex: "#f59e0b", width: 1.5, dash: [4, 4], directed: false, animated: true),
        EdgeStyle(state: "provenance", label: "Made-from", hex: "#06b6d4", width: 1.5, dash: [], directed: true, animated: false),
        EdgeStyle(state: "user", label: "Yours", hex: "#8b5cf6", width: 2.75, dash: [], directed: false, animated: false),
        EdgeStyle(state: "curator", label: "Curator", hex: "#c4b5fd", width: 1.5, dash: [6, 4], directed: false, animated: false),
        EdgeStyle(state: "researched", label: "Researched", hex: "#f43f5e", width: 2, dash: [], directed: true, animated: false),
        EdgeStyle(state: "tension", label: "Disagree", hex: "#ea580c", width: 2, dash: [2, 3], directed: false, animated: false),
    ]
    public static func style(for state: String) -> EdgeStyle { edgeStyles.first { $0.state == state } ?? edgeStyles[2] }

    /// What an edge says on the map: a researched edge's insight, else its label; made-from edges stay quiet.
    public static func caption(_ e: CanvasEdge) -> String {
        if e.state == "researched", let insight = e.meta["insight"], !insight.isEmpty { return insight }
        if e.state == "provenance" { return "" }
        if e.state == "tension" { return e.meta["severity"].map { $0.isEmpty ? "disagree" : $0 } ?? (e.label.isEmpty ? "disagree" : e.label) }
        return e.label
    }

    // MARK: the chip language (mirrors Studio's accents one for one)

    public struct ChipLook: Sendable, Hashable { public let label: String; public let hex: String; public let playable: Bool }
    public static func look(refType: String?, studioKind: String?, insightKind: String?) -> ChipLook {
        switch studioKind ?? refType ?? "" {
        case "audio": return ChipLook(label: "Podcast", hex: "#22c55e", playable: true)
        case "video": return ChipLook(label: "Video", hex: "#f43f5e", playable: true)
        case "quiz": return ChipLook(label: "Quiz", hex: "#f59e0b", playable: false)
        case "cards": return ChipLook(label: "Flashcards", hex: "#14b8a6", playable: false)
        case "visual": return ChipLook(label: "Visual", hex: "#a855f7", playable: false)
        case "infographic": return ChipLook(label: "Infographic", hex: "#e0503a", playable: false)
        case "document", "doc": return ChipLook(label: "Document", hex: "#3b82f6", playable: false)
        case "source": return ChipLook(label: "Source", hex: "#94a3b8", playable: false)
        case "note": return ChipLook(label: "Note", hex: "#eab308", playable: false)
        case "insight": return ChipLook(label: insightKind.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "Insight", hex: "#8b5cf6", playable: false)
        case "canvas_answer": return ChipLook(label: "Answer", hex: "#94a3b8", playable: false)
        case "exploration_query", "chat_turn": return ChipLook(label: "Question", hex: "#94a3b8", playable: false)
        default:
            let t = (refType ?? "Item").replacingOccurrences(of: "_", with: " ")
            return ChipLook(label: t.prefix(1).uppercased() + t.dropFirst(), hex: "#9ca3af", playable: false)
        }
    }

    // MARK: recency

    /// Newer things read stronger; older ones fade toward 0.4 over 45 days (the old recency tint).
    public static func recency(_ createdAt: String?, now: Date = Date()) -> Double {
        guard let createdAt, let t = date(createdAt) else { return 1 }
        let ageDays = now.timeIntervalSince(t) / 86_400
        return max(0.4, min(1, 1 - ageDays / 45 * 0.6))
    }

    /// Reads the stamps both apps write (with or without fractional seconds).
    public static func date(_ s: String) -> Date? {
        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: s) { return d }
        let fraction = ISO8601DateFormatter(); fraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = fraction.date(from: s) { return d }
        // Python writes six fractional digits; trim to three.
        let trimmed = s.replacingOccurrences(of: #"(\.\d{3})\d+"#, with: "$1", options: .regularExpression)
        return fraction.date(from: trimmed) ?? iso.date(from: trimmed)
    }

    // MARK: the time lens

    public struct TimeWindow: Sendable, Hashable, Identifiable {
        public let label: String
        public let seconds: TimeInterval?       // nil shows everything
        public var id: String { label }
    }
    public static let timeWindows: [TimeWindow] = [
        TimeWindow(label: "All", seconds: nil), TimeWindow(label: "24h", seconds: 86_400), TimeWindow(label: "7d", seconds: 7 * 86_400), TimeWindow(label: "30d", seconds: 30 * 86_400),
    ]

    /// The threads outside the window (cards are never hidden by time; an empty card just stands empty).
    public static func outsideWindow(_ layout: CanvasLayout, seconds: TimeInterval?, now: Date = Date()) -> Set<String> {
        guard let seconds else { return [] }
        let cutoff = now.addingTimeInterval(-seconds)
        return Set(layout.threads.filter { n in
            guard let s = n.createdAt, let d = date(s) else { return false }
            return d < cutoff
        }.map(\.id))
    }

    /// Everything the lenses hide: threads in collapsed cards, threads outside the time window, and the edges that
    /// touch a hidden node.
    public static func hidden(_ layout: CanvasLayout, collapsed: Set<String>, window seconds: TimeInterval?, now: Date = Date()) -> (nodes: Set<String>, edges: Set<String>) {
        var nodes = outsideWindow(layout, seconds: seconds, now: now)
        for n in layout.threads where n.topicId.map({ collapsed.contains($0) }) ?? false { nodes.insert(n.id) }
        let edges = Set(layout.edges.filter { nodes.contains($0.source) || nodes.contains($0.target) }.map(\.id))
        return (nodes, edges)
    }

    // MARK: what the layout already says

    /// Each card's threads in reading order (row-major by position, which is how the populate placed them: by time),
    /// as "3 of 7"; a card of one thread gets no number.
    public static func ranks(_ layout: CanvasLayout) -> [String: (index: Int, total: Int)] {
        var out: [String: (index: Int, total: Int)] = [:]
        for card in layout.topicCards {
            let members = layout.members(of: card.id).sorted { a, b in a.y != b.y ? a.y < b.y : a.x < b.x }
            guard members.count >= 2 else { continue }
            for (i, m) in members.enumerated() { out[m.id] = (i + 1, members.count) }
        }
        return out
    }

    /// What kinds of thing each card holds, biggest group first, so a collapsed card still says "two questions, a
    /// podcast and a document".
    public static func composition(_ layout: CanvasLayout) -> [String: [(refType: String, count: Int)]] {
        var out: [String: [(refType: String, count: Int)]] = [:]
        for card in layout.topicCards {
            var counts: [String: Int] = [:]
            for m in layout.members(of: card.id) { counts[m.snapshot.metadata?.studioKind ?? m.refType ?? m.kind, default: 0] += 1 }
            out[card.id] = counts.map { (refType: $0.key, count: $0.value) }.sorted { $0.count != $1.count ? $0.count > $1.count : $0.refType < $1.refType }
        }
        return out
    }

    /// The candidate dots a chip wears: its suggested partners, strongest first, skipping pairs already joined.
    public static func dots(for nodeId: String, candidates: [CanvasCandidates.Candidate], edges: [CanvasEdge]) -> [CanvasCandidates.Candidate] {
        let joined = Set(edges.filter { $0.state != "candidate" }.map { [$0.source, $0.target].sorted().joined(separator: "|") })
        return candidates.filter { c in
            (c.a == nodeId || c.b == nodeId) && !joined.contains([c.a, c.b].sorted().joined(separator: "|"))
        }.sorted { $0.score > $1.score }
    }

    /// What is on the journey but not yet on the map: the number the Refresh button shows.
    public static func pending(turns: [JourneyTurn], artifactIds: [String], layout: CanvasLayout) -> Int {
        let have = Set(layout.nodes.map(\.id))
        var n = 0
        for t in turns where CanvasPopulate.isLearning(t.question) && !have.contains(CanvasNode.derivedId(refType: "exploration_query", refId: t.id)) && !have.contains(CanvasNode.derivedId(refType: "canvas_answer", refId: t.id)) { n += 1 }
        for id in artifactIds where !layout.nodes.contains(where: { $0.refId == id && $0.kind == CanvasNode.artifactKind }) { n += 1 }
        return n
    }

    /// Where a card's next free slot is (rows of three below what is inside), for a chip that joins it.
    public static func nextSlot(in card: CanvasNode, members: [CanvasNode]) -> (x: Double, y: Double) {
        let cols = 3
        let slot = members.count
        return (card.x + CanvasPopulate.cardPadding + Double(slot % cols) * (CanvasPopulate.chipWidth + CanvasPopulate.chipGap),
                card.y + 36 + CanvasPopulate.cardPadding + Double(slot / cols) * (CanvasPopulate.chipHeight + CanvasPopulate.chipGap))
    }
}
