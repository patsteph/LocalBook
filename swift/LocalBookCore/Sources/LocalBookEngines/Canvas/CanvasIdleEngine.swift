import Foundation
import LocalBookCore
import Observation
#if os(macOS)
import CoreGraphics
#endif

extension Notification.Name {
    /// The away-time pass changed a notebook's map; `userInfo["notebook"]` is its id. An open Canvas reloads.
    public static let canvasEnriched = Notification.Name("LocalBook.canvasEnriched")
}

/// The Canvas's away-time job (the old canvas_idle_research), as a feature of the map: while the Mac is quiet it draws
/// the connections it is confident about, a few per notebook per pass; while its owner is away for longer it looks ONE
/// gap up on the web per pass and writes what it found on the map. Everything but the lookup is local; the lookup
/// uses the site search the Research agent already has, is bounded by its timeout, and simply finds nothing offline.
/// The pass never throws, never blocks the app, and yields when the user comes back.
@MainActor @Observable
public final class CanvasIdleEngine {
    public struct Report: Sendable, Hashable {
        public var when: Date
        public var connections: Int
        public var researched: String?       // the question that was looked up, when one was
        public var note: String?             // why nothing was drawn, when nothing was
        public init(when: Date, connections: Int, researched: String? = nil, note: String? = nil) {
            self.when = when; self.connections = connections; self.researched = researched; self.note = note
        }
    }

    /// What the last pass did for each notebook (the inspector tells the user).
    public private(set) var reports: [String: Report] = [:]
    public private(set) var lastPass: Date?
    public private(set) var running = false
    private var timer: Timer?
    private weak var library: LibraryModel?
    private static let cooldownKey = "canvas.idle.lastResearch"

    public init() {}

    // MARK: schedule

    /// Starts the clock: every ten minutes the pass asks whether the Mac has been quiet long enough.
    public func startSchedule(library: LibraryModel) {
        self.library = library
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in Task { @MainActor in await self?.runDue() } }
    }

    /// Seconds since the user last touched the Mac; nil where that cannot be known (then the pass never runs).
    nonisolated public static func secondsIdle() -> TimeInterval? {
        #if os(macOS)
        let kinds: [CGEventType] = [.mouseMoved, .leftMouseDown, .rightMouseDown, .keyDown, .scrollWheel]
        return kinds.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min()
        #else
        return nil
        #endif
    }

    /// The pass now, as if the Mac had been quiet for `idle` seconds (the inspector's button; a test without the wait).
    /// The user is at the keyboard when they press the button, so this pass does not yield to them.
    public func runNow(idle: TimeInterval = CanvasIdle.awayBeforeResearch) async { await pass(idle: idle, force: true) }

    /// One line on where the clock stands, for the inspector.
    public var standing: String {
        guard Agents.schedulesRunHere else { return "Schedules run on the paired Mac, not here (Settings › Sync)." }
        guard let idle = Self.secondsIdle() else { return "The Mac cannot say how long it has been quiet, so the pass never runs by itself." }
        let quiet = Int(idle), need = Int(CanvasIdle.quietBeforeConnections)
        let last = lastPass.map { "last pass " + $0.formatted(date: .omitted, time: .shortened) } ?? "no pass yet"
        return "Quiet \(quiet) s of the \(need) s needed · checks every 10 min · \(last)."
    }

    public func runDue() async {
        guard Agents.schedulesRunHere, !running, let idle = Self.secondsIdle(), idle >= CanvasIdle.quietBeforeConnections else { return }
        if let lastPass, Date().timeIntervalSince(lastPass) < CanvasIdle.passEvery { return }
        await pass(idle: idle)
    }

    // MARK: a pass

    /// One pass over every notebook that has a map. `idle` says how long the Mac has been quiet; research needs the
    /// longer away-time and the cool-down. `lookup` is the web half, swappable for tests; nil skips it.
    public func pass(idle: TimeInterval, now: Date = Date(), force: Bool = false,
                     lookup: ((String) async -> [SiteSearch.Result])? = CanvasIdleEngine.webLookup) async {
        guard !running else { return }
        running = true; lastPass = now
        defer { running = false }
        let all = library?.notebooks.map(\.id) ?? []
        let notebooks = all.filter { FileManager.default.fileExists(atPath: CanvasStore.url(notebook: $0).path) }
        if force { for id in all where !notebooks.contains(id) { reports[id] = Report(when: now, connections: 0, note: "no map built yet (Refresh the Canvas first)") } }
        let lastResearch = UserDefaults.standard.object(forKey: Self.cooldownKey) as? Date ?? .distantPast
        var mayResearch = lookup != nil && idle >= CanvasIdle.awayBeforeResearch && now.timeIntervalSince(lastResearch) >= CanvasIdle.researchCooldown
        for id in notebooks {
            // The user came back: leave the rest for the next quiet spell (not when they asked for this pass).
            if !force, let nowIdle = Self.secondsIdle(), nowIdle < CanvasIdle.quietBeforeConnections { break }
            var layout = CanvasStore.load(notebook: id)
            guard layout.threads.count >= 2 else { reports[id] = Report(when: now, connections: 0, note: "fewer than two things on the map"); continue }
            let vectors = CanvasEngine.loadVectors(notebook: id)
            let candidates = CanvasEngine.candidates(for: layout, vectors: vectors, notebook: id)
            let drawn = CanvasIdle.curatorEdges(candidates: candidates, layout: layout, now: now)
            for e in drawn { layout.upsert(e) }
            var researched: String?
            if mayResearch, let lookup {
                if let found = await research(&layout, notebook: id, candidates: candidates, lookup: lookup) {
                    researched = found; mayResearch = false
                    UserDefaults.standard.set(now, forKey: Self.cooldownKey)
                }
            }
            guard !drawn.isEmpty || researched != nil else {
                let note: String
                if let best = candidates.map(\.score).max() {
                    note = "no pair at or above \(Int(CanvasIdle.minScore * 100)) % that is not already joined (best \(SafeMath.percent(best)) %)"
                } else if vectors.isEmpty {
                    note = "the map has no vectors yet (open the Canvas and Refresh, then run again)"
                } else {
                    note = "no pair scored above \(Int(CanvasCandidates.minScore * 100)) % (\(layout.threads.count) things, \(vectors.count) with vectors)"
                }
                reports[id] = Report(when: now, connections: 0, note: note)
                continue
            }
            CanvasStore.save(layout, notebook: id)
            reports[id] = Report(when: now, connections: drawn.count, researched: researched)
            SoakTrace.log("canvas idle: \(id) +\(drawn.count) connections" + (researched.map { ", researched “\($0.prefix(40))”" } ?? ""))
            NotificationCenter.default.post(name: .canvasEnriched, object: nil, userInfo: ["notebook": id])
        }
    }

    /// One lookup for one notebook: its first unresearched gap, else its most promising loose question. Returns the
    /// question looked up when something was written, nil when there was nothing to look up or nothing came back.
    private func research(_ layout: inout CanvasLayout, notebook: String, candidates: [CanvasCandidates.Candidate],
                          lookup: (String) async -> [SiteSearch.Result]) async -> String? {
        let gaps = CanvasGaps.find(JourneyStore.turns(notebook: notebook))
        if let next = CanvasIdle.nextGap(gaps, layout: layout) {
            let gap = next.gap, node = next.node
            let q = CanvasIdle.query(for: gap.question)
            guard let hit = await lookup(q).first else { return nil }
            let insight = CanvasIdle.insight(title: hit.title, snippet: hit.snippet)
            layout = CanvasIdle.noting(layout, node: node.id, insight: insight, url: hit.url)
            if let partner = CanvasIdle.bestPartner(for: node.id, candidates: candidates) {
                layout.upsert(CanvasIdle.researchedEdge(from: node.id, to: partner.id, insight: insight, url: hit.url, query: q, reason: gap.reason))
            }
            return gap.question
        }
        if let top = CanvasIdle.topOrphan(layout: layout, candidates: candidates) {
            let node = top.node, partner = top.partner
            let q = CanvasIdle.query(for: node.title)
            guard let hit = await lookup(q).first else { return nil }
            let insight = CanvasIdle.insight(title: hit.title, snippet: hit.snippet)
            layout = CanvasIdle.noting(layout, node: node.id, insight: insight, url: hit.url)
            layout.upsert(CanvasIdle.researchedEdge(from: node.id, to: partner, insight: insight, url: hit.url, query: q, reason: "not in a card yet"))
            return node.title
        }
        return nil
    }

    /// The web half: Wikipedia first, arXiv behind it, three hits each, the site search's own timeout. Offline this
    /// returns nothing and the pass moves on; nothing is thrown, nothing waits on it but this pass.
    nonisolated public static func webLookup(_ query: String) async -> [SiteSearch.Result] {
        let (batches, problems) = await SiteSearchClient.searchAll([.wikipedia, .arxiv], query: query, max: CanvasIdle.maxResults)
        if !problems.isEmpty { SoakTrace.log("canvas idle: lookup skipped (\(problems.joined(separator: "; ")))") }
        return batches.flatMap { $0 }
    }
}
