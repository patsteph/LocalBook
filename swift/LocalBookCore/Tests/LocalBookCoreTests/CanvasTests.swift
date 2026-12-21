import Foundation
import Testing
@testable import LocalBookCore

@Suite struct CanvasTests {
    private func turn(_ q: String, _ a: String, sources: [String] = ["s1"], id: String? = nil) -> JourneyTurn {
        JourneyTurn(id: id ?? q, notebookId: "nb", question: q, answer: a, sourcesUsed: sources, filenames: sources.map { $0 + ".pdf" })
    }

    @Test func learningFilter() {
        #expect(CanvasPopulate.isLearning("Who founded Harbor Lights?"))
        #expect(CanvasPopulate.isLearning("@research the history of coffee roasting"))
        #expect(CanvasPopulate.isLearning("@curator what is the status of the merger?"))
        #expect(!CanvasPopulate.isLearning("@curator brain status"))
        #expect(!CanvasPopulate.isLearning("@collector show pending"))
        #expect(!CanvasPopulate.isLearning("@correspondent sync now"))
        #expect(!CanvasPopulate.isLearning("status"))
        #expect(!CanvasPopulate.isLearning("   "))
    }

    @Test func gapsAndConfidence() {
        let miss = turn("Who is the CFO?", "I couldn't find that in your documents.")
        let hit = turn("Where is HQ?", "Harbor Lights moved its headquarters to Austin in 2017 [1].")
        #expect(miss.confidence == 0.3 && hit.confidence == 0.7)
        let gaps = CanvasGaps.find([miss, hit, miss, turn("@curator brain status", "no information")])
        #expect(gaps.count == 1 && gaps[0].reason == "the answer wasn't in your sources")
    }

    @Test func measuredConfidenceFollowsTheCitedPassages() {
        // One strong passage cited: as sure as that passage, not a flat 0.7.
        let strong = JourneyTurn(notebookId: "nb", question: "Where is HQ?", answer: "Austin [1].", sourcesUsed: ["s1", "s2"], filenames: ["a.pdf", "b.pdf"], citationScores: [0.91, 0.35, 0.22])
        #expect(strong.scored && abs(strong.confidence - 0.91) < 1e-9)
        // Two passages cited: their mean.
        let two = JourneyTurn(notebookId: "nb", question: "q", answer: "Austin [1] since 2017 [3].", sourcesUsed: [], filenames: [], citationScores: [0.9, 0.5, 0.3])
        #expect(abs(two.confidence - 0.6) < 1e-9)
        // Cites nothing it was given: mean of what it had, held under 0.5.
        let uncited = JourneyTurn(notebookId: "nb", question: "q", answer: "Austin, I think.", sourcesUsed: [], filenames: [], citationScores: [0.9, 0.8])
        #expect(uncited.confidence < 0.5)
        // A miss stays low whatever the passages scored; no passages at all is lower still.
        let miss = JourneyTurn(notebookId: "nb", question: "q", answer: "I couldn't find that in your documents.", sourcesUsed: [], filenames: [], citationScores: [0.9])
        #expect(miss.confidence <= 0.3)
        let none = JourneyTurn(notebookId: "nb", question: "q", answer: "Anything.", sourcesUsed: [], filenames: [], citationScores: [])
        #expect(none.confidence < 0.3 && none.scored)
        // Never certain, never a wild number.
        let perfect = JourneyTurn(notebookId: "nb", question: "q", answer: "Yes [1][2].", sourcesUsed: [], filenames: [], citationScores: [1.0, 1.4])
        #expect(perfect.confidence <= 0.98)
        #expect(JourneyTurn.citedNumbers(in: "a [1], b [2, 3] c [12] [x]") == [1, 2, 3, 12])
        // Without scores the old binary stays, and is marked as such.
        #expect(!turn("q", "Austin [1].").scored)
    }

    @Test func oldJourneyLinesDecodeAsUnscored() throws {
        let line = #"{"id":"t0","notebook_id":"nb","query":"Who?","answer_preview":"Rosa [1].","sources_used":["s1"],"topics":["a.pdf"],"timestamp":"2025-07-01T10:00:00Z","confidence":0.7,"origin":"ask"}"#
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        let t = try d.decode(JourneyTurn.self, from: Data(line.utf8))
        #expect(!t.scored && t.confidence == 0.7 && t.filenames == ["a.pdf"])
    }

    @Test func buildsMergesAndKeepsPlaces() {
        let turns = [turn("Who founded it?", "Rosa Alvarez founded it in 2014 [1].", sources: ["s1", "s2"]), turn("@collector status", "ok"), turn("Where is HQ?", "Austin [1].", sources: ["s2"])]
        let sources = [CanvasPopulate.SourceRef(id: "s1", title: "history.md"), CanvasPopulate.SourceRef(id: "s2", title: "press.md"), CanvasPopulate.SourceRef(id: "s9", title: "unused.md")]
        let art = [CanvasPopulate.ArtifactRef(id: "q1", kind: "quiz", title: "Quiz", preview: "5 questions", created: Date(), studioKind: "quiz")]
        let built = CanvasPopulate.buildNodes(turns: turns, sources: sources, artifacts: art)
        #expect(built.count == 5)                                  // 2 questions (admin skipped), 2 referenced sources (s9 off the map), 1 artifact
        #expect(built.contains { $0.node.id == "source:s2" } && !built.contains { $0.node.id == "source:s9" })
        var layout = CanvasLayout(nodes: CanvasPopulate.seedLayout(built))
        #expect(layout.nodes.count == 5)
        let xs = Set(layout.nodes.map(\.x)); #expect(xs.count >= 2)    // more than one column
        // The user moves a chip; a second populate with a new question keeps it there and adds the new one below.
        layout.move("exploration_query:Who founded it?", x: 999, y: 777)
        let more = turns + [turn("What do they ship?", "Beans [1].", sources: ["s1"])]
        let merged = CanvasPopulate.merge(layout, with: CanvasPopulate.buildNodes(turns: more, sources: sources, artifacts: art))
        #expect(merged.node("exploration_query:Who founded it?")?.x == 999)
        #expect(merged.nodes.count == 6)
        let fresh = merged.node("exploration_query:What do they ship?")!
        #expect(fresh.y > 777)
        // A source that disappears takes its node and edges with it; a note stays.
        var withNote = merged
        withNote.nodes.append(CanvasNode(id: "note:1", kind: CanvasNode.noteKind, title: "mine", snapshot: .init(payload: "mine")))
        withNote.upsert(CanvasEdge(source: "note:1", target: "source:s2", state: "user"))
        let shrunk = CanvasPopulate.merge(withNote, with: CanvasPopulate.buildNodes(turns: more, sources: [sources[0]], artifacts: art))
        #expect(shrunk.node("source:s2") == nil && shrunk.node("note:1") != nil && shrunk.edges.isEmpty)
    }

    @Test func topicsAreAccretive() {
        func v(_ a: Float, _ b: Float) -> [Float] { VectorMath.normalized([a, b, 0.1]) }
        let existing = CanvasTopic(id: "T", title: "Shipping", centroid: v(1, 0), members: 2)
        let nodes: [(id: String, vector: [Float], topicId: String?)] = [
            ("a", v(0.95, 0.1), nil),          // joins T
            ("b", v(0, 1), nil), ("c", v(0.05, 1), nil),   // seed a new card together
            ("d", v(-1, -1), nil),             // alone: orphan
            ("e", v(0, 1), "T"),               // already on T: stays
            ("f", [], nil)]                    // no vector: left alone
        let r = CanvasPopulate.assignTopics(nodes: nodes, topics: [existing])
        #expect(r.assigned["a"] == "T" && r.assigned["e"] == "T")
        #expect(r.newTopics.count == 1 && Set(r.newTopics[0].members) == ["b", "c"])
        #expect(r.assigned["d"] == nil && r.assigned["f"] == nil)
        #expect(r.newTopics[0].centroid.count == 3)
    }

    @Test func arrangePutsThreadsInTheirCard() {
        var layout = CanvasLayout()
        layout.topics = [CanvasTopic(id: "T", title: "Card", centroid: [], members: 4, createdAt: "2026-01-01")]
        layout.nodes.append(CanvasNode(id: "T", kind: CanvasNode.topicKind, title: "Card", snapshot: .init(payload: "Card"), createdAt: "2026-01-01"))
        for i in 0..<4 { layout.nodes.append(CanvasNode(id: "q\(i)", kind: CanvasNode.chatKind, title: "q\(i)", snapshot: .init(payload: "q"), x: 5000, y: 5000, topicId: "T", createdAt: "2026-01-0\(i + 2)")) }
        layout.nodes.append(CanvasNode(id: "orphan", kind: CanvasNode.chatKind, title: "o", snapshot: .init(payload: "o")))
        layout.nodes.append(CanvasNode(id: "source:s", kind: CanvasNode.sourceKind, refId: "s", title: "s", snapshot: .init(payload: "s")))
        let out = CanvasPopulate.arrange(layout)
        let card = out.node("T")!
        for i in 0..<4 {
            let n = out.node("q\(i)")!
            #expect(n.x >= card.x && n.x + CanvasPopulate.chipWidth <= card.x + card.width! + 0.01)
            #expect(n.y >= card.y && n.y + CanvasPopulate.chipHeight <= card.y + card.height! + 0.01)
        }
        // The loose ones sit on the spiral's outer ring: outside the card, apart from each other.
        let cardRect = CGRect(x: card.x, y: card.y, width: card.width!, height: card.height!)
        for id in ["orphan", "source:s"] {
            let n = out.node(id)!
            #expect(!cardRect.intersects(CGRect(x: n.x, y: n.y, width: CanvasPopulate.chipWidth, height: CanvasPopulate.chipHeight)))
        }
        let o = out.node("orphan")!, s = out.node("source:s")!
        #expect(((o.x - s.x) * (o.x - s.x) + (o.y - s.y) * (o.y - s.y)).squareRoot() > CanvasPopulate.chipWidth)
        #expect(card.width == CanvasPopulate.cardSize(for: 4).width && CanvasPopulate.cardSize(for: 4).cols == 2)
    }

    @Test func spiralKeepsCardsApart() {
        var layout = CanvasLayout()
        for t in 0..<7 {
            let id = "T\(t)"
            layout.topics.append(CanvasTopic(id: id, title: id, centroid: [], members: 0, createdAt: "2026-01-0\(t + 1)"))
            layout.nodes.append(CanvasNode(id: id, kind: CanvasNode.topicKind, title: id, snapshot: .init(payload: id), createdAt: "2026-01-0\(t + 1)"))
            for i in 0..<(t == 0 ? 12 : 3) {
                layout.nodes.append(CanvasNode(id: "\(id)-q\(i)", kind: CanvasNode.chatKind, title: "q", snapshot: .init(payload: "q"), topicId: id, createdAt: "2026-01-0\(i + 1)"))
            }
        }
        let out = CanvasPopulate.arrange(layout)
        // Cards are laid out folded: no two folded footprints touch, and the whole map stays compact.
        let rects = out.topicCards.map { CGRect(x: $0.x, y: $0.y, width: CanvasPopulate.foldedWidth, height: CanvasPopulate.foldedHeight) }
        for i in rects.indices { for j in rects.indices where j > i { #expect(!rects[i].intersects(rects[j])) } }
        #expect(rects.allSatisfy { abs($0.midX) < CanvasPopulate.foldedSpacing * 3 && abs($0.midY) < CanvasPopulate.foldedSpacing * 3 })
        // The biggest card is nearest the middle, and its members sit inside its open rect.
        func distance(_ r: CGRect) -> Double { (r.midX * r.midX + r.midY * r.midY).squareRoot() }
        let big = out.node("T0")!
        let bigFolded = CGRect(x: big.x, y: big.y, width: CanvasPopulate.foldedWidth, height: CanvasPopulate.foldedHeight)
        #expect(rects.allSatisfy { distance(bigFolded) <= distance($0) })
        let open = CGRect(x: big.x, y: big.y, width: big.width!, height: big.height!)
        #expect(out.members(of: "T0").allSatisfy { open.contains(CGPoint(x: $0.x, y: $0.y)) })
        #expect(CanvasPopulate.cardSize(for: 12).cols == 4)
    }

    /// A map the size of Patrick's AI Research (2026-12-04: 509 things, 39 cards, 41 loose questions): the cards stay a
    /// compact cluster, nothing overlaps folded, the loose chips ring the cards, and the arrangement is quick.
    @Test func fiveHundredThingsStayCompact() {
        var layout = CanvasLayout()
        let sizes = [54, 36, 31, 7, 7, 5, 4, 4, 6, 6, 3, 3, 4, 3] + Array(repeating: 2, count: 25)
        var k = 0
        for (t, size) in sizes.enumerated() {
            let id = "T\(t)"
            layout.topics.append(CanvasTopic(id: id, title: id, centroid: [], members: size, createdAt: "2026-01-01"))
            layout.nodes.append(CanvasNode(id: id, kind: CanvasNode.topicKind, title: id, snapshot: .init(payload: id), createdAt: "2026-01-01"))
            for _ in 0..<size { layout.nodes.append(CanvasNode(id: "n\(k)", kind: k % 3 == 0 ? CanvasNode.sourceKind : CanvasNode.chatKind, title: "n", snapshot: .init(payload: "n"), topicId: id)); k += 1 }
        }
        for i in 0..<41 { layout.nodes.append(CanvasNode(id: "o\(i)", kind: CanvasNode.chatKind, title: "o", snapshot: .init(payload: "o"))) }
        #expect(layout.threads.count > 250 && layout.topicCards.count == 39)
        let started = Date()
        let out = CanvasPopulate.arrange(layout)
        #expect(Date().timeIntervalSince(started) < 0.5)
        let folded = out.topicCards.map { CGRect(x: $0.x, y: $0.y, width: CanvasPopulate.foldedWidth, height: CanvasPopulate.foldedHeight) }
        for i in folded.indices { for j in folded.indices where j > i { #expect(!folded[i].intersects(folded[j])) } }
        let cluster = folded.reduce(CGRect.null) { $0.union($1) }
        #expect(cluster.width < 6_000 && cluster.height < 6_000)                       // a window at a quarter zoom shows every card
        let loose = out.threads.filter { $0.topicId == nil }
        #expect(loose.count == 41)
        for n in loose {
            let r = (n.x * n.x + n.y * n.y).squareRoot()
            #expect(r > cluster.width / 2 * 0.8 && r < 8_000)                             // on the ring around the cards, not far away
            #expect(!folded.contains { $0.intersects(CGRect(x: n.x, y: n.y, width: CanvasPopulate.chipWidth, height: CanvasPopulate.chipHeight)) })
        }
        // Every member sits inside its card's open rect.
        for card in out.topicCards {
            let open = CGRect(x: card.x, y: card.y, width: card.width!, height: card.height!)
            #expect(out.members(of: card.id).allSatisfy { open.contains(CGPoint(x: $0.x, y: $0.y)) })
        }
    }

    @Test func candidatesAreBounded() {
        func input(_ id: String, _ v: [Float], _ s: Set<String>, _ c: Set<String> = []) -> CanvasCandidates.Input { .init(id: id, vector: VectorMath.normalized(v), sourceIds: s, concepts: c) }
        let a = input("a", [1, 0, 0], ["s1"], ["rosa", "austin"])
        let b = input("b", [0.98, 0.1, 0], ["s1"], ["rosa", "austin", "denver"])
        let c = input("c", [0, 1, 0], ["s7"], [])
        let found = CanvasCandidates.compute([a, b, c], existing: [])
        #expect(found.count == 1 && Set([found[0].a, found[0].b]) == ["a", "b"])
        #expect(found[0].score > 0.65)
        #expect(found[0].signal == "embed" || found[0].signal == "concept")
        // Already joined by hand: no candidate.
        #expect(CanvasCandidates.compute([a, b, c], existing: [CanvasEdge(source: "b", target: "a", state: "user")]).isEmpty)
        // Per-node cap of three.
        var many = [a]
        for i in 0..<6 { many.append(input("n\(i)", [1, Float(i) * 0.01, 0], ["s1"], ["rosa", "austin"])) }
        let capped = CanvasCandidates.compute(many, existing: [])
        #expect(capped.filter { $0.a == "a" || $0.b == "a" }.count <= 3 && capped.count <= 12)
        #expect(CanvasCandidates.overlap(["x", "y"], ["y"]) == 1 && CanvasCandidates.overlap([], ["y"]) == 0)
    }

    @Test func candidatesComeFromMeaningAloneAndSkipOneCard() {
        // Two questions with no named things and no shared source, as close as one card's members on Gemma vectors: a candidate.
        let v1: [Float] = VectorMath.normalized([1, 0, 0]), v2: [Float] = VectorMath.normalized([1, 0.45, 0])     // cosine 0.912
        #expect(Float(VectorMath.cosine(v1, v2)) > CanvasPopulate.assignThreshold && Float(VectorMath.cosine(v1, v2)) < CanvasPopulate.seedThreshold)
        let q1 = CanvasCandidates.Input(id: "q1", vector: v1, sourceIds: [], concepts: [])
        let q2 = CanvasCandidates.Input(id: "q2", vector: v2, sourceIds: [], concepts: [])
        let found = CanvasCandidates.compute([q1, q2], existing: [])
        #expect(found.count == 1 && found[0].signal == "embed" && found[0].score >= 0.6 && found[0].score < 0.8)
        // Unrelated on Gemma vectors (cosine near 0.8) scores nothing.
        #expect(CanvasCandidates.scaledSimilarity(0.80) == 0 && CanvasCandidates.scaledSimilarity(0.95) == 1)
        // The same card already says it.
        let c1 = CanvasCandidates.Input(id: "q1", vector: v1, sourceIds: [], concepts: [], topicId: "card")
        let c2 = CanvasCandidates.Input(id: "q2", vector: v2, sourceIds: [], concepts: [], topicId: "card")
        #expect(CanvasCandidates.compute([c1, c2], existing: []).isEmpty)
    }

    @Test func tensionAndProvenanceEdges() {
        let nodes = [CanvasNode(id: "source:s1", kind: CanvasNode.sourceKind, refId: "s1", title: "a", snapshot: .init(payload: "")),
                     CanvasNode(id: "source:s2", kind: CanvasNode.sourceKind, refId: "s2", title: "b", snapshot: .init(payload: "")),
                     CanvasNode(id: "exploration_query:q", kind: CanvasNode.chatKind, refType: "exploration_query", refId: "q", title: "q", snapshot: .init(payload: "q", metadata: .init(sourceIds: ["s1", "s2"])))]
        let items = [ContradictionsInsight.Item(claimA: "63 employees", sourceA: "s1", claimB: "71 employees", sourceB: "s2", type: "numeric", severity: "high", explanation: "counts differ", resolutionHint: nil),
                     ContradictionsInsight.Item(claimA: "x", sourceA: "s1", claimB: "y", sourceB: "s2", type: "date", severity: "low", explanation: "", resolutionHint: nil, dismissed: true),
                     ContradictionsInsight.Item(claimA: "x", sourceA: "s1", claimB: "z", sourceB: "s3", type: "date", severity: "low", explanation: "", resolutionHint: nil)]
        let tension = CanvasTension.edges(from: ContradictionsInsight(items: items, claimsChecked: 3, pairsChecked: 2), nodes: nodes)
        #expect(tension.count == 1 && tension[0].state == "tension" && tension[0].meta["severity"] == "high" && tension[0].label == "numeric")
        let prov = CanvasProvenance.edges(for: CanvasLayout(nodes: nodes))
        #expect(prov.count == 2 && prov.allSatisfy { $0.state == "provenance" && $0.target == "exploration_query:q" })
    }

    @Test func recallSchedule() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        var s = CanvasRecall.graded(nil, .good, now: now)
        #expect(s.interval == 1 && s.repetitions == 1 && s.nextDue == now.addingTimeInterval(86_400))
        s = CanvasRecall.graded(s, .good, now: now)
        #expect(s.interval == 6)
        s = CanvasRecall.graded(s, .easy, now: now)
        #expect(s.interval > 6 && s.ease > 2.5)
        s = CanvasRecall.graded(s, .again, now: now)
        #expect(s.interval == 1 && s.repetitions == 0 && s.ease < 2.6)
        var layout = CanvasLayout(nodes: [CanvasNode(id: "q", kind: CanvasNode.chatKind, title: "q", snapshot: .init(payload: "q")),
                                          CanvasNode(id: "source:s", kind: CanvasNode.sourceKind, title: "s", snapshot: .init(payload: "s"))])
        #expect(CanvasRecall.due(layout, now: now).map(\.id) == ["q"])            // never reviewed: due; sources are not reviewed
        layout.recall["q"] = CanvasRecall.graded(nil, .easy, now: now)
        #expect(CanvasRecall.due(layout, now: now).isEmpty)
    }

    @Test func oldAppLayoutOpens() throws {
        // The shape the old app's GET /canvas/layout returned, snake_case and all.
        let json = """
        {"nodes":[{"id":"exploration_query:abc","x":340.0,"y":200.0,"kind":"chat_turn","ref_type":"exploration_query","ref_id":"abc",
                   "snapshot":{"id":"x","type":"markdown","payload":"**Q:** Who?\\n\\nRosa.","metadata":{"sources":2,"answered":true,"preview":"Rosa.","topics":["a.pdf"]}},
                   "title":"Who?","z":0,"width":null,"height":null,"topic_id":null,"parent_id":null,"intent":null,"created_at":"2026-08-01T10:00:00","updated_at":"2026-08-01T10:00:00"},
                  {"id":"source:s1","x":0,"y":0,"kind":"source","ref_type":"source","ref_id":"s1","snapshot":{"type":"markdown","payload":"**Source:** a.pdf"},"title":"a.pdf","z":0,"created_at":"2026-08-01T10:00:00","updated_at":"2026-08-01T10:00:00"}],
         "edges":[{"id":"e1","source":"source:s1","target":"exploration_query:abc","state":"user","label":"","meta":{"score":0.8,"why":"hand"},"created_at":"2026-08-01T10:00:00"}],
         "viewport":{"x":10.0,"y":-20.0,"zoom":0.8}}
        """
        let layout = try #require(CanvasStore.decode(Data(json.utf8)))
        #expect(layout.nodes.count == 2 && layout.edges.count == 1 && layout.viewport.zoom == 0.8)
        #expect(layout.node("exploration_query:abc")?.snapshot.metadata?.preview == "Rosa.")
        #expect(layout.edges[0].meta["score"] == "0.8" && layout.edges[0].meta["why"] == "hand")
        #expect(layout.node("source:s1")?.sourceIds == ["s1"])
        // Round trip through this app's writer keeps the keys the old app used.
        let again = try #require(CanvasStore.decode(CanvasStore.encode(layout)))
        #expect(again == layout)
        let text = String(decoding: CanvasStore.encode(layout), as: UTF8.self)
        #expect(text.contains("\"ref_type\"") && text.contains("\"created_at\"") && text.contains("\"viewport\""))
    }

    @Test func journeyTurnsRoundTrip() throws {
        let t = JourneyTurn(id: "t1", notebookId: "nb", question: "Who?", answer: "Rosa [1].", sourcesUsed: ["s1"], filenames: ["a.pdf"], timestamp: Date(timeIntervalSince1970: 1_700_000_000))
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        let back = try d.decode(JourneyTurn.self, from: try e.encode(t))
        #expect(back == t)
        let text = String(decoding: try e.encode(t), as: UTF8.self)
        #expect(text.contains("\"query\"") && text.contains("\"answer_preview\"") && text.contains("\"sources_used\""))
    }
}

@Suite struct ConstellationTests {
    private func graph() -> GraphInsight {
        func n(_ id: String, _ type: String, _ m: Int, _ s: [String]) -> GraphInsight.Node { .init(id: id, name: id.capitalized, type: type, mentions: m, context: "", sourceIds: s) }
        let nodes = [n("rosa", "person", 12, ["s1", "s2"]), n("harbor", "company", 10, ["s1", "s2", "s3"]), n("austin", "location", 4, ["s1"]), n("daniel", "person", 3, ["s2"]),
                     n("kokoro", "product", 5, ["s4"]), n("tokyo", "location", 2, ["s4"]), n("yuki", "person", 2, ["s4"]), n("lonely", "concept", 1, ["s9"])]
        let edges = [GraphInsight.Edge(a: "rosa", b: "harbor", relation: "founded", weight: 6), .init(a: "rosa", b: "austin", relation: "", weight: 2), .init(a: "harbor", b: "austin", relation: "", weight: 3), .init(a: "rosa", b: "daniel", relation: "hired", weight: 2),
                     .init(a: "kokoro", b: "tokyo", relation: "", weight: 3), .init(a: "kokoro", b: "yuki", relation: "made by", weight: 2), .init(a: "tokyo", b: "yuki", relation: "", weight: 1)]
        return GraphInsight(nodes: nodes, edges: edges)
    }

    @Test func communitiesSplitTheTwoStories() {
        let groups = Constellation.communities(graph())
        let of = Dictionary(uniqueKeysWithValues: groups.enumerated().flatMap { gi, g in g.map { ($0, gi) } })
        #expect(of["rosa"] == of["harbor"] && of["harbor"] == of["austin"] && of["rosa"] == of["daniel"])
        #expect(of["kokoro"] == of["tokyo"] && of["tokyo"] == of["yuki"])
        #expect(of["rosa"] != of["kokoro"])
        #expect(of["lonely"] != nil)
        #expect(groups == Constellation.communities(graph()))             // deterministic
    }

    @Test func sceneHasHubsAndFilters() {
        let scene = Constellation.scene(graph())
        #expect(scene.stars.count == 8 && scene.links.count == 7)
        let hubs = scene.stars.filter(\.isHub)
        #expect(hubs.contains { $0.id == "rosa" || $0.id == "harbor" } && hubs.contains { $0.id == "kokoro" })
        let rosa = scene.star("rosa")!, daniel = scene.star("daniel")!
        #expect(rosa.size > daniel.size)
        #expect(scene.neighbours(of: "rosa") == ["harbor", "austin", "daniel"])
        // Stars of different clusters sit apart.
        let k = scene.star("kokoro")!
        let d = ((rosa.x - k.x) * (rosa.x - k.x) + (rosa.y - k.y) * (rosa.y - k.y) + (rosa.z - k.z) * (rosa.z - k.z)).squareRoot()
        #expect(d > 30)
        let only = Constellation.scene(graph(), limitTo: "s4")
        #expect(Set(only.stars.map(\.id)) == ["kokoro", "tokyo", "yuki"] && only.links.count == 3)
        #expect(scene.clusters.allSatisfy { $0.hue >= 0 && $0.hue < 1 })
    }
}

@Suite struct ConstellationSkyTests {
    private func graph() -> GraphInsight {
        func n(_ id: String, _ type: String, _ m: Int, _ s: [String]) -> GraphInsight.Node { .init(id: id, name: id.capitalized, type: type, mentions: m, context: "", sourceIds: s) }
        return GraphInsight(nodes: [n("rosa", "person", 12, ["s1", "s2"]), n("harbor", "company", 10, ["s1", "s2", "s3"]), n("kokoro", "product", 5, ["s4"]), n("yuki", "person", 2, ["s4"]), n("lonely", "concept", 1, ["s9"])],
                            edges: [.init(a: "rosa", b: "harbor", relation: "founded", weight: 6), .init(a: "kokoro", b: "yuki", relation: "made by", weight: 2)])
    }
    private func topics() -> TopicsInsight {
        TopicsInsight(topics: [
            .init(id: "t1", name: "Harbor's founding", keywords: ["harbor", "founding", "rosa", "austin", "coffee", "beans"], chunkCount: 40, sources: ["history.md", "press.md"], sample: "Rosa founded Harbor…", sourceIds: ["s1", "s2"], sourceCounts: ["history.md": 30, "press.md": 10]),
            .init(id: "t2", name: "Coffee sourcing", keywords: ["coffee", "beans", "farms", "harbor", "roast"], chunkCount: 12, sources: ["press.md", "farms.md"], sample: "", sourceIds: ["s2", "s3"]),
            .init(id: "t3", name: "Kokoro speech", keywords: ["kokoro", "voice", "tokyo", "neural"], chunkCount: 9, sources: ["kokoro.pdf"], sample: "", sourceIds: ["s4"]),
        ], chunksClustered: 61)
    }

    @Test func topicsBecomeHubsWithKeywordsAndEntities() {
        let scene = Constellation.scene(.init(graph: graph(), topics: topics()))
        #expect(scene.topics.count == 3 && scene.topics.allSatisfy(\.isHub))
        let t1 = scene.star(Constellation.topicStarId("t1"))!
        let t3 = scene.star(Constellation.topicStarId("t3"))!
        #expect(t1.size > t3.size)                                             // more passages, bigger star
        #expect(scene.keywords.filter { $0.topicId == "t1" }.count == 5)       // five key words a theme
        #expect(scene.star(Constellation.keywordStarId("t1", "harbor"))?.kind == .keyword)
        // Entities land in the theme whose sources they share; the stray forms a community of its own.
        #expect(scene.star("rosa")?.topicId == "t1" && scene.star("kokoro")?.topicId == "t3")
        #expect(scene.star("lonely")?.topicId == nil && scene.star("lonely") != nil)
        #expect(scene.members(of: "t1").contains { $0.id == "rosa" } && scene.members(of: "t1").contains { $0.kind == .keyword })
        // Topic ↔ topic links: t1 and t2 share harbor, coffee, beans (three of the top ten).
        let tt = scene.links.filter { $0.kind == .topic }
        #expect(tt.count == 1 && tt[0].relation.hasPrefix("share ") && tt[0].relation.contains("coffee"))
        #expect(t1.connections == 1 && t3.connections == 0)
        #expect(scene.clusters.count >= 4 && scene.clusters.filter { $0.topicId != nil }.count == 3)
    }

    @Test func enginePlacementWins() {
        // The engine says rosa belongs to t2 by meaning; the sky follows it rather than the shared-sources rule.
        let scene = Constellation.scene(.init(graph: graph(), topics: topics(), entityTopic: ["rosa": "t2"]))
        #expect(scene.star("rosa")?.topicId == "t2")
        let unknown = Constellation.scene(.init(graph: graph(), topics: topics(), entityTopic: ["rosa": "nope"]))
        #expect(unknown.star("rosa")?.topicId == "t1")                        // an unknown topic id falls back
    }

    @Test func topicLinksBySharedSources() {
        var t = topics().topics
        t[1].keywords = ["farms", "roast", "water"]                             // no shared words with t1 any more
        let links = Constellation.topicLinks(t)
        #expect(links.count == 0)                                              // t1/t2 share only s2
        t[1].sourceIds = ["s1", "s2"]
        #expect(Constellation.topicLinks(t).count == 1 && Constellation.topicLinks(t)[0].relation == "2 shared sources")
    }

    @Test func sourceFilterKeepsOnlyThatSky() {
        let only = Constellation.scene(.init(graph: graph(), topics: topics(), limitTo: "s4"))
        #expect(only.topics.map(\.name) == ["Kokoro speech"])
        #expect(Set(only.entities.map(\.id)) == ["kokoro", "yuki"])
        let topicsOnly = Constellation.scene(.init(topics: topics()))
        #expect(topicsOnly.topics.count == 3 && topicsOnly.entities.isEmpty && topicsOnly.keywords.count == 14)
    }

    @Test func explorationQuestionsParse() {
        let raw = """
        Here are some questions:
        1. How did Rosa fund Harbor's first roastery?
        - What role did Austin play in the founding?
        * Not a question
        Why did the founders choose coffee over tea, and what did it cost them?
        Short?
        5. Which farms supplied the first beans?
        6. One more that should be cut by the limit?
        """
        let q = InsightPrompts.questions(from: raw)
        #expect(q.count == 4)
        #expect(q[0] == "How did Rosa fund Harbor's first roastery?" && q[1] == "What role did Austin play in the founding?")
        #expect(!q.contains("Short?") && !q.contains { $0.contains("Not a question") })
        let prompt = InsightPrompts.questionPrompt(topic: "Harbor", keywords: ["coffee"], samples: ["x"], asked: ["Who founded it?"])
        #expect(prompt.contains("Harbor") && prompt.contains("Who founded it?"))
    }
}

@Suite struct CanvasPresentationTests {
    private func iso(_ daysAgo: Double) -> String { ISO8601DateFormatter().string(from: Date().addingTimeInterval(-daysAgo * 86_400)) }
    private func chip(_ id: String, card: String?, x: Double, y: Double, refType: String = "exploration_query", kind: String = CanvasNode.chatKind, created: String? = nil) -> CanvasNode {
        CanvasNode(id: id, kind: kind, refType: refType, refId: id, title: id, snapshot: .init(payload: id), x: x, y: y, topicId: card, createdAt: created)
    }
    private func layout() -> CanvasLayout {
        let card = CanvasNode(id: "card", kind: CanvasNode.topicKind, title: "Founding", snapshot: .init(payload: ""), x: 0, y: 0, width: 720, height: 300)
        let nodes = [card,
                     chip("q1", card: "card", x: 24, y: 60, created: iso(1)),
                     chip("q2", card: "card", x: 260, y: 60, created: iso(10)),
                     chip("a1", card: "card", x: 24, y: 172, refType: "audio", kind: CanvasNode.artifactKind, created: iso(60)),
                     chip("s1", card: nil, x: 900, y: 0, refType: "source", kind: CanvasNode.sourceKind),
                     chip("lone", card: "other", x: 1200, y: 0, created: iso(2))]
        let edges = [CanvasEdge(id: "e1", source: "q1", target: "s1", state: "provenance"), CanvasEdge(id: "e2", source: "q2", target: "lone", state: "user"),
                     CanvasEdge(id: "e3", source: "q1", target: "q2", state: "researched", meta: ["insight": "both lean on the 2014 memo"])]
        return CanvasLayout(nodes: nodes, edges: edges, topics: [CanvasTopic(id: "card", title: "Founding", centroid: [1, 0], members: 3)])
    }

    @Test func ranksReadInTimeOrder() {
        let r = CanvasPresentation.ranks(layout())
        #expect(r["q1"]?.index == 1 && r["q2"]?.index == 2 && r["a1"]?.index == 3 && r["a1"]?.total == 3)
        #expect(r["s1"] == nil && r["lone"] == nil)                           // a card of one, or no card, gets no number
    }

    @Test func compositionCountsKinds() {
        let c = CanvasPresentation.composition(layout())["card"]!
        #expect(c.first?.refType == "exploration_query" && c.first?.count == 2)
        #expect(c.contains { $0.refType == "audio" && $0.count == 1 })
    }

    @Test func recencyFadesWithAge() {
        #expect(CanvasPresentation.recency(nil) == 1)
        #expect(CanvasPresentation.recency(iso(0)) > 0.98)
        let mid = CanvasPresentation.recency(iso(20))
        #expect(mid > 0.7 && mid < 0.75)
        #expect(CanvasPresentation.recency(iso(400)) == 0.4)
        #expect(CanvasPresentation.date("2026-11-30T10:15:00.123456Z") != nil)  // Python's six digits
        #expect(CanvasPresentation.date("2026-11-30T10:15:00Z") != nil && CanvasPresentation.date("yesterday") == nil)
    }

    @Test func lensesHideWithoutRemoving() {
        let l = layout()
        #expect(CanvasPresentation.outsideWindow(l, seconds: nil).isEmpty)
        #expect(CanvasPresentation.outsideWindow(l, seconds: 7 * 86_400) == ["q2", "a1"])
        let h = CanvasPresentation.hidden(l, collapsed: ["other"], window: 7 * 86_400)
        #expect(h.nodes == ["q2", "a1", "lone"])
        #expect(h.edges == ["e2", "e3"])                                      // e1 touches nothing hidden
        #expect(l.nodes.count == 6)                                            // nothing was removed
    }

    @Test func dotsSkipJoinedPairs() {
        let l = layout()
        let cands = [CanvasCandidates.Candidate(a: "q1", b: "lone", score: 0.9, signal: "embed"), CanvasCandidates.Candidate(a: "q1", b: "q2", score: 0.8, signal: "concept"), CanvasCandidates.Candidate(a: "s1", b: "lone", score: 0.5, signal: "source")]
        let d = CanvasPresentation.dots(for: "q1", candidates: cands, edges: l.edges)
        #expect(d.map(\.b) == ["lone"])                                        // q1–q2 is already a researched edge
        #expect(CanvasPresentation.dots(for: "lone", candidates: cands, edges: l.edges).map(\.score) == [0.9, 0.5])
    }

    @Test func pendingCountsWhatIsNotOnTheMap() {
        let onMap = [CanvasNode(id: CanvasNode.derivedId(refType: "exploration_query", refId: "q1"), kind: CanvasNode.chatKind, refType: "exploration_query", refId: "q1", title: "Who founded Harbor?", snapshot: .init(payload: "")),
                     CanvasNode(id: "artifact:a1", kind: CanvasNode.artifactKind, refType: "audio", refId: "a1", title: "Podcast", snapshot: .init(payload: ""))]
        let l = CanvasLayout(nodes: onMap)
        let turns = [JourneyTurn(id: "q1", notebookId: "nb", question: "Who founded Harbor?", answer: "a", sourcesUsed: [], filenames: []),
                     JourneyTurn(id: "new", notebookId: "nb", question: "What changed in 2015?", answer: "a", sourcesUsed: [], filenames: []),
                     JourneyTurn(id: "admin", notebookId: "nb", question: "@collector status", answer: "a", sourcesUsed: [], filenames: [])]
        #expect(CanvasPresentation.pending(turns: turns, artifactIds: ["a1", "fresh"], layout: l) == 2)   // one new question, one new artifact
    }

    @Test func edgeLanguageAndCaptions() {
        #expect(CanvasPresentation.edgeStyles.map(\.state) == CanvasEdge.states)
        #expect(CanvasPresentation.style(for: "provenance").directed && CanvasPresentation.style(for: "researched").directed && !CanvasPresentation.style(for: "user").directed)
        #expect(CanvasPresentation.style(for: "unknown").state == "user")
        let l = layout()
        #expect(CanvasPresentation.caption(l.edges[0]) == "" && CanvasPresentation.caption(l.edges[2]) == "both lean on the 2014 memo")
        #expect(CanvasPresentation.caption(CanvasEdge(source: "a", target: "b", state: "tension", meta: ["severity": "high"])) == "high")
        #expect(CanvasPresentation.look(refType: "audio", studioKind: nil, insightKind: nil).playable && CanvasPresentation.look(refType: "exploration_query", studioKind: nil, insightKind: nil).label == "Question")
        #expect(CanvasPresentation.look(refType: "insight", studioKind: nil, insightKind: "timeline").label == "Timeline")
        let slot = CanvasPresentation.nextSlot(in: l.nodes[0], members: l.members(of: "card"))
        #expect(slot.x == CanvasPopulate.cardPadding && slot.y > 36 + CanvasPopulate.cardPadding)   // fourth slot: row two, column one
    }
}
