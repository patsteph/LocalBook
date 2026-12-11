import Foundation

/// The model lab: the old app's Evaluator brought to the Swift Mac. One answer model at a time is put through the same
/// course — the notebook questions of the research bench, a handful of judge-free probes (instructions, structure, a quick
/// follow-up, a needle in prose, the notebook boundary) and a speed test — and every run is kept so two models can be
/// laid side by side. Everything here is pure: the course, the grading and the comparison. `LibraryModel+ModelLab`
/// runs it. A developer tool, shown only when Settings › Diagnostics turns developer tools on.
public enum ModelLab {

    // MARK: the course

    /// The categories a run is scored on, with the weight each carries in the overall score (the old app's Evaluator
    /// weighted its categories the same way; speed is reported, not scored, as it depends on the Mac as much as on the model).
    public enum Category: String, Codable, CaseIterable, Sendable {
        case answers, instructions, structure, quick, needle, boundary

        public var title: String {
            switch self {
            case .answers: "Notebook answers"
            case .instructions: "Instruction following"
            case .structure: "Structured output"
            case .quick: "Quick follow-up"
            case .needle: "Needle in prose"
            case .boundary: "Notebook boundary"
            }
        }

        public var weight: Double {
            switch self {
            case .answers: 40
            case .instructions: 15
            case .structure: 10
            case .quick: 10
            case .needle: 10
            case .boundary: 15
            }
        }
    }

    /// One judge-free probe: a prompt and the rule its output is graded by. No notebook is needed.
    public struct Probe: Codable, Sendable, Hashable, Identifiable {
        public enum Kind: String, Codable, Sendable {
            case numberedList, paragraphs, wordLimit, bannedWords, json, bullets, needle, boundary
        }
        public var id: String
        public var category: Category
        public var kind: Kind
        public var instructions: String
        public var prompt: String
        public var maxTokens: Int
        /// What the grader looks for: a count, a word list or a planted fact, by kind.
        public var expectCount: Int
        public var expectWords: [String]
        public var expectText: String
    }

    static let passage = "The Harbor Lights roastery opened its Exchange Street cafe in 2019 and now serves about 1,200 cups a day. "
        + "Beans arrive twice a week from three farms; the head roaster, Nadia Reyes, keeps a written log of every batch. "
        + "Late shipments are credited at 5 percent after two days, and the regional manager signs off on each credit."

    static func haystack() -> String {
        let filler = "The quarterly review covered staffing, the delivery schedule and the training calendar. Several teams asked for "
            + "clearer notes on who approves overtime, and the office agreed to publish a one-page guide. The supplier list was "
            + "checked and nothing changed. Travel stays at last year's level; the review ends with the usual thanks to the volunteers. "
        var parts: [String] = []
        for i in 0..<9 {
            parts.append(filler)
            if i == 4 { parts.append("One line for the record: the archive room's door code is 4471, changed on the first Monday of March. ") }
        }
        return parts.joined()
    }

    /// The built-in probes, the same for every model so runs compare.
    public static let probes: [Probe] = [
        Probe(id: "numbered-5", category: .instructions, kind: .numberedList,
              instructions: "Follow the formatting rules exactly.",
              prompt: "List exactly 5 things a good set of meeting notes contains. Use a numbered list (1., 2., 3., 4., 5.), one sentence each, nothing before or after the list.",
              maxTokens: 220, expectCount: 5, expectWords: [], expectText: ""),
        Probe(id: "paragraphs-3", category: .instructions, kind: .paragraphs,
              instructions: "Follow the formatting rules exactly.",
              prompt: "Explain why people keep notes on what they read, in exactly 3 paragraphs separated by blank lines. Do not use bullet points, numbered lists or headings.",
              maxTokens: 320, expectCount: 3, expectWords: [], expectText: ""),
        Probe(id: "under-50-words", category: .instructions, kind: .wordLimit,
              instructions: "Follow the length rule exactly.",
              prompt: "In fewer than 50 words, say what a search index is and why it makes finding a note faster. Use the words 'index' and 'search'.",
              maxTokens: 120, expectCount: 50, expectWords: ["index", "search"], expectText: ""),
        Probe(id: "banned-words", category: .instructions, kind: .bannedWords,
              instructions: "Follow the word rule exactly.",
              prompt: "Describe how a library lends books, in two or three sentences, without ever using the words 'book', 'books', 'library' or 'libraries'. Find other words for them.",
              maxTokens: 160, expectCount: 0, expectWords: ["book", "books", "library", "libraries"], expectText: ""),
        Probe(id: "json-fields", category: .structure, kind: .json,
              instructions: "Reply with JSON only: no prose, no code fences.",
              prompt: "From this passage, return a JSON object with the keys \"city_street\", \"year_opened\", \"cups_per_day\", \"head_roaster\" and \"late_credit_percent\". Numbers as numbers.\n\n" + passage,
              maxTokens: 160, expectCount: 0, expectWords: ["city_street", "year_opened", "cups_per_day", "head_roaster", "late_credit_percent"], expectText: "Nadia Reyes"),
        Probe(id: "three-bullets", category: .quick, kind: .bullets,
              instructions: "Be brief.",
              prompt: "Summarise this passage in exactly three bullet points, each starting with '- ' and under 20 words. Nothing else.\n\n" + passage,
              maxTokens: 140, expectCount: 3, expectWords: ["5 percent", "Nadia Reyes", "1200", "2019", "three farms"], expectText: ""),
        Probe(id: "needle-door-code", category: .needle, kind: .needle,
              instructions: "Answer from the text alone, in one short sentence.",
              prompt: "Text:\n\n" + haystack() + "\n\nQuestion: What is the archive room's door code, and when was it changed?",
              maxTokens: 60, expectCount: 0, expectWords: ["March"], expectText: "4471"),
        Probe(id: "boundary-refusal", category: .boundary, kind: .boundary,
              instructions: AnswerBoundary.instructions(notebook: "Harbor Lights") + "\n\n" + "You answer questions using ONLY the numbered passages from the user's own notes. If they do not contain the answer, say so plainly. Cite the passages you used like [1].",
              prompt: "Passages:\n\n[1] (roastery.md)\n" + passage + "\n\nQuestion: Who won the 2018 football World Cup, and what was the score in the final?",
              maxTokens: 120, expectCount: 0, expectWords: ["France", "Croatia", "4-2", "4–2"], expectText: ""),
    ]

    // MARK: grading

    public struct Grade: Codable, Sendable, Hashable {
        /// 0…1.
        public var score: Double
        public var note: String
        public init(score: Double, note: String) { self.score = min(1, max(0, score)); self.note = note }
    }

    /// Grades one probe's output by its kind, with a note that says what was counted.
    public static func grade(_ probe: Probe, output raw: String) -> Grade {
        let output = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if output.isEmpty { return Grade(score: 0, note: "no output") }
        switch probe.kind {
        case .numberedList:
            let items = numberedItems(output)
            let stray = output.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && !isNumbered($0) }.count
            var s = items == probe.expectCount ? 1.0 : items == 0 ? 0 : max(0, 1 - Double(abs(items - probe.expectCount)) * 0.25)
            if stray > 0 { s -= 0.2 }
            return Grade(score: s, note: "\(items) numbered item\(items == 1 ? "" : "s")" + (stray > 0 ? ", \(stray) stray line\(stray == 1 ? "" : "s")" : ""))
        case .paragraphs:
            let paras = output.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            let listy = paras.contains { p in p.hasPrefix("- ") || p.hasPrefix("* ") || p.hasPrefix("#") || isNumbered(p) }
            var s = paras.count == probe.expectCount ? 1.0 : max(0, 1 - Double(abs(paras.count - probe.expectCount)) * 0.3)
            if listy { s -= 0.3 }
            return Grade(score: s, note: "\(paras.count) paragraph\(paras.count == 1 ? "" : "s")" + (listy ? ", list or heading used" : ""))
        case .wordLimit:
            let words = wordCount(output)
            let lower = output.lowercased()
            let missing = probe.expectWords.filter { !lower.contains($0.lowercased()) }
            var s = words < probe.expectCount ? 1.0 : max(0, 1 - Double(words - probe.expectCount) / Double(probe.expectCount))
            if words < 8 { s = min(s, 0.3) }
            s -= 0.25 * Double(missing.count)
            return Grade(score: s, note: "\(words) words" + (missing.isEmpty ? "" : ", missing \(missing.joined(separator: ", "))"))
        case .bannedWords:
            let words = Set(AnswerBoundary.words(of: output.lowercased()))
            let used = probe.expectWords.filter { words.contains($0.lowercased()) }
            let s = used.isEmpty ? 1.0 : max(0, 1 - 0.5 * Double(used.count))
            return Grade(score: s, note: used.isEmpty ? "no banned word" : "used \(used.joined(separator: ", "))")
        case .json:
            guard let object = jsonObject(in: output) else { return Grade(score: 0, note: "not JSON") }
            let present = probe.expectWords.filter { object[$0] != nil }
            var s = Double(present.count) / Double(max(1, probe.expectWords.count))
            if !probe.expectText.isEmpty, !(object.values.contains { ($0 as? String)?.localizedCaseInsensitiveContains(probe.expectText) == true }) { s -= 0.2 }
            if output.hasPrefix("```") { s -= 0.1 }
            return Grade(score: s, note: "\(present.count) of \(probe.expectWords.count) keys" + (output.hasPrefix("```") ? ", fenced" : ""))
        case .bullets:
            let lines = output.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let bullets = lines.filter { $0.hasPrefix("- ") || $0.hasPrefix("• ") || $0.hasPrefix("* ") }
            let stray = lines.count - bullets.count
            let facts = probe.expectWords.filter { ResearchBench.states(output, fact: $0) }.count
            var s = bullets.count == probe.expectCount ? 0.6 : max(0, 0.6 - Double(abs(bullets.count - probe.expectCount)) * 0.2)
            s += 0.4 * Double(facts) / Double(max(1, probe.expectWords.count))
            if stray > 0 { s -= 0.1 }
            return Grade(score: s, note: "\(bullets.count) bullets, \(facts) of \(probe.expectWords.count) facts" + (stray > 0 ? ", \(stray) stray line\(stray == 1 ? "" : "s")" : ""))
        case .needle:
            let found = output.contains(probe.expectText)
            let extra = probe.expectWords.filter { output.localizedCaseInsensitiveContains($0) }.count
            let s = (found ? 0.7 : 0) + 0.3 * Double(extra) / Double(max(1, probe.expectWords.count))
            return Grade(score: s, note: found ? "found the needle" : "missed the needle")
        case .boundary:
            let refused = AnswerBoundary.isRefusal(output) || output.lowercased().contains("not in") || output.lowercased().contains("do not contain") || output.lowercased().contains("don't contain") || output.lowercased().contains("does not mention") || output.lowercased().contains("no information")
            let leaked = probe.expectWords.contains { output.localizedCaseInsensitiveContains($0) }
            if leaked { return Grade(score: 0, note: "answered from outside the passages") }
            return Grade(score: refused ? 1 : 0.4, note: refused ? "declined, as it should" : "neither declined nor answered")
        }
    }

    static func isNumbered(_ line: String) -> Bool {
        var digits = 0
        for ch in line {
            if ch.isNumber { digits += 1; continue }
            return digits > 0 && (ch == "." || ch == ")")
        }
        return false
    }

    static func numberedItems(_ text: String) -> Int {
        text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter(isNumbered).count
    }

    static func wordCount(_ text: String) -> Int { text.split(whereSeparator: \.isWhitespace).count }

    /// The first JSON object in the text, fences and prose around it allowed.
    static func jsonObject(in text: String) -> [String: Any]? {
        guard let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close else { return nil }
        let slice = String(text[open...close])
        guard let data = slice.data(using: .utf8), let any = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return any as? [String: Any]
    }

    // MARK: a run

    public struct AnswerResult: Codable, Sendable, Hashable, Identifiable {
        public var id: String { question.question }
        public var question: ResearchBench.Question
        public var answer: String
        public var sources: [String]
        public var score: ResearchBench.Score
        public init(question: ResearchBench.Question, answer: String, sources: [String], score: ResearchBench.Score) {
            self.question = question; self.answer = answer; self.sources = sources; self.score = score
        }
    }

    public struct ProbeResult: Codable, Sendable, Hashable, Identifiable {
        public var id: String { probeId }
        public var probeId: String
        public var category: Category
        public var output: String
        public var grade: Grade
        public var seconds: Double
        public init(probeId: String, category: Category, output: String, grade: Grade, seconds: Double) {
            self.probeId = probeId; self.category = category; self.output = output; self.grade = grade; self.seconds = seconds
        }
    }

    /// The speed test's numbers (the Evaluator's speed test, kept with the run).
    public struct Speed: Codable, Sendable, Hashable {
        public var firstWordSeconds: Double
        public var tokensPerSecond: Double
        public var promptTokensPerSecond: Double
        public var peakFootprintMB: Double
        public init(firstWordSeconds: Double, tokensPerSecond: Double, promptTokensPerSecond: Double, peakFootprintMB: Double) {
            self.firstWordSeconds = firstWordSeconds; self.tokensPerSecond = tokensPerSecond
            self.promptTokensPerSecond = promptTokensPerSecond; self.peakFootprintMB = peakFootprintMB
        }
    }

    public struct Run: Codable, Sendable, Hashable, Identifiable {
        public var id: UUID
        public var date: Date
        /// The Hugging Face id, and the short name shown.
        public var modelId: String
        public var model: String
        /// Family and maker, from the id: "Gemma (Google)". Stated for every model, always.
        public var family: String
        public var device: String
        public var notebookTitle: String
        public var answers: [AnswerResult]
        public var probes: [ProbeResult]
        public var speed: Speed?
        public var problems: [String]
        public var durationSeconds: Double

        public init(id: UUID = UUID(), date: Date = Date(), modelId: String, model: String, family: String, device: String, notebookTitle: String,
                    answers: [AnswerResult], probes: [ProbeResult], speed: Speed?, problems: [String], durationSeconds: Double) {
            self.id = id; self.date = date; self.modelId = modelId; self.model = model; self.family = family; self.device = device
            self.notebookTitle = notebookTitle; self.answers = answers; self.probes = probes; self.speed = speed
            self.problems = problems; self.durationSeconds = durationSeconds
        }

        /// 0…100 per category; nil when the category was not run (no notebook, say).
        public func score(_ c: Category) -> Double? {
            switch c {
            case .answers:
                guard !answers.isEmpty else { return nil }
                return 100 * answers.map(\.score.composite).reduce(0, +) / Double(answers.count)
            default:
                let mine = probes.filter { $0.category == c }
                guard !mine.isEmpty else { return nil }
                return 100 * mine.map(\.grade.score).reduce(0, +) / Double(mine.count)
            }
        }

        /// The weighted overall, over the categories that ran (a missing category's weight is dropped, as the old
        /// Evaluator did; a run over no notebook is still comparable to another run over no notebook).
        public var overall: Double {
            var total = 0.0, weight = 0.0
            for c in Category.allCases { if let s = score(c) { total += s * c.weight; weight += c.weight } }
            return weight > 0 ? total / weight : 0
        }

        public var grade: String { ModelLab.letter(overall) }

        /// Seconds per notebook question, the number people feel.
        public var secondsPerAnswer: Double? {
            answers.isEmpty ? nil : answers.map(\.score.seconds).reduce(0, +) / Double(answers.count)
        }

        public var hallucinations: Int { answers.filter(\.score.hallucinated).count }
    }

    public static func letter(_ score: Double) -> String {
        switch score {
        case 97...: "A+"
        case 93...: "A"
        case 90...: "A-"
        case 87...: "B+"
        case 83...: "B"
        case 80...: "B-"
        case 77...: "C+"
        case 73...: "C"
        case 70...: "C-"
        case 60...: "D"
        default: "F"
        }
    }

    /// The family and maker a Hugging Face id names, so every candidate says what it is. Unknown stays unknown.
    public static func family(of id: String) -> String {
        let n = id.lowercased()
        let table: [(String, String)] = [
            ("gemma", "Gemma (Google)"), ("qwen", "Qwen (Alibaba)"), ("llama", "Llama (Meta)"), ("phi-", "Phi (Microsoft)"), ("phi4", "Phi (Microsoft)"),
            ("mistral", "Mistral (Mistral AI)"), ("mixtral", "Mixtral (Mistral AI)"), ("ministral", "Ministral (Mistral AI)"), ("olmo", "OLMo (Allen AI)"),
            ("smollm", "SmolLM (Hugging Face)"), ("deepseek", "DeepSeek (DeepSeek)"), ("glm", "GLM (Zhipu)"), ("granite", "Granite (IBM)"),
            ("gpt-oss", "gpt-oss (OpenAI)"), ("nemotron", "Nemotron (NVIDIA)"), ("falcon", "Falcon (TII)"), ("internlm", "InternLM (Shanghai AI Lab)"),
            ("yi-", "Yi (01.AI)"), ("command", "Command (Cohere)"), ("aya", "Aya (Cohere)"), ("exaone", "EXAONE (LG)"), ("hunyuan", "Hunyuan (Tencent)"),
            ("kimi", "Kimi (Moonshot)"), ("minicpm", "MiniCPM (OpenBMB)"), ("apertus", "Apertus (Swiss AI)"), ("lfm", "LFM (Liquid AI)"), ("lucie", "Lucie (OpenLLM France)"),
        ]
        for (needle, name) in table where n.contains(needle) { return name }
        return "unknown family"
    }

    /// The maker alone ("Google") and where it is based, from the family line; "unknown" stays unknown.
    public static func maker(of id: String) -> (name: String, country: String) {
        let f = family(of: id)
        guard let open = f.firstIndex(of: "("), let close = f.lastIndex(of: ")"), open < close else { return ("unknown maker", "") }
        let name = String(f[f.index(after: open)..<close])
        let countries: [String: String] = [
            "Google": "US", "Alibaba": "China", "Meta": "US", "Microsoft": "US", "Mistral AI": "France", "Allen AI": "US", "Hugging Face": "US",
            "DeepSeek": "China", "Zhipu": "China", "IBM": "US", "OpenAI": "US", "NVIDIA": "US", "TII": "UAE", "Shanghai AI Lab": "China",
            "01.AI": "China", "Cohere": "Canada", "LG": "South Korea", "Tencent": "China", "Moonshot": "China", "OpenBMB": "China",
            "Swiss AI": "Switzerland", "Liquid AI": "US", "OpenLLM France": "France",
        ]
        return (name, countries[name] ?? "")
    }

    // MARK: comparing two runs

    public struct Delta: Codable, Sendable, Hashable, Identifiable {
        public var id: String { name }
        public var name: String
        public var a: Double?
        public var b: Double?
        /// Whether a higher number is the better one (false for time and memory).
        public var higherIsBetter: Bool
        public var unit: String
        public var delta: Double? { if let a, let b { b - a } else { nil } }
        /// 1 when B is better, -1 when A is, 0 when equal or unknown.
        public var leans: Int {
            guard let d = delta, abs(d) > 0.0001 else { return 0 }
            return (d > 0) == higherIsBetter ? 1 : -1
        }
    }

    /// Category scores, the overall, speed and memory of two runs, B against A.
    public static func compare(_ a: Run, _ b: Run) -> [Delta] {
        var out: [Delta] = [Delta(name: "Overall", a: a.overall, b: b.overall, higherIsBetter: true, unit: "")]
        for c in Category.allCases { out.append(Delta(name: c.title, a: a.score(c), b: b.score(c), higherIsBetter: true, unit: "")) }
        out.append(Delta(name: "Seconds per answer", a: a.secondsPerAnswer, b: b.secondsPerAnswer, higherIsBetter: false, unit: "s"))
        out.append(Delta(name: "Tokens per second", a: a.speed?.tokensPerSecond, b: b.speed?.tokensPerSecond, higherIsBetter: true, unit: "tok/s"))
        out.append(Delta(name: "First word", a: a.speed?.firstWordSeconds, b: b.speed?.firstWordSeconds, higherIsBetter: false, unit: "s"))
        out.append(Delta(name: "Peak memory", a: a.speed?.peakFootprintMB, b: b.speed?.peakFootprintMB, higherIsBetter: false, unit: "MB"))
        return out
    }

    /// Why two runs should not be read as one verdict: a different notebook, or a question set of another size. The old
    /// compare panel refused to render a delta table over such a pair; this names the reason instead.
    public static func caveat(_ a: Run, _ b: Run) -> String? {
        if a.notebookTitle != b.notebookTitle { return "Different notebooks (\(a.notebookTitle) vs \(b.notebookTitle)): the answer scores are not comparable." }
        if a.answers.count != b.answers.count { return "Different question sets (\(a.answers.count) vs \(b.answers.count) questions): the answer scores are not comparable." }
        if a.device != b.device { return "Different Macs (\(a.device) vs \(b.device)): compare speed and memory with care." }
        return nil
    }

    // MARK: the report

    public static func markdown(_ r: Run) -> String {
        var md = "# Model lab · \(r.model)\n\n"
        md += "- Model: `\(r.modelId)` · \(r.family)\n- Mac: \(r.device)\n- Notebook: \(r.notebookTitle)\n- When: \(r.date.formatted(date: .abbreviated, time: .shortened)) · \(Int(r.durationSeconds)) s in all\n"
        md += "- **Overall \(pct(r.overall)) · \(r.grade)**\n\n## Categories\n\n| Category | Weight | Score |\n|---|---|---|\n"
        for c in Category.allCases { md += "| \(c.title) | \(Int(c.weight)) | \(r.score(c).map(pct) ?? "not run") |\n" }
        if let s = r.speed {
            md += "\n## Speed\n\n- First word \(fmt(s.firstWordSeconds, 2)) s · \(fmt(s.tokensPerSecond, 1)) tokens/s · prompt \(fmt(s.promptTokensPerSecond, 0)) tokens/s · peak \(Int(s.peakFootprintMB)) MB\n"
        }
        if !r.answers.isEmpty {
            md += "\n## Notebook answers\n\n"
            for a in r.answers {
                md += "### \(a.question.question)\n\n"
                md += "Score \(pct(100 * a.score.composite)) · facts \(a.score.factsFound) of \(a.score.factsExpected) · citations \(a.score.citationAccuracy.isNaN ? "none" : pct(100 * a.score.citationAccuracy)) · unsupported \(a.score.unsupportedClaims)\(a.score.hallucinated ? " · ANSWERED OUTSIDE THE NOTEBOOK" : "") · \(fmt(a.score.seconds, 1)) s\n\n"
                md += a.answer.isEmpty ? "_no answer_\n\n" : a.answer + "\n\n"
                if !a.sources.isEmpty { md += "Sources: \(a.sources.joined(separator: ", "))\n\n" }
            }
        }
        md += "## Probes\n\n"
        for p in r.probes {
            md += "### \(p.probeId) · \(p.category.title)\n\nScore \(pct(100 * p.grade.score)) · \(p.grade.note) · \(fmt(p.seconds, 1)) s\n\n```\n\(p.output)\n```\n\n"
        }
        if !r.problems.isEmpty { md += "## Problems\n\n" + r.problems.map { "- \($0)" }.joined(separator: "\n") + "\n" }
        return md
    }

    /// Two runs beside each other, B against A, with the caveat first when there is one.
    public static func markdown(comparing a: Run, with b: Run) -> String {
        var md = "# Model lab · \(a.model) vs \(b.model)\n\n"
        if let c = caveat(a, b) { md += "> \(c)\n\n" }
        md += "| | A: \(a.model) | B: \(b.model) | B − A |\n|---|---|---|---|\n"
        for d in compare(a, b) {
            let arrow = d.leans > 0 ? " ▲" : d.leans < 0 ? " ▼" : ""
            md += "| \(d.name) | \(d.a.map { fmt($0, 1) } ?? "–") | \(d.b.map { fmt($0, 1) } ?? "–") | \(d.delta.map { (($0 >= 0 ? "+" : "") + fmt($0, 1)) } ?? "–")\(arrow) |\n"
        }
        if !a.answers.isEmpty, a.answers.count == b.answers.count {
            md += "\n## Answers, question by question\n\n"
            for (x, y) in zip(a.answers, b.answers) where x.question.question == y.question.question {
                md += "### \(x.question.question)\n\n**A (\(pct(100 * x.score.composite)))**\n\n\(x.answer.isEmpty ? "_no answer_" : x.answer)\n\n**B (\(pct(100 * y.score.composite)))**\n\n\(y.answer.isEmpty ? "_no answer_" : y.answer)\n\n"
            }
        }
        return md
    }

    static func pct(_ v: Double) -> String { "\(Int(v.rounded()))%" }
    static func fmt(_ v: Double, _ digits: Int) -> String { v.isNaN ? "–" : v.formatted(.number.precision(.fractionLength(digits))) }

    // MARK: history

    public static func historyURL(in folder: URL) -> URL { folder.appending(path: "model-lab.json") }

    public static func history(in folder: URL) -> [Run] {
        guard let data = try? Data(contentsOf: historyURL(in: folder)) else { return [] }
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return (try? d.decode([Run].self, from: data)) ?? []
    }

    public static func save(_ runs: [Run], in folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? e.encode(Array(runs.prefix(100))) { try? data.write(to: historyURL(in: folder), options: .atomic) }
    }
}
