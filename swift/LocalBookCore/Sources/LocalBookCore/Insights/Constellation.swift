import Foundation

/// The Constellation: the notebook drawn as a sky. As in the old app, the big stars are the notebook's **topics**
/// (the Topics insight), each with its key words orbiting it as small stars; the named people, places and things of
/// the knowledge graph are stars inside the topic they belong to, joined by the relations the graph found; topics are
/// linked when they share key words or sources. Each topic is a cluster with its own patch of sky and colour. When
/// only the knowledge graph exists the sky falls back to communities of entities (label propagation). Pure geometry;
/// the Mac draws it in SceneKit.
public enum Constellation {
    public enum StarKind: String, Sendable, Hashable { case topic, entity, keyword }
    public enum LinkKind: String, Sendable, Hashable { case topic, keyword, entity, member }

    public struct Star: Sendable, Hashable, Identifiable {
        public let id: String
        public let name: String
        /// An entity's type (person, company, …), "topic" or "keyword".
        public let type: String
        public let kind: StarKind
        public let cluster: Int
        public let connections: Int
        public let mentions: Int
        public let sourceIds: [String]
        public let context: String
        /// The topic this star belongs to (a topic star names itself).
        public let topicId: String?
        public var x: Float, y: Float, z: Float
        public var size: Float
        public var isHub: Bool
    }
    public struct Link: Sendable, Hashable, Identifiable {
        public var id: String { a + "→" + b }
        public let a: String, b: String, relation: String, weight: Int
        public let kind: LinkKind
    }
    public struct Cluster: Sendable, Hashable, Identifiable {
        public let id: Int
        public let name: String
        public let members: [String]
        public let hue: Double            // 0…1, spread evenly around the wheel
        public let topicId: String?
    }
    public struct Scene: Sendable, Hashable {
        public var stars: [Star]
        public var links: [Link]
        public var clusters: [Cluster]
        public init(stars: [Star] = [], links: [Link] = [], clusters: [Cluster] = []) { self.stars = stars; self.links = links; self.clusters = clusters }
        public func star(_ id: String) -> Star? { stars.first { $0.id == id } }
        /// How far the sky reaches from its centre, for a camera that shows all of it.
        public var radius: Float { stars.map { ($0.x * $0.x + $0.y * $0.y + $0.z * $0.z).squareRoot() }.max() ?? 0 }
        public func neighbours(of id: String) -> Set<String> { Set(links.filter { $0.a == id || $0.b == id }.map { $0.a == id ? $0.b : $0.a }) }
        public var topics: [Star] { stars.filter { $0.kind == .topic } }
        public var entities: [Star] { stars.filter { $0.kind == .entity } }
        public var keywords: [Star] { stars.filter { $0.kind == .keyword } }
        public func members(of topicId: String) -> [Star] { stars.filter { $0.topicId == topicId && $0.kind != .topic } }
    }

    /// What the sky is made of.
    public struct Input: Sendable {
        public var graph: GraphInsight?
        public var topics: TopicsInsight?
        /// Entity node id → topic id, as the engine placed them by the search model's vectors; entities missing here are
        /// placed by shared sources, and those that still fit nowhere form communities of their own.
        public var entityTopic: [String: String]
        public var keywordsPerTopic: Int
        public var limitTo: String?
        public init(graph: GraphInsight? = nil, topics: TopicsInsight? = nil, entityTopic: [String: String] = [:], keywordsPerTopic: Int = 5, limitTo: String? = nil) {
            self.graph = graph; self.topics = topics; self.entityTopic = entityTopic; self.keywordsPerTopic = keywordsPerTopic; self.limitTo = limitTo
        }
    }

    public static let outerRadius: Float = 90
    public static let innerRadius: Float = 25
    /// Topics sharing at least this many of their top ten key words are linked (the old app's rule).
    public static let sharedKeywordsForLink = 3
    public static let sharedSourcesForLink = 2

    public static func topicStarId(_ topicId: String) -> String { "topic:" + topicId }
    public static func keywordStarId(_ topicId: String, _ word: String) -> String { "kw:" + topicId + ":" + word }

    // MARK: communities (entities only)

    /// Communities by label propagation with a fixed order, so the same graph gives the same clusters. Isolated nodes
    /// join a cluster of their own kind ("their type"), and tiny communities fold into the nearest big one by type.
    public static func communities(_ graph: GraphInsight, maxClusters: Int = 12) -> [[String]] {
        let ids = graph.nodes.map(\.id)
        guard !ids.isEmpty else { return [] }
        var adjacency: [String: [(String, Int)]] = [:]
        for e in graph.edges { adjacency[e.a, default: []].append((e.b, e.weight)); adjacency[e.b, default: []].append((e.a, e.weight)) }
        var label = Dictionary(ids.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { a, _ in a })
        let order = ids.sorted { (adjacency[$0]?.count ?? 0) > (adjacency[$1]?.count ?? 0) || ((adjacency[$0]?.count ?? 0) == (adjacency[$1]?.count ?? 0) && $0 < $1) }
        for _ in 0..<20 {
            var changed = false
            for id in order {
                guard let neighbours = adjacency[id], !neighbours.isEmpty else { continue }
                var weight: [Int: Int] = [:]
                for (n, w) in neighbours { if let l = label[n] { weight[l, default: 0] += w } }
                guard let best = weight.max(by: { a, b in a.value < b.value || (a.value == b.value && a.key > b.key) })?.key else { continue }
                if best != label[id] { label[id] = best; changed = true }
            }
            if !changed { break }
        }
        var groups: [Int: [String]] = [:]
        for id in ids { groups[label[id]!, default: []].append(id) }
        let types = Dictionary(graph.nodes.map { ($0.id, $0.type) }, uniquingKeysWith: { a, _ in a })
        var big = groups.values.filter { $0.count >= 2 }.sorted { $0.count > $1.count || ($0.count == $1.count && $0[0] < $1[0]) }
        let singles = groups.values.filter { $0.count < 2 }.flatMap { $0 }
        // Lone stars gather by type into one cluster each.
        var byType: [String: [String]] = [:]
        for s in singles { byType[types[s] ?? "other", default: []].append(s) }
        for (_, members) in byType.sorted(by: { $0.key < $1.key }) { big.append(members.sorted()) }
        // Too many clusters: fold the smallest into the largest that shares a type.
        while big.count > maxClusters, let last = big.popLast() {
            let t = types[last[0]] ?? ""
            let into = big.indices.first { big[$0].contains { types[$0] == t } } ?? 0
            big[into].append(contentsOf: last)
        }
        return big
    }

    // MARK: placing entities in topics without vectors

    /// Each entity goes to the topic it shares the most sources with; a tie or no shared source falls to the topic
    /// whose key words name the entity. Entities that fit nowhere are left out (they form communities of their own).
    public static func assignBySources(graph: GraphInsight, topics: TopicsInsight) -> [String: String] {
        var out: [String: String] = [:]
        for n in graph.nodes {
            let mine = Set(n.sourceIds)
            var best: (id: String, score: Int)?
            for t in topics.topics {
                var score = 0
                if let ids = t.sourceIds { score += mine.intersection(ids).count * 10 }
                let lowered = n.name.lowercased()
                if t.keywords.contains(where: { lowered.contains($0.lowercased()) || $0.lowercased().contains(lowered) }) { score += 3 }
                if best == nil || score > best!.score { best = (t.id, score) }
            }
            if let best, best.score > 0 { out[n.id] = best.id }
        }
        return out
    }

    // MARK: links between topics

    /// Topics are linked when they share three of their top ten key words (the link says which), else when two or
    /// more sources feed both.
    public static func topicLinks(_ topics: [TopicsInsight.Topic]) -> [Link] {
        var out: [Link] = []
        for i in topics.indices { for j in topics.indices where j > i {
            let a = topics[i], b = topics[j]
            let shared = Set(a.keywords.prefix(10).map { $0.lowercased() }).intersection(b.keywords.prefix(10).map { $0.lowercased() })
            if shared.count >= sharedKeywordsForLink {
                out.append(Link(a: topicStarId(a.id), b: topicStarId(b.id), relation: "share " + shared.sorted().prefix(3).joined(separator: ", "), weight: shared.count, kind: .topic))
                continue
            }
            let sa = Set(a.sourceIds ?? a.sources), sb = Set(b.sourceIds ?? b.sources)
            let sharedSources = sa.intersection(sb).count
            if sharedSources >= sharedSourcesForLink {
                out.append(Link(a: topicStarId(a.id), b: topicStarId(b.id), relation: "\(sharedSources) shared sources", weight: sharedSources, kind: .topic))
            }
        } }
        return out
    }

    // MARK: the sky

    /// The old entry point: a sky from the knowledge graph alone.
    public static func scene(_ graph: GraphInsight, limitTo sourceId: String? = nil) -> Scene {
        scene(Input(graph: graph, limitTo: sourceId))
    }

    public static func scene(_ input: Input) -> Scene {
        var graph = input.graph ?? GraphInsight(nodes: [], edges: [])
        var topics = input.topics?.topics ?? []
        if let sourceId = input.limitTo {
            let keep = Set(graph.nodes.filter { $0.sourceIds.contains(sourceId) }.map(\.id))
            graph = GraphInsight(nodes: graph.nodes.filter { keep.contains($0.id) }, edges: graph.edges.filter { keep.contains($0.a) && keep.contains($0.b) })
            topics = topics.filter { t in t.sourceIds.map { $0.contains(sourceId) } ?? true }
        }
        var degree: [String: Int] = [:]
        for e in graph.edges { degree[e.a, default: 0] += 1; degree[e.b, default: 0] += 1 }
        let nodes = Dictionary(graph.nodes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        // Which topic each entity sits in: the engine's placement first, then shared sources.
        var placement: [String: String] = [:]
        if !topics.isEmpty {
            let topicIds = Set(topics.map(\.id))
            let bySources = input.topics.map { assignBySources(graph: graph, topics: $0) } ?? [:]
            for n in graph.nodes {
                if let t = input.entityTopic[n.id], topicIds.contains(t) { placement[n.id] = t }
                else if let t = bySources[n.id], topicIds.contains(t) { placement[n.id] = t }
            }
        }
        let unplaced = graph.nodes.filter { placement[$0.id] == nil }.map(\.id)
        let strays = GraphInsight(nodes: graph.nodes.filter { unplaced.contains($0.id) }, edges: graph.edges.filter { unplaced.contains($0.a) && unplaced.contains($0.b) })
        let communityGroups = communities(strays, maxClusters: topics.isEmpty ? 12 : 4)

        // Groups: one per topic (its entities), then the stray communities.
        struct Group { var topic: TopicsInsight.Topic?; var members: [String] }
        var groups: [Group] = topics.map { t in Group(topic: t, members: placement.filter { $0.value == t.id }.map(\.key)) }
        groups += communityGroups.map { Group(topic: nil, members: $0) }
        guard !groups.isEmpty else { return Scene() }

        var stars: [Star] = []
        var clusters: [Cluster] = []
        var links: [Link] = []
        let golden = Float.pi * (3 - Float(5).squareRoot())
        func ranked(_ members: [String]) -> [String] {
            members.sorted { a, b in
                let da = degree[a] ?? 0, db = degree[b] ?? 0
                if da != db { return da > db }
                let ma = nodes[a]?.mentions ?? 0, mb = nodes[b]?.mentions ?? 0
                if ma != mb { return ma > mb }
                return a < b
            }
        }
        for (ci, group) in groups.enumerated() {
            let t = groups.count == 1 ? 0.5 : (Float(ci) + 0.5) / Float(groups.count)
            let phi = acos(1 - 2 * t)
            let theta = golden * Float(ci)
            // Groups spread over a sphere that grows with their number, so forty themes do not pile up at the centre.
            let centreR = groups.count == 1 ? 0 : outerRadius * max(0.55, 0.42 * Float(groups.count).squareRoot())
            let cx = centreR * sin(phi) * cos(theta), cy = centreR * cos(phi), cz = centreR * sin(phi) * sin(theta)
            let order = ranked(group.members)
            let hue = Double(ci) / Double(max(1, groups.count))

            if let topic = group.topic {
                // The topic is the hub, sized by how much of the notebook it holds.
                let tid = topicStarId(topic.id)
                let size: Float = min(9, 3.4 + Float(topic.chunkCount).squareRoot() * 0.5)
                let sourceIds = topic.sourceIds ?? []
                stars.append(Star(id: tid, name: topic.name, type: "topic", kind: .topic, cluster: ci, connections: 0, mentions: topic.chunkCount, sourceIds: sourceIds,
                                  context: topic.keywords.prefix(6).joined(separator: ", "), topicId: topic.id, x: cx, y: cy, z: cz, size: size, isHub: true))
                var memberIds = [tid]
                // Key words: a tight inner ring of small stars, the strongest first.
                let words = Array(topic.keywords.prefix(input.keywordsPerTopic))
                for (wi, w) in words.enumerated() {
                    let angle = Float(wi) / Float(max(1, words.count)) * 2 * .pi + Float(ci) * 0.9
                    let r: Float = size + 6.5
                    let kid = keywordStarId(topic.id, w)
                    stars.append(Star(id: kid, name: w, type: "keyword", kind: .keyword, cluster: ci, connections: 1, mentions: 0, sourceIds: sourceIds, context: "",
                                      topicId: topic.id, x: cx + r * cos(angle), y: cy + r * sin(angle) * 0.5 - 2, z: cz + r * sin(angle) * 0.8, size: max(0.9, 1.5 - 0.12 * Float(wi)), isHub: false))
                    links.append(Link(a: tid, b: kid, relation: "", weight: max(1, words.count - wi), kind: .keyword))
                    memberIds.append(kid)
                }
                // Entities on rings around the hub.
                for (mi, id) in order.enumerated() {
                    guard let n = nodes[id] else { continue }
                    let d = degree[id] ?? 0
                    let esize: Float = min(6, 1.6 + 0.35 * Float(d) + 0.08 * Float(min(n.mentions, 20)))
                    let ring = 1 + mi / 8
                    let slot = mi % 8
                    let count = min(8, order.count - 8 * (ring - 1))
                    let angle = Float(slot) / Float(max(1, count)) * 2 * .pi + Float(ci) * 0.7 + Float(ring) * 0.4
                    let r = (innerRadius * 0.7 + size) * Float(ring) * (1.15 - 0.15 * min(1, Float(d) / 6))
                    stars.append(Star(id: id, name: n.name, type: n.type, kind: .entity, cluster: ci, connections: d, mentions: n.mentions, sourceIds: n.sourceIds, context: n.context, topicId: topic.id,
                                      x: cx + r * cos(angle), y: cy + r * sin(angle) * 0.6 + Float(ring) * 3, z: cz + r * sin(angle) * 0.35, size: esize, isHub: false))
                    links.append(Link(a: tid, b: id, relation: "", weight: 1, kind: .member))
                    memberIds.append(id)
                }
                clusters.append(Cluster(id: ci, name: topic.name, members: memberIds, hue: hue, topicId: topic.id))
            } else {
                // A community of entities: the most connected is the hub.
                let hubName = order.first.flatMap { nodes[$0]?.name } ?? "Cluster \(ci + 1)"
                let second = order.dropFirst().first.flatMap { nodes[$0]?.name }
                clusters.append(Cluster(id: ci, name: second.map { "\(hubName) · \($0)" } ?? hubName, members: order, hue: hue, topicId: nil))
                for (mi, id) in order.enumerated() {
                    guard let n = nodes[id] else { continue }
                    let d = degree[id] ?? 0
                    let size: Float = min(6, 1.6 + 0.35 * Float(d) + 0.08 * Float(min(n.mentions, 20)))
                    if mi == 0 {
                        stars.append(Star(id: id, name: n.name, type: n.type, kind: .entity, cluster: ci, connections: d, mentions: n.mentions, sourceIds: n.sourceIds, context: n.context, topicId: nil, x: cx, y: cy, z: cz, size: size * 1.25, isHub: true))
                    } else {
                        let ring = 1 + (mi - 1) / 8
                        let slot = (mi - 1) % 8
                        let count = min(8, order.count - 1 - 8 * (ring - 1))
                        let angle = Float(slot) / Float(max(1, count)) * 2 * .pi + Float(ci) * 0.7
                        let r = innerRadius * 0.55 * Float(ring) * (1.2 - 0.2 * min(1, Float(d) / 6))
                        let x = cx + r * cos(angle), y = cy + r * sin(angle) * 0.6 + Float(ring) * 3, z = cz + r * sin(angle) * 0.35
                        stars.append(Star(id: id, name: n.name, type: n.type, kind: .entity, cluster: ci, connections: d, mentions: n.mentions, sourceIds: n.sourceIds, context: n.context, topicId: nil, x: x, y: y, z: z, size: size, isHub: false))
                    }
                }
            }
        }
        let have = Set(stars.map(\.id))
        links += graph.edges.filter { have.contains($0.a) && have.contains($0.b) }.map { Link(a: $0.a, b: $0.b, relation: $0.relation, weight: $0.weight, kind: .entity) }
        links += topicLinks(topics).filter { have.contains($0.a) && have.contains($0.b) }
        // A topic's connections: the other topics it is linked to plus the things named in it.
        let topicDegree = Dictionary(grouping: links.filter { $0.kind == .topic }.flatMap { [$0.a, $0.b] }, by: { $0 }).mapValues(\.count)
        stars = stars.map { s in
            guard s.kind == .topic else { return s }
            return Star(id: s.id, name: s.name, type: s.type, kind: s.kind, cluster: s.cluster, connections: (topicDegree[s.id] ?? 0), mentions: s.mentions, sourceIds: s.sourceIds,
                        context: s.context, topicId: s.topicId, x: s.x, y: s.y, z: s.z, size: s.size, isHub: s.isHub)
        }
        return Scene(stars: stars, links: links, clusters: clusters)
    }
}
