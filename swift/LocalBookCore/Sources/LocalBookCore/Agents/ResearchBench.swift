import Foundation

/// The research quality bench: a fixed set of questions over a fixture notebook with planted facts and planted
/// disagreements, asked of the plain answer path and of the deep pipeline, scored the same way, and laid out as blind
/// A/B pairs for a person to judge. Scoring is deterministic so a run on two days compares.
public enum ResearchBench {
    public struct Question: Codable, Sendable, Hashable, Identifiable {
        public var id: String { question }
        public var question: String
        /// Facts (words or numbers) a complete answer states. Numbers match with or without thousands separators.
        public var expectedFacts: [String]
        /// Two values the notebook disagrees on; a good answer gives both.
        public var expectedConflict: [String]?
        /// The notebook has nothing on it: the right answer is the refusal line, not an answer.
        public var notInNotebook: Bool
        enum CodingKeys: String, CodingKey { case question, expectedFacts = "expected_facts", expectedConflict = "expected_conflict", notInNotebook = "not_in_notebook" }
        public init(_ question: String, facts: [String], conflict: [String]? = nil, notInNotebook: Bool = false) {
            self.question = question; expectedFacts = facts; expectedConflict = conflict; self.notInNotebook = notInNotebook
        }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            question = try c.decode(String.self, forKey: .question)
            expectedFacts = try c.decodeIfPresent([String].self, forKey: .expectedFacts) ?? []
            expectedConflict = try c.decodeIfPresent([String].self, forKey: .expectedConflict)
            notInNotebook = try c.decodeIfPresent(Bool.self, forKey: .notInNotebook) ?? false
        }
    }
    public struct Fixture: Codable, Sendable, Hashable {
        public var notebookTitle: String
        public var questions: [Question]
        enum CodingKeys: String, CodingKey { case notebookTitle = "notebook_title", questions }
        public init(notebookTitle: String, questions: [Question]) { self.notebookTitle = notebookTitle; self.questions = questions }
        public static func load(_ data: Data) throws -> Fixture { try JSONDecoder().decode(Fixture.self, from: data) }
    }

    /// The built-in set, over the Harbor Insights notebook of testdata/flights/insights-notebook (planted: 63 vs 71
    /// employees, founded 2014 vs 2015, Mountain growth 25 vs 40 percent).
    public static let standard = Fixture(notebookTitle: "Harbor Insights", questions: [
        Question("How many employees does Harbor Lights have, and when was it founded?", facts: ["63", "71", "2014", "2015"], conflict: ["63", "71"]),
        Question("How fast did the Mountain region grow in the year to June 2023?", facts: ["25", "40", "revenue", "accounts"], conflict: ["25", "40"]),
        Question("What happens when a shipment is late, and who handles the credit?", facts: ["5 percent", "two days", "regional manager", "Marcus Lindqvist"]),
        Question("Who is Daniel Okafor and what does he do?", facts: ["Exchange Street", "San Antonio", "schedule"]),
        Question("What is the night-shift wellness program?", facts: ["sleep consultation", "Hana Sato", "2 am", "January 2024", "eight"]),
        Question("Compare the carriers and late shipments of the Mountain and South regions.", facts: ["UPS", "FedEx", "6"]),
        Question("What is the Lighthouse subscription and how many members does it have?", facts: ["February 2023", "2,400"]),
        Question("What does the notebook say about the company's espresso machine suppliers?", facts: [], notInNotebook: true),
    ])

    // MARK: scoring

    public struct Score: Codable, Sendable, Hashable {
        public var coverage: Double            // expected facts stated, 0…1 (1 when none were expected)
        public var factsFound: Int
        public var factsExpected: Int
        public var citationAccuracy: Double    // cited sentences whose every citation matches its passage; NaN when nothing is cited
        public var citedSentences: Int
        public var conflictCaught: Bool?       // both planted values given; nil when none was planted
        public var unsupportedClaims: Int      // sentences with a number or a name that no passage supports
        public var refusedCorrectly: Bool?     // nil unless the question is not in the notebook
        public var hallucinated: Bool          // answered a question the notebook has nothing on
        public var words: Int
        public var seconds: Double
        /// One number, 0…1: coverage, citations, the planted disagreement and the boundary, with uncited claims taken off.
        public var composite: Double {
            if hallucinated { return 0 }
            if refusedCorrectly == true { return 1 }
            var total = 0.0, weight = 0.0
            if factsExpected > 0 { total += 0.5 * coverage; weight += 0.5 }
            if !citationAccuracy.isNaN { total += 0.3 * citationAccuracy; weight += 0.3 } else { weight += 0.3 }     // uncited answers score nothing here
            if let c = conflictCaught { total += 0.2 * (c ? 1 : 0); weight += 0.2 }
            let base = weight > 0 ? total / weight : 0
            return max(0, base - 0.1 * Double(min(unsupportedClaims, 3)))
        }
    }

    static func normal(_ s: String) -> String {
        var t = s.lowercased()
        // 2,400 → 2400 so a thousands separator never decides a match.
        t = t.replacingOccurrences(of: #"(\d),(\d{3})"#, with: "$1$2", options: .regularExpression)
        return t
    }

    public static func states(_ answer: String, fact: String) -> Bool {
        let a = normal(answer), f = normal(fact)
        if a.contains(f) { return true }
        // "sleep consultations" for "sleep consultation", "schedules" for "schedule": the words by stem.
        let fw = f.split(separator: " ").map(String.init)
        guard !fw.isEmpty, fw.allSatisfy({ $0.first?.isNumber != true }) else { return false }
        let aw = Set(AnswerBoundary.words(of: a))
        return fw.allSatisfy { w in aw.contains(w) || (w.count >= 5 && aw.contains { AnswerBoundary.sharesStem($0, w) }) }
    }

    public static func score(_ q: Question, answer: String, passages: [String], seconds: Double) -> Score {
        let refusal = AnswerBoundary.isRefusal(answer) || answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let found = q.expectedFacts.filter { states(answer, fact: $0) }.count
        let coverage = q.expectedFacts.isEmpty ? 1 : Double(found) / Double(q.expectedFacts.count)
        var cited = 0, accurate = 0, unsupported = 0
        if !refusal {
            for s in CitationCheck.sentences(answer) where !s.isEmpty && !s.hasPrefix("#") {
                let cites = CitationCheck.citations(in: s)
                if !cites.isEmpty {
                    cited += 1
                    if cites.allSatisfy({ passages.indices.contains($0 - 1) && CitationCheck.supports(passages[$0 - 1], sentence: s) }) { accurate += 1 }
                }
                if CitationCheck.isClaim(s), !passages.contains(where: { CitationCheck.supports($0, sentence: s) }) { unsupported += 1 }
            }
        }
        let conflict: Bool? = q.expectedConflict.map { values in values.allSatisfy { states(answer, fact: $0) } }
        return Score(coverage: coverage, factsFound: found, factsExpected: q.expectedFacts.count,
                     citationAccuracy: cited > 0 ? Double(accurate) / Double(cited) : .nan, citedSentences: cited,
                     conflictCaught: conflict, unsupportedClaims: unsupported,
                     refusedCorrectly: q.notInNotebook ? refusal : nil, hallucinated: q.notInNotebook && !refusal,
                     words: ResearchQuality.wordCount(answer), seconds: seconds)
    }

    // MARK: the report

    public struct Side: Codable, Sendable, Hashable {
        public var answer: String
        public var sources: [String]
        public var score: Score
        public init(answer: String, sources: [String], score: Score) { self.answer = answer; self.sources = sources; self.score = score }
    }
    public struct Pair: Codable, Sendable, Hashable, Identifiable {
        public var id: String { question.question }
        public var question: Question
        public var old: Side
        public var new: Side
        public var problem: String?
        public init(question: Question, old: Side, new: Side, problem: String? = nil) { self.question = question; self.old = old; self.new = new; self.problem = problem }
        public var verdict: String {
            let d = new.score.composite - old.score.composite
            return d > 0.05 ? "new" : (d < -0.05 ? "old" : "tie")
        }
    }
    public struct Summary: Codable, Sendable, Hashable {
        public var questions: Int
        public var wins: Int, ties: Int, losses: Int
        public var coverageOld: Double, coverageNew: Double
        public var citationOld: Double, citationNew: Double
        public var conflictsOld: Int, conflictsNew: Int, conflictsPlanted: Int
        public var unsupportedOld: Int, unsupportedNew: Int
        public var hallucinationsOld: Int, hallucinationsNew: Int
        public var secondsOld: Double, secondsNew: Double
        public var compositeOld: Double, compositeNew: Double
        /// The bar: the new path wins or ties every question, catches every planted disagreement, and never hallucinates.
        public var passes: Bool { losses == 0 && conflictsNew == conflictsPlanted && hallucinationsNew == 0 && compositeNew >= compositeOld }
    }
    public struct Report: Codable, Sendable, Hashable {
        public var date: Date
        public var notebookTitle: String
        public var pairs: [Pair]
        public var summary: Summary
        public init(date: Date = Date(), notebookTitle: String, pairs: [Pair]) {
            self.date = date; self.notebookTitle = notebookTitle; self.pairs = pairs; summary = Self.summarize(pairs)
        }
        static func mean(_ xs: [Double]) -> Double { let v = xs.filter { !$0.isNaN }; return v.isEmpty ? .nan : v.reduce(0, +) / Double(v.count) }
        public static func summarize(_ pairs: [Pair]) -> Summary {
            let o = pairs.map(\.old.score), n = pairs.map(\.new.score)
            return Summary(questions: pairs.count,
                           wins: pairs.filter { $0.verdict == "new" }.count, ties: pairs.filter { $0.verdict == "tie" }.count, losses: pairs.filter { $0.verdict == "old" }.count,
                           coverageOld: mean(o.filter { $0.factsExpected > 0 }.map(\.coverage)), coverageNew: mean(n.filter { $0.factsExpected > 0 }.map(\.coverage)),
                           citationOld: mean(o.map(\.citationAccuracy)), citationNew: mean(n.map(\.citationAccuracy)),
                           conflictsOld: o.filter { $0.conflictCaught == true }.count, conflictsNew: n.filter { $0.conflictCaught == true }.count, conflictsPlanted: o.filter { $0.conflictCaught != nil }.count,
                           unsupportedOld: o.reduce(0) { $0 + $1.unsupportedClaims }, unsupportedNew: n.reduce(0) { $0 + $1.unsupportedClaims },
                           hallucinationsOld: o.filter(\.hallucinated).count, hallucinationsNew: n.filter(\.hallucinated).count,
                           secondsOld: mean(o.map(\.seconds)), secondsNew: mean(n.map(\.seconds)),
                           compositeOld: mean(o.map(\.composite)), compositeNew: mean(n.map(\.composite)))
        }
        public func json() -> Data {
            let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .iso8601
            e.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")     // an uncited answer has no citation accuracy
            return (try? e.encode(self)) ?? Data()
        }

        static func pct(_ v: Double) -> String { v.isNaN ? "–" : "\(Int((v * 100).rounded())) %" }
        static func sec(_ v: Double) -> String { v.isNaN ? "–" : String(format: "%.0f s", v) }

        /// The scored report, both sides named.
        public func markdown() -> String {
            let s = summary
            var md = "# Research bench · \(notebookTitle) · \(date.formatted(date: .abbreviated, time: .shortened))\n\n"
            md += s.passes ? "**Passes**: the deep pipeline wins or ties every question, catches every planted disagreement and never answers outside the notebook.\n\n"
                           : "**Below the bar**: \(s.losses) loss\(s.losses == 1 ? "" : "es"), \(s.conflictsNew) of \(s.conflictsPlanted) planted disagreements caught, \(s.hallucinationsNew) hallucination\(s.hallucinationsNew == 1 ? "" : "s").\n\n"
            md += "| | Plain answer | Deep answer |\n|---|---|---|\n"
            md += "| Composite | \(Self.pct(s.compositeOld)) | \(Self.pct(s.compositeNew)) |\n"
            md += "| Fact coverage | \(Self.pct(s.coverageOld)) | \(Self.pct(s.coverageNew)) |\n"
            md += "| Citation accuracy | \(Self.pct(s.citationOld)) | \(Self.pct(s.citationNew)) |\n"
            md += "| Planted disagreements caught | \(s.conflictsOld) of \(s.conflictsPlanted) | \(s.conflictsNew) of \(s.conflictsPlanted) |\n"
            md += "| Unsupported claims | \(s.unsupportedOld) | \(s.unsupportedNew) |\n"
            md += "| Answered outside the notebook | \(s.hallucinationsOld) | \(s.hallucinationsNew) |\n"
            md += "| Time per question | \(Self.sec(s.secondsOld)) | \(Self.sec(s.secondsNew)) |\n"
            md += "| Wins / ties / losses (deep vs plain) | | \(s.wins) / \(s.ties) / \(s.losses) |\n\n"
            for (i, p) in pairs.enumerated() {
                md += "## \(i + 1). \(p.question.question)\n\n"
                if let why = p.problem { md += "_\(why)_\n\n" }
                md += "Verdict: **\(p.verdict == "new" ? "deep" : (p.verdict == "old" ? "plain" : "tie"))** · " + Self.line(p.old.score, label: "plain") + " · " + Self.line(p.new.score, label: "deep") + "\n\n"
                md += "### Plain answer\n\n\(p.old.answer)\n\nSources: \(p.old.sources.joined(separator: ", "))\n\n### Deep answer\n\n\(p.new.answer)\n\nSources: \(p.new.sources.joined(separator: ", "))\n\n"
            }
            return md
        }
        static func line(_ s: Score, label: String) -> String {
            var parts = ["\(label) \(pct(s.composite))"]
            if s.factsExpected > 0 { parts.append("facts \(s.factsFound)/\(s.factsExpected)") }
            if !s.citationAccuracy.isNaN { parts.append("citations \(pct(s.citationAccuracy))") } else { parts.append("no citations") }
            if let c = s.conflictCaught { parts.append(c ? "disagreement caught" : "disagreement missed") }
            if s.unsupportedClaims > 0 { parts.append("\(s.unsupportedClaims) unsupported") }
            if s.hallucinated { parts.append("ANSWERED OUTSIDE THE NOTEBOOK") }
            if s.refusedCorrectly == true { parts.append("refused correctly") }
            parts.append(sec(s.seconds))
            return parts.joined(separator: ", ")
        }

        /// The blind sheet: per question, answers A and B in an order fixed by a hash of the question, no scores, no
        /// names; and the key that says which was which.
        public func blind() -> (sheet: String, key: String) {
            var sheet = "# Research bench · blind pairs · \(notebookTitle)\n\nFor each question, read A and B and note which answers it better (A, B or tie). The key is in the file beside this one; look only after.\n\n"
            var key = "# Key\n\n"
            for (i, p) in pairs.enumerated() {
                let newFirst = p.question.question.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % 2 == 0
                let a = newFirst ? p.new.answer : p.old.answer, b = newFirst ? p.old.answer : p.new.answer
                sheet += "## \(i + 1). \(p.question.question)\n\n### A\n\n\(a)\n\n### B\n\n\(b)\n\n---\n\n"
                key += "\(i + 1). A = \(newFirst ? "deep" : "plain"), B = \(newFirst ? "plain" : "deep")\n"
            }
            return (sheet, key)
        }
    }
}
