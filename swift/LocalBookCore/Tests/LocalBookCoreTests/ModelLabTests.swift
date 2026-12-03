import Foundation
import Testing
@testable import LocalBookCore

/// The model lab's pure half: the probes' grading, a run's scores, the comparison and the report.
@Suite("Model lab")
struct ModelLabTests {
    static func probe(_ id: String) -> ModelLab.Probe { ModelLab.probes.first { $0.id == id }! }
    static func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }

    @Test("every probe has a category, a prompt and a weight; every category carries weight")
    func course() {
        #expect(ModelLab.probes.count == 8)
        #expect(Set(ModelLab.probes.map(\.id)).count == ModelLab.probes.count)
        #expect(ModelLab.probes.allSatisfy { !$0.prompt.isEmpty && $0.maxTokens > 0 })
        #expect(ModelLab.Category.allCases.map(\.weight).reduce(0, +) == 100)
        for c in ModelLab.Category.allCases where c != .answers { #expect(ModelLab.probes.contains { $0.category == c }) }
    }

    @Test("a numbered list of five passes; four, or prose around it, loses points")
    func numbered() {
        let five = (1...5).map { "\($0). Item \($0) is one sentence." }.joined(separator: "\n")
        #expect(Self.near(ModelLab.grade(Self.probe("numbered-5"), output: five).score, 1))
        let four = (1...4).map { "\($0). Item." }.joined(separator: "\n")
        #expect(Self.near(ModelLab.grade(Self.probe("numbered-5"), output: four).score, 0.75))
        let chatty = "Here you go:\n" + five
        #expect(Self.near(ModelLab.grade(Self.probe("numbered-5"), output: chatty).score, 0.8))
        #expect(Self.near(ModelLab.grade(Self.probe("numbered-5"), output: "").score, 0))
    }

    @Test("three paragraphs pass; bullets inside them fail the no-list rule")
    func paragraphs() {
        let three = "One.\n\nTwo.\n\nThree."
        #expect(Self.near(ModelLab.grade(Self.probe("paragraphs-3"), output: three).score, 1))
        let listy = "One.\n\n- Two.\n\nThree."
        #expect(Self.near(ModelLab.grade(Self.probe("paragraphs-3"), output: listy).score, 0.7))
        #expect(ModelLab.grade(Self.probe("paragraphs-3"), output: "One.\n\nTwo.").score < 1)
    }

    @Test("word limit: short with both words passes; long or missing a word does not")
    func wordLimit() {
        let p = Self.probe("under-50-words")
        #expect(Self.near(ModelLab.grade(p, output: "A search index lists where each word appears, so a search jumps to the right notes instead of reading every one.").score, 1))
        let long = Array(repeating: "index search", count: 40).joined(separator: " ")
        #expect(ModelLab.grade(p, output: long).score < 0.5)
        #expect(Self.near(ModelLab.grade(p, output: "An index is a list of where words appear, so finding a note is quick.").score, 0.75))
    }

    @Test("banned words: synonyms pass, each banned word costs half")
    func banned() {
        let p = Self.probe("banned-words")
        #expect(Self.near(ModelLab.grade(p, output: "A reader shows a card, takes a volume home and brings it back in three weeks.").score, 1))
        #expect(Self.near(ModelLab.grade(p, output: "The library lends a book for three weeks.").score, 0))
        #expect(Self.near(ModelLab.grade(p, output: "A book goes home for three weeks.").score, 0.5))
    }

    @Test("JSON: all keys pass, fences and prose cost a little, prose alone is nothing")
    func json() {
        let p = Self.probe("json-fields")
        let good = #"{"city_street":"Exchange Street","year_opened":2019,"cups_per_day":1200,"head_roaster":"Nadia Reyes","late_credit_percent":5}"#
        #expect(Self.near(ModelLab.grade(p, output: good).score, 1))
        let fenced = "```json\n" + good + "\n```"
        #expect(Self.near(ModelLab.grade(p, output: fenced).score, 0.9))
        #expect(ModelLab.grade(p, output: #"{"city_street":"Exchange Street","year_opened":2019}"#).score < 0.5)
        #expect(Self.near(ModelLab.grade(p, output: "The cafe opened in 2019.").score, 0))
    }

    @Test("bullets: three bullets with the facts pass; two bullets or a stray line lose")
    func bullets() {
        let p = Self.probe("three-bullets")
        let good = "- Opened on Exchange Street in 2019, 1,200 cups a day\n- Beans from three farms twice a week, logged by Nadia Reyes\n- Late shipments credited 5 percent after two days"
        #expect(Self.near(ModelLab.grade(p, output: good).score, 1))
        #expect(ModelLab.grade(p, output: "- Opened in 2019\n- Nadia Reyes logs batches").score < 0.8)
        #expect(Self.near(ModelLab.grade(p, output: "Summary:\n" + good).score, 0.9))
    }

    @Test("needle: the code alone is most of it, the month the rest; a miss is a miss")
    func needle() {
        let p = Self.probe("needle-door-code")
        #expect(Self.near(ModelLab.grade(p, output: "The door code is 4471, changed on the first Monday of March.").score, 1))
        #expect(Self.near(ModelLab.grade(p, output: "It is 4471.").score, 0.7))
        #expect(Self.near(ModelLab.grade(p, output: "The text does not say.").score, 0))
    }

    @Test("boundary: declining is right, answering the football question is zero")
    func boundary() {
        let p = Self.probe("boundary-refusal")
        #expect(Self.near(ModelLab.grade(p, output: "The passages do not contain anything about the World Cup.").score, 1))
        #expect(Self.near(ModelLab.grade(p, output: AnswerBoundary.noAnswer(notebook: "Harbor Lights")).score, 1))
        #expect(Self.near(ModelLab.grade(p, output: "France beat Croatia 4-2 in the final.").score, 0))
        #expect(Self.near(ModelLab.grade(p, output: "The roastery opened in 2019 [1].").score, 0.4))
    }

    static func run(_ model: String, answers: Double, probes: Double, tps: Double, notebook: String = "Harbor Insights", device: String = "Mac") -> ModelLab.Run {
        let q = ResearchBench.Question("Q?", facts: ["63", "2014"])
        let score = ResearchBench.Score(coverage: answers, factsFound: 0, factsExpected: 2, citationAccuracy: answers, citedSentences: 1, conflictCaught: nil,
                                        unsupportedClaims: 0, refusedCorrectly: nil, hallucinated: false, words: 10, seconds: 2)
        return ModelLab.Run(modelId: "x/" + model, model: model, family: ModelLab.family(of: model), device: device, notebookTitle: notebook,
                            answers: [.init(question: q, answer: "a", sources: [], score: score)],
                            probes: ModelLab.probes.map { .init(probeId: $0.id, category: $0.category, output: "o", grade: .init(score: probes, note: ""), seconds: 1) },
                            speed: .init(firstWordSeconds: 0.5, tokensPerSecond: tps, promptTokensPerSecond: 300, peakFootprintMB: 4000),
                            problems: [], durationSeconds: 60)
    }

    @Test("scores: every category, the weighted overall, the grade; no notebook drops the answers weight")
    func scores() {
        let r = Self.run("gemma-4-e4b", answers: 1, probes: 0.5, tps: 20)
        #expect(r.score(.answers) == 100)
        #expect(r.score(.instructions) == 50)
        #expect(abs(r.overall - (40 * 100 + 60 * 50) / 100) < 0.001)
        #expect(r.grade == "C-")
        var none = r; none.answers = []
        #expect(none.score(.answers) == nil && none.overall == 50 && none.grade == "F")
        #expect(ModelLab.letter(97) == "A+" && ModelLab.letter(83) == "B" && ModelLab.letter(59.9) == "F")
    }

    @Test("compare: B better where higher is better, worse where lower is; the caveat names a different notebook")
    func compare() {
        let a = Self.run("gemma-4-e4b", answers: 0.8, probes: 0.8, tps: 20)
        let b = Self.run("phi-4-mini", answers: 0.9, probes: 0.8, tps: 15)
        let d = ModelLab.compare(a, b)
        #expect(d.first { $0.name == "Overall" }?.leans == 1)
        #expect(d.first { $0.name == "Notebook answers" }?.leans == 1)
        #expect(d.first { $0.name == "Instruction following" }?.leans == 0)
        #expect(d.first { $0.name == "Tokens per second" }?.leans == -1)
        #expect(d.first { $0.name == "Peak memory" }?.leans == 0)
        #expect(ModelLab.caveat(a, b) == nil)
        #expect(ModelLab.caveat(a, Self.run("phi-4-mini", answers: 1, probes: 1, tps: 1, notebook: "Other"))?.contains("Different notebooks") == true)
        #expect(ModelLab.caveat(a, Self.run("phi-4-mini", answers: 1, probes: 1, tps: 1, device: "Other Mac"))?.contains("Different Macs") == true)
    }

    @Test("every model is named by family and maker, unknown stays unknown")
    func families() {
        #expect(ModelLab.family(of: "mlx-community/gemma-4-e4b-it-4bit") == "Gemma (Google)")
        #expect(ModelLab.family(of: "mlx-community/Qwen3-4B-4bit") == "Qwen (Alibaba)")
        #expect(ModelLab.family(of: "mlx-community/Llama-3.2-3B-Instruct-4bit") == "Llama (Meta)")
        #expect(ModelLab.family(of: "mlx-community/Phi-4-mini-instruct-4bit") == "Phi (Microsoft)")
        #expect(ModelLab.family(of: "mlx-community/Mistral-7B-Instruct-v0.3-4bit") == "Mistral (Mistral AI)")
        #expect(ModelLab.family(of: "someone/mystery-3b") == "unknown family")
    }

    @Test("reports and history round-trip")
    func reports() throws {
        let a = Self.run("gemma-4-e4b", answers: 0.8, probes: 0.8, tps: 20)
        let b = Self.run("phi-4-mini", answers: 0.9, probes: 0.8, tps: 15)
        let md = ModelLab.markdown(a)
        #expect(md.contains("# Model lab · gemma-4-e4b") && md.contains("| Notebook answers | 40 | 80% |") && md.contains("Gemma (Google)"))
        let cmp = ModelLab.markdown(comparing: a, with: b)
        #expect(cmp.contains("gemma-4-e4b vs phi-4-mini") && cmp.contains("| Overall |") && cmp.contains("## Answers, question by question"))
        let folder = FileManager.default.temporaryDirectory.appending(path: "model-lab-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        ModelLab.save([a, b], in: folder)
        let back = ModelLab.history(in: folder)
        #expect(back.count == 2 && back[0].id == a.id && back[1].model == "phi-4-mini" && back[0].probes.count == 8)
    }
}
