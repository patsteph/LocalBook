import Foundation
import LocalBookCore
import Observation

/// Runs the Constellation for one notebook: reads the Topics and Knowledge-graph insights, builds whichever is
/// missing (the Constellation is where those two insights live now), places each named thing in the topic its
/// meaning is nearest to with the search model's vectors, and keeps the sky up to date. The geometry is
/// `Constellation` in Core; this class does the reads, the models and the small cache of placements.
@MainActor @Observable
public final class ConstellationEngine {
    public private(set) var notebookId: String?
    public private(set) var topics: Insight?
    public private(set) var graph: Insight?
    public private(set) var scene = Constellation.Scene()
    public private(set) var entityTopic: [String: String] = [:]
    public private(set) var working = false
    public private(set) var status = ""
    /// How far the whole build has come, 0…1: the themes, then the people, places and things, then placing the stars.
    public var progress: Double {
        switch phase {
        case .idle: return 0
        case .insight(let start, let span): return start + span * min(1, max(0, insights.progress))
        case .placing(let start, let fraction): return start + (1 - start) * fraction
        }
    }
    private enum Phase { case idle, insight(start: Double, span: Double), placing(start: Double, fraction: Double) }
    private var phase = Phase.idle
    public private(set) var error: String?
    public var sourceFilter: String? { didSet { rebuildScene() } }
    /// The engine that makes the two insights; its own status shows while it runs.
    public let insights = InsightEngine()

    /// Notebooks this launch already built on its own, so the sky is built once and not on every visit.
    private static var autoBuilt = Set<String>()

    public init() {}

    public var topicsInsight: TopicsInsight? { topics?.decode(TopicsInsight.self) }
    public var graphInsight: GraphInsight? { graph?.decode(GraphInsight.self) }
    public var isEmpty: Bool { topics == nil && graph == nil }

    // MARK: open

    public func open(notebook: String, library: LibraryModel) async {
        notebookId = notebook
        sourceFilter = nil
        reloadInsights()
        await place(library: library)
    }

    private func reloadInsights() {
        guard let notebookId else { return }
        let all = InsightStore.all(notebook: notebookId)
        topics = all.first { $0.kind == .topics }
        graph = all.first { $0.kind == .graph }
    }

    /// Builds the sky on first sight of a notebook that has enough sources and no insight yet, as the old app did.
    /// Returns true when a build started.
    @discardableResult
    public func autoBuildIfNeeded(notebook: LibraryNotebookInfo, sourceCount: Int, library: LibraryModel) async -> Bool {
        guard isEmpty, sourceCount >= 3, library.gemma != nil, !Self.autoBuilt.contains(notebook.id), !working else { return false }
        Self.autoBuilt.insert(notebook.id)
        await build(notebook: notebook, library: library, what: .missing)
        return true
    }

    public enum Build { case missing, topics, graph, all }

    /// Makes the insights the sky needs: the ones missing, or the ones asked for again.
    public func build(notebook: LibraryNotebookInfo, library: LibraryModel, what: Build = .missing) async {
        guard !working else { return }
        working = true; error = nil
        defer { working = false; status = ""; phase = .idle }
        if notebookId != notebook.id { notebookId = notebook.id; reloadInsights() }
        let needTopics = what == .all || what == .topics || (what == .missing && topics == nil)
        let needGraph = what == .all || what == .graph || (what == .missing && graph == nil)
        // The bar: themes are quick (0.2 of it), the people, places and things are the long part, placing is the rest.
        let topicsSpan = needTopics ? (needGraph ? 0.2 : 0.9) : 0
        let graphSpan = needGraph ? (needTopics ? 0.7 : 0.9) : 0
        if needTopics {
            status = "Finding the themes…"
            phase = .insight(start: 0, span: topicsSpan)
            if let made = await insights.makeTopics(in: notebook, library: library) {
                if let old = topics, old.id != made.id { InsightStore.delete(old) }
                topics = made
            } else if let e = insights.error { error = e }
        }
        if needGraph {
            status = "Finding the people, places and things…"
            phase = .insight(start: topicsSpan, span: graphSpan)
            if let made = await insights.makeGraph(in: notebook, library: library) {
                if let old = graph, old.id != made.id { InsightStore.delete(old) }
                graph = made
            } else if let e = insights.error, error == nil { error = e }
        }
        status = "Placing the stars…"
        phase = .placing(start: topicsSpan + graphSpan, fraction: 0)
        await place(library: library, fresh: needTopics || needGraph)
    }

    // MARK: placing entities in topics

    private struct Placement: Codable { var topicsId: String; var graphId: String; var entityTopic: [String: String] }
    private static var folder: URL {
        let dir = AppFolders.base.appendingPathComponent("Constellation", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    private static func url(_ notebook: String) -> URL { folder.appendingPathComponent(CanvasStore.safe(notebook) + ".json") }

    /// Each named thing goes to the topic whose centroid its "name — context" vector is nearest to, when that is a
    /// real fit; the rest are placed by shared sources in Core. Kept on disk per pair of insights.
    private func place(library: LibraryModel, fresh: Bool = false) async {
        guard let notebookId else { return }
        defer { rebuildScene() }
        guard let t = topics, let g = graph, let ti = t.decode(TopicsInsight.self), let gi = g.decode(GraphInsight.self) else { entityTopic = [:]; return }
        if !fresh, let data = try? Data(contentsOf: Self.url(notebookId)), let p = try? JSONDecoder().decode(Placement.self, from: data), p.topicsId == t.id, p.graphId == g.id {
            entityTopic = p.entityTopic; return
        }
        let withCentroid = ti.topics.filter { ($0.centroid?.isEmpty == false) }
        var out: [String: String] = [:]
        if !withCentroid.isEmpty {
            for (i, n) in gi.nodes.enumerated() {
                if i % 8 == 0 {
                    status = "Placing the stars… \(i + 1) of \(gi.nodes.count)"
                    if case .placing(let start, _) = phase { phase = .placing(start: start, fraction: Double(i) / Double(max(1, gi.nodes.count))) }
                }
                guard let v = try? await library.documentVector(n.context.isEmpty ? n.name : "\(n.name): \(n.context)"), !v.isEmpty else { continue }
                let unit = VectorMath.normalized(v)
                var best: (id: String, score: Float)?
                for topic in withCentroid {
                    guard let c = topic.centroid, c.count == unit.count else { continue }
                    let s = VectorMath.dot(unit, c)
                    if best == nil || s > best!.score { best = (topic.id, s) }
                }
                // A faint fit is no fit: the thing then falls to shared sources, or to a community of its own.
                if let best, best.score >= Self.minimumFit { out[n.id] = best.id }
            }
        }
        entityTopic = out
        if let data = try? JSONEncoder().encode(Placement(topicsId: t.id, graphId: g.id, entityTopic: out)) { try? data.write(to: Self.url(notebookId), options: .atomic) }
    }
    /// Cosine between a short "name: context" and a topic centroid (a mean of passage vectors) runs low even for a
    /// good fit, so the bar is modest; below it the shared-sources rule in Core decides.
    public static let minimumFit: Float = 0.28

    private func rebuildScene() {
        scene = Constellation.scene(.init(graph: graphInsight, topics: topicsInsight, entityTopic: entityTopic, limitTo: sourceFilter))
    }

    // MARK: questions to explore a topic

    /// The topic's four exploration questions, written once by the model and kept on the topic.
    public func questions(for topicId: String, in notebook: LibraryNotebookInfo, library: LibraryModel) async -> [String] {
        guard var item = topics, var ti = item.decode(TopicsInsight.self), let i = ti.topics.firstIndex(where: { $0.id == topicId }) else { return [] }
        if let q = ti.topics[i].questions, !q.isEmpty { return q }
        let asked = JourneyStore.turns(notebook: notebook.id).suffix(12).map(\.question)
        guard let made = await insights.explorationQuestions(for: ti.topics[i], in: notebook.id, asked: asked, library: library) else {
            if let e = insights.error { error = e }
            return []
        }
        ti.topics[i].questions = made
        item.body = Insight.encode(ti)
        InsightStore.save(item)
        topics = item
        return made
    }

    /// Forgets the topic's questions so the next ask writes new ones.
    public func forgetQuestions(for topicId: String) {
        guard var item = topics, var ti = item.decode(TopicsInsight.self), let i = ti.topics.firstIndex(where: { $0.id == topicId }) else { return }
        ti.topics[i].questions = nil
        item.body = Insight.encode(ti)
        InsightStore.save(item)
        topics = item
    }

    public func topic(_ id: String) -> TopicsInsight.Topic? { topicsInsight?.topics.first { $0.id == id } }
    public func entity(_ id: String) -> GraphInsight.Node? { graphInsight?.nodes.first { $0.id == id } }
}
