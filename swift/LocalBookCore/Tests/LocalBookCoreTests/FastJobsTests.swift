import Foundation
import Testing
@testable import LocalBookCore

/// The fast-jobs course's pure half: the gold set, routing replies, follow-up and rewrite grading, the decision head and the profiles.
@Suite("Fast jobs")
struct FastJobsTests {
    static func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }

    @Test("the gold set covers every route with seeds and held-out lines")
    func goldSet() {
        for r in FastJobs.routes {
            #expect(FastJobs.seeds.contains { $0.route == r })
            #expect(FastJobs.heldOut.contains { $0.route == r })
        }
        #expect(Set(FastJobs.utterances.map(\.text)).count == FastJobs.utterances.count)
        #expect(FastJobs.utterances.allSatisfy { FastJobs.routes.contains($0.route) })
    }

    @Test("a reply names a route however it is dressed")
    func routeParsing() {
        #expect(FastJobs.route(in: "deep") == "deep")
        #expect(FastJobs.route(in: "The action is: **Record**.") == "record")
        #expect(FastJobs.route(in: "I think they want to ask a question") == "ask")
        #expect(FastJobs.route(in: "nothing here") == nil)
    }

    @Test("follow-ups: three good questions pass; a repeat, prose or two questions lose")
    func followUps() {
        let c = FastJobs.followUpCases[0]
        let good = #"{"questions": ["Who signs off on the credit?", "How large is the late shipment credit?", "What does Marcus Lindqvist handle?"]}"#
        #expect(Self.near(FastJobs.gradeFollowUps(c, reply: good).score, 1))
        let two = #"{"questions": ["Who signs off on the credit?", "How large is the credit after two days?"]}"#
        #expect(FastJobs.gradeFollowUps(c, reply: two).score < 0.6)
        let repeat_ = #"{"questions": ["What happens when a shipment is late?", "Why is the sky blue today?", "Credits"]}"#
        #expect(FastJobs.gradeFollowUps(c, reply: repeat_).score == 0)
        #expect(FastJobs.gradeFollowUps(c, reply: "Here are some questions...").score == 0)
    }

    @Test("rewrites: two distinct queries that keep the subject pass")
    func rewrites() {
        let c = FastJobs.rewriteCases[0]
        #expect(Self.near(FastJobs.gradeRewrite(c, reply: "Mountain region revenue growth June 2023\nMountain accounts year over year increase").score, 1))
        #expect(FastJobs.gradeRewrite(c, reply: "How fast did the Mountain region grow in the year to June 2023?\nHow fast did the Mountain region grow in the year to June 2023?").score == 0)
        #expect(FastJobs.gradeRewrite(c, reply: "1. Mountain growth rate 2023").score < 0.5)
        #expect(FastJobs.gradeRewrite(c, reply: "").score == 0)
    }

    @Test("the decision head: trained from examples, decides, learns, measures itself, gates a retrain")
    func head() {
        var h = FastJobs.DecisionHead.trained([([1, 0, 0], "ask"), ([0.9, 0.1, 0], "ask"), ([0, 1, 0], "note"), ([0, 0.9, 0.1], "note")])
        let d = h.decide([0.8, 0.2, 0])!
        #expect(d.label == "ask" && !d.unsure && d.margin > 0.1)
        let tie = h.decide([0.5, 0.5, 0])!
        #expect(tie.unsure)
        h.learn([0, 0, 1], label: "record")
        #expect(h.decide([0, 0, 1])?.label == "record")
        let gold: [(vector: [Float], label: String)] = [([1, 0, 0], "ask"), ([0, 1, 0], "note"), ([0, 0, 1], "record"), ([0.5, 0.5, 0], "ask")]
        let a = h.accuracy(gold)
        #expect(a.total == 4 && a.correct >= 3 && a.unsure == 1)
        var worse = h; worse.prototypes.removeAll { $0.label == "record" }
        #expect(FastJobs.DecisionHead.accepts(h, over: worse, gold: gold) && !FastJobs.DecisionHead.accepts(worse, over: h, gold: gold))
        let data = try! JSONEncoder().encode(h)
        #expect((try? JSONDecoder().decode(FastJobs.DecisionHead.self, from: data))?.prototypes.count == 3)
    }

    @Test("profiles: a run on an M5 projects slower onto an M2, and memory fit follows the working set")
    func profiles() {
        let m2 = FastJobs.profiles.first { $0.chip == "M2" }!
        #expect(FastJobs.bandwidth(ofChip: "Apple M5 Pro") == 300 && FastJobs.bandwidth(ofChip: "Apple M5") == 153 && FastJobs.bandwidth(ofChip: "Intel") == nil)
        #expect(Self.near(FastJobs.project(seconds: 2, measuredBandwidth: 300, onto: m2), 6))
        #expect(FastJobs.fit(modelsGB: 4.5, on: m2) == "fits")
        #expect(FastJobs.fit(modelsGB: 7.2, on: m2) == "fits" || FastJobs.fit(modelsGB: 7.2, on: m2) == "tight")
        #expect(FastJobs.fit(modelsGB: 12, on: m2) == "too big")
        let r = FastJobs.Result(setup: "Answer model alone", modelId: "x", family: "f", device: "d", bandwidth: 300, routingCorrect: 20, routingTotal: 24, routingUnsure: 0,
                                routingSeconds: 1, followUps: 0.9, followUpSeconds: 2, rewrites: 0.8, rewriteSeconds: 1.5, modelGB: 4.2, problems: [])
        let p = r.projected(m2)
        #expect(Self.near(p.routing, 3) && Self.near(p.followUps ?? 0, 6))
        let md = FastJobs.markdown([r], answerModelGB: 4.2, profile: m2)
        #expect(md.contains("| Answer model alone | 83% (20/24) |") && md.contains("Projected onto M2 · 16 GB") && md.contains("fits (4.2 GB)"))
    }

    @Test("the bar: a faster, equally right set-up that fits passes; a slower or lossy one does not")
    func bar() {
        let base = FastJobs.Result(setup: "Answer model alone", modelId: "g", family: "f", device: "d", bandwidth: 300, routingCorrect: 20, routingTotal: 24, routingUnsure: 0,
                                   routingSeconds: 1.5, followUps: 0.9, followUpSeconds: 3, rewrites: 0.8, rewriteSeconds: 2, modelGB: 4.2, problems: [])
        let fast = FastJobs.Result(setup: "phi-4-mini", modelId: "p", family: "f", device: "d", bandwidth: 300, routingCorrect: 21, routingTotal: 24, routingUnsure: 0,
                                   routingSeconds: 0.5, followUps: 0.85, followUpSeconds: 1, rewrites: 0.75, rewriteSeconds: 0.7, modelGB: 2.3, problems: [])
        let v = FastJobs.verdict(fast, against: base, answerModelGB: 4.2)
        #expect(v.passes, "\(v.lines)")
        var lossy = fast; lossy.routingCorrect = 18
        #expect(!FastJobs.verdict(lossy, against: base, answerModelGB: 4.2).passes)
        var slow = fast; slow.followUpSeconds = 2.5; slow.rewriteSeconds = 1.8
        #expect(!FastJobs.verdict(slow, against: base, answerModelGB: 4.2).passes)
        var big = fast; big.modelGB = 6
        #expect(!FastJobs.verdict(big, against: base, answerModelGB: 4.2).passes)
        var head = fast; head.setup = "Decision head"; head.modelGB = 0; head.followUps = nil; head.rewrites = nil; head.followUpSeconds = nil; head.rewriteSeconds = nil; head.routingSeconds = 0.05; head.routingUnsure = 5
        #expect(!FastJobs.verdict(head, against: base, answerModelGB: 4.2).passes)
        head.routingUnsure = 2
        #expect(FastJobs.verdict(head, against: base, answerModelGB: 4.2).passes)
        let md = FastJobs.markdown([base, fast], answerModelGB: 4.2, profile: FastJobs.profiles[0])
        #expect(md.contains("## The bar") && md.contains("phi-4-mini: PASSES the bar"))
    }
}
