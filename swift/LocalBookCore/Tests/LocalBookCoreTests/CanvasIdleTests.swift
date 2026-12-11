import Foundation
import Testing
@testable import LocalBookCore

@Suite struct CanvasIdleTests {
    private func chat(_ id: String, topic: String? = nil, insight: String? = nil) -> CanvasNode {
        CanvasNode(id: CanvasNode.derivedId(refType: "exploration_query", refId: id), kind: CanvasNode.chatKind, refType: "exploration_query", refId: id, title: "Q " + id,
                   snapshot: .init(payload: "Q " + id, metadata: .init(answered: true, researchInsight: insight)), topicId: topic)
    }
    private func cand(_ a: String, _ b: String, _ score: Double) -> CanvasCandidates.Candidate {
        .init(a: CanvasNode.derivedId(refType: "exploration_query", refId: a), b: CanvasNode.derivedId(refType: "exploration_query", refId: b), score: score, signal: "embed")
    }
    private func qid(_ id: String) -> String { CanvasNode.derivedId(refType: "exploration_query", refId: id) }

    @Test func curatorEdgesAreConfidentBoundedAndNew() {
        var layout = CanvasLayout(nodes: ["a", "b", "c", "d", "e", "f"].map { chat($0, topic: "T") })
        layout.upsert(CanvasEdge(source: qid("a"), target: qid("b"), state: "user"))     // already joined by the user
        let cands = [cand("a", "b", 0.9), cand("a", "c", 0.8), cand("b", "c", 0.7), cand("c", "d", 0.66), cand("d", "e", 0.65), cand("e", "f", 0.64), cand("a", "zz", 0.99)]
        let drawn = CanvasIdle.curatorEdges(candidates: cands, layout: layout)
        #expect(drawn.count == CanvasIdle.maxNewEdges)
        #expect(drawn.allSatisfy { $0.state == "curator" && $0.meta["origin"] == CanvasIdle.origin && Double($0.meta["score"] ?? "0")! >= CanvasIdle.minScore })
        #expect(!drawn.contains { Set([$0.source, $0.target]) == Set([qid("a"), qid("b")]) })      // not the user's pair
        #expect(!drawn.contains { $0.source == qid("zz") || $0.target == qid("zz") })             // not a node that left the map
        #expect(drawn.first?.meta["score"] == "0.80")
        // Drawing them, then asking again, draws nothing new.
        for e in drawn { layout.upsert(e) }
        #expect(CanvasIdle.curatorEdges(candidates: cands, layout: layout).isEmpty)                // e–f is under the bar
    }

    @Test func gapsFirstThenOrphans() {
        let gap = JourneyTurn(id: "g1", notebookId: "nb", question: "Who is the CFO?", answer: "I couldn't find that in your documents.", sourcesUsed: [], filenames: [])
        let fine = JourneyTurn(id: "f1", notebookId: "nb", question: "Where is HQ?", answer: "Austin [1].", sourcesUsed: ["s1"], filenames: ["a.pdf"])
        let gaps = CanvasGaps.find([gap, fine])
        var layout = CanvasLayout(nodes: [chat("g1"), chat("f1", topic: "T"), chat("o1"), chat("o2", insight: "already looked up")])
        let next = CanvasIdle.nextGap(gaps, layout: layout)
        #expect(next?.node.id == qid("g1") && next?.gap.reason == "the answer wasn't in your sources")
        // Once researched (edge or note), the gap is not picked again.
        layout = CanvasIdle.noting(layout, node: qid("g1"), insight: "CFO — Jane Doe", url: "https://example.org")
        #expect(CanvasIdle.nextGap(gaps, layout: layout) == nil)
        #expect(layout.node(qid("g1"))?.snapshot.metadata?.researchInsight == "CFO — Jane Doe")
        // The orphan with one end in a card wins; a pair of two orphans, or one already looked up, does not.
        let cands = [cand("o1", "f1", 0.7), cand("o1", "g1", 0.95), cand("o2", "f1", 0.99)]
        let top = CanvasIdle.topOrphan(layout: layout, candidates: cands)
        #expect(top?.node.id == qid("o1") && top?.partner == qid("f1"))
        #expect(CanvasIdle.bestPartner(for: qid("o1"), candidates: cands)?.id == qid("g1"))
        #expect(CanvasIdle.bestPartner(for: qid("f1"), candidates: [cand("f1", "o1", 0.5)]) == nil)
    }

    @Test func insightAndEdgeShape() {
        let long = String(repeating: "x", count: 300)
        #expect(CanvasIdle.insight(title: "Title", snippet: "Snippet") == "Title — Snippet")
        #expect(CanvasIdle.insight(title: "Title", snippet: "").count == 5)
        #expect(CanvasIdle.insight(title: "T", snippet: long).count == 280)
        #expect(CanvasIdle.query(for: "@research  who is the CFO? ") == "who is the CFO?")
        let e = CanvasIdle.researchedEdge(from: "a", to: "b", insight: "i", url: "u", query: "q", reason: "r")
        #expect(e.state == "researched" && e.meta["insight"] == "i" && e.meta["origin"] == CanvasIdle.origin && e.id == CanvasEdge.pairId("a", "b", "researched"))
        #expect(CanvasPresentation.caption(e) == "i")
        // The research note survives a round trip through the document's JSON, under the old app's keys.
        let layout = CanvasIdle.noting(CanvasLayout(nodes: [chat("g1")]), node: qid("g1"), insight: "found", url: "https://x")
        let json = String(decoding: CanvasStore.encode(layout), as: UTF8.self)
        #expect(json.contains("\"research_insight\":\"found\"") && json.contains("\"research_url\""))
        #expect(CanvasStore.decode(CanvasStore.encode(layout))?.node(qid("g1"))?.snapshot.metadata?.researchUrl == "https://x")
    }
}
