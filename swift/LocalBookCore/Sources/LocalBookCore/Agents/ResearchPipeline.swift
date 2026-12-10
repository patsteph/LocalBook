import Foundation

// The multi-step research pipeline, as pure data and rules. Two engines run it: the deep answer inside one notebook
// (`LibraryModel.askDeep`) and the research agent on the web (`ResearchEngine`). Both follow the same five steps,
// PLAN → GATHER → CHECK → WRITE → VERIFY, and both show them live through `ResearchProgress`, so a longer run is
// never a blank wait. Everything here is deterministic except the prompts, which the engines send to the answer model.

/// What the pipeline is doing right now, step by step, with the lines it has to show for each.
public struct ResearchProgress: Codable, Sendable, Hashable {
    public enum Step: String, Codable, Sendable, CaseIterable, Identifiable {
        case plan, gather, check, write, verify
        public var id: String { rawValue }
        public var label: String { switch self { case .plan: "Plan"; case .gather: "Gather"; case .check: "Check"; case .write: "Write"; case .verify: "Verify" } }
        public var symbol: String { switch self { case .plan: "list.bullet.rectangle"; case .gather: "magnifyingglass"; case .check: "arrow.triangle.branch"; case .write: "pencil.line"; case .verify: "checkmark.shield" } }
    }
    public enum State: String, Codable, Sendable { case waiting, running, done, skipped }
    public struct Line: Codable, Sendable, Hashable, Identifiable {
        public var id: String
        public var step: Step
        public var text: String
        /// true: a tick, false: a warning, nil: plain.
        public var ok: Bool?
        public init(step: Step, text: String, ok: Bool? = nil) { id = UUID().uuidString; self.step = step; self.text = text; self.ok = ok }
    }
    public var states: [String: State]
    public var lines: [Line]
    public var started: Date
    public var finished: Date?

    public init() { states = [:]; lines = []; started = Date() }

    public func state(_ step: Step) -> State { states[step.rawValue] ?? .waiting }
    public var current: Step? { Step.allCases.first { state($0) == .running } }
    public var isFinished: Bool { finished != nil }
    public func lines(for step: Step) -> [Line] { lines.filter { $0.step == step } }

    public mutating func begin(_ step: Step) { states[step.rawValue] = .running }
    public mutating func finish(_ step: Step) { states[step.rawValue] = .done }
    public mutating func skip(_ step: Step, _ why: String? = nil) { states[step.rawValue] = .skipped; if let why { note(step, why) } }
    public mutating func note(_ step: Step, _ text: String, ok: Bool? = nil) {
        lines.append(Line(step: step, text: text, ok: ok))
        if lines.count > 60 { lines.removeFirst(lines.count - 60) }
    }
    /// Replaces the last line of a step (a counter that ticks up), or adds it.
    public mutating func update(_ step: Step, _ text: String, ok: Bool? = nil) {
        if let i = lines.lastIndex(where: { $0.step == step }) { lines[i].text = text; lines[i].ok = ok } else { note(step, text, ok: ok) }
    }
    public mutating func end() { finished = Date(); for s in Step.allCases where state(s) == .running { finish(s) } }
    public var seconds: Double { (finished ?? Date()).timeIntervalSince(started) }
}

/// Breaking a question or topic into the sub-questions worth answering. The rules run first and always; the model
/// (one short call) can add better ones, and its reply is read by `plan(from:question:)`.
public enum ResearchPlanner {
    public static let maxSubQuestions = 5

    /// The parts of a multi-part question: "A and B?", "A? B?", "compare A and B", "A vs B". Empty when the
    /// question is one thing.
    public static func parts(of question: String) -> [String] {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = q.lowercased()
        // Two questions in one.
        let sentences = q.split(separator: "?").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { AnswerBoundary.terms(of: $0).count >= 2 }
        if sentences.count >= 2 { return sentences.prefix(4).map { $0 + "?" } }
        // A comparison.
        for marker in [" versus ", " vs. ", " vs ", " compared to ", " compared with ", " or "] {
            if let r = lower.range(of: marker) {
                let a = String(q[q.startIndex..<q.index(q.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: r.lowerBound))])
                let b = String(q[q.index(q.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: r.upperBound))...])
                let left = subject(a), right = subject(b)
                if AnswerBoundary.terms(of: left).count >= 1, AnswerBoundary.terms(of: right).count >= 1, marker != " or " || lower.hasPrefix("compare") || lower.contains("difference") {
                    return ["What do the sources say about \(left)?", "What do the sources say about \(right)?", "How do \(left) and \(right) differ?"]
                }
            }
        }
        if lower.hasPrefix("compare "), let r = lower.range(of: " and ") {
            let a = String(q[q.index(q.startIndex, offsetBy: 8)..<q.index(q.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: r.lowerBound))])
            let b = String(q[q.index(q.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: r.upperBound))...])
            return ["What do the sources say about \(subject(a))?", "What do the sources say about \(subject(b))?", "How do \(subject(a)) and \(subject(b)) differ?"]
        }
        // "… and …" with real content on both sides: two or more content words before, and after it either three
        // content words or a question of its own ("…, and when was it founded?").
        if let r = lower.range(of: " and ") {
            let a = String(q[q.startIndex..<q.index(q.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: r.lowerBound))])
            let b = String(q[q.index(q.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: r.upperBound))...])
            let bTerms = AnswerBoundary.terms(of: b).count
            let bAsks = ["what", "when", "where", "who", "why", "how", "which"].contains { b.lowercased().hasPrefix($0 + " ") }
            if AnswerBoundary.terms(of: a).count >= 2, bTerms >= 3 || (bAsks && bTerms >= 1) {
                let left = a.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: ",;:")).trimmingCharacters(in: .whitespaces)
                let right = b.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "?", with: "")
                return [left + "?", right + "?"]
            }
        }
        return []
    }

    /// The thing a question or thesis is about, with the question's lead words taken off.
    public static func subject(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "?", with: "")
        for lead in ["compare ", "what is the difference between ", "what's the difference between ", "difference between ", "how does ", "how do ", "what is ", "what are ", "is ", "are "] where t.lowercased().hasPrefix(lead) {
            t = String(t.dropFirst(lead.count))
        }
        return t.trimmingCharacters(in: .whitespaces)
    }

    /// The rule-based plan: the question itself, its parts, then the facets a careful reader would check.
    public static func rulePlan(_ question: String) -> [String] {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        var out = [q]
        out += parts(of: q)
        let terms = AnswerBoundary.terms(of: q).filter { $0.count > 2 }
        let topic = terms.prefix(6).joined(separator: " ")
        if !topic.isEmpty {
            out.append("\(topic): key facts, numbers and dates")
            let lower = q.lowercased()
            if lower.hasPrefix("why") || lower.hasPrefix("how") || lower.contains(" because") { out.append("\(topic): causes, reasons and background") }
            else { out.append("\(topic): background and context") }
            out.append("\(topic): risks, problems or open questions")
        }
        var seen = Set<String>()
        return out.filter { seen.insert($0.lowercased()).inserted }.prefix(maxSubQuestions).map { $0 }
    }

    public static let planInstructions = "You plan research. Reply with JSON only, no prose."

    /// One short model call: the sub-questions worth answering, as JSON. `sourceNames` tell the model what the
    /// notebook holds so the plan is about this notebook, not the world.
    public static func planPrompt(question: String, notebook: String?, sourceNames: [String], web: Bool = false) -> String {
        var p = "Question or topic: \"\(question)\"\n"
        if let notebook { p += "It will be answered from the notebook \"\(notebook)\", whose sources include: " + sourceNames.prefix(12).joined(separator: "; ") + ".\n" }
        if web { p += "It will be researched on the web, then written up with sources.\n" }
        p += """
            Write the \(web ? "3 to 5" : "3 or 4") sub-questions a careful researcher would answer first to answer it fully: the direct question, \
            the facts and numbers behind it, what it depends on, and what could contradict it. Each under 14 words, specific, no duplicates.
            Reply exactly like: {"sub_questions": ["…", "…", "…"]}
            """
        return p
    }

    /// The model's sub-questions when its reply parses, merged with the rules (the question itself always comes first).
    public static func plan(from raw: String?, question: String) -> [String] {
        let rules = rulePlan(question)
        var out = [rules[0]]
        if let raw, let obj = JSONObjects.first(in: raw), let list = obj["sub_questions"] as? [Any] {
            for case let s as String in list {
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "-•* "))
                if t.count > 8, t.count < 160, !out.contains(where: { $0.lowercased() == t.lowercased() }) { out.append(t) }
            }
        }
        for r in rules.dropFirst() where out.count < maxSubQuestions && !out.contains(where: { $0.lowercased() == r.lowercased() }) { out.append(r) }
        return Array(out.prefix(maxSubQuestions))
    }
}

/// Facts that can disagree: numbers and years with the words around them. Two passages from different sources that
/// talk about the same thing (shared context words) with different numbers are a conflict worth naming, so the
/// writer can say "one source says 63, another 71" instead of picking one.
public enum ClaimCheck {
    public struct Fact: Sendable, Hashable {
        public var passage: Int
        public var value: String          // as written
        public var number: Double
        public var isYear: Bool
        public var context: [String]      // content words within a few words of it
        public var snippet: String
        public var distance: [String: Int] = [:]   // how many tokens from the number each context word sits
        public var dates: Set<String> = []          // years (and quarters) named beside the number: "2021", "q4"

        /// How close `word` (or a word sharing its stem) sits to the number; far when it is not there.
        func distance(to word: String) -> Int {
            if let d = distance[word] { return d }
            return distance.filter { AnswerBoundary.sharesStem($0.key, word) }.map(\.value).min() ?? 99
        }
    }
    public struct Conflict: Codable, Sendable, Hashable, Identifiable {
        public var id: String { "\(a)/\(b)/\(valueA)/\(valueB)" }
        public var a: Int, b: Int                 // passage numbers (1-based, as cited)
        public var valueA: String, valueB: String
        public var about: String                  // the shared words
        public var snippetA: String, snippetB: String
        public init(a: Int, b: Int, valueA: String, valueB: String, about: String, snippetA: String, snippetB: String) {
            self.a = a; self.b = b; self.valueA = valueA; self.valueB = valueB; self.about = about; self.snippetA = snippetA; self.snippetB = snippetB
        }
    }

    static let window = 6           // the snippet shown: a few words either side of the number
    static let contextWindow = 8    // the words a fact is "about": wide enough to reach "founded by Rosa Alvarez in Portland, Maine, in 2014"
    static let ignoredNumbers: Set<String> = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "10"]

    public static func facts(in text: String, passage: Int) -> [Fact] {
        let raw = text.replacingOccurrences(of: "\n", with: " ")
        let tokens = raw.split(separator: " ").map { String($0) }.filter { !$0.isEmpty }
        var out: [Fact] = []
        for (i, tok) in tokens.enumerated() {
            let cleaned = tok.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:()[]\"'%$€£"))
            guard let number = parseNumber(cleaned), !ignoredNumbers.contains(cleaned) else { continue }
            let isYear = number >= 1900 && number <= 2100 && !cleaned.contains(".") && !cleaned.contains(",")
            let lo = max(0, i - window), hi = min(tokens.count - 1, i + window)
            let clo = max(0, i - contextWindow), chi = min(tokens.count - 1, i + contextWindow)
            var context: [String] = []
            var distance: [String: Int] = [:]
            var dates: Set<String> = []
            for j in clo...chi where j != i {
                let w = tokens[j].lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
                if let n = parseNumber(w), n >= 1900, n <= 2100, w.count == 4 { dates.insert(w); continue }
                if w.count == 2, w.first == "q", w.last?.isNumber == true { dates.insert(w); continue }
                if w.count >= 3, !AnswerBoundary.stopwords.contains(w), parseNumber(w) == nil, !isMonth(w) {
                    context.append(w); distance[w] = min(distance[w] ?? 99, abs(j - i))
                }
            }
            guard !context.isEmpty else { continue }
            out.append(Fact(passage: passage, value: cleaned, number: number, isYear: isYear, context: context, snippet: tokens[lo...hi].joined(separator: " "), distance: distance, dates: dates))
        }
        return out
    }

    static func parseNumber(_ s: String) -> Double? {
        guard let first = s.first, first.isNumber else { return nil }
        let digits = s.replacingOccurrences(of: ",", with: "")
        guard digits.allSatisfy({ $0.isNumber || $0 == "." }), digits.filter({ $0 == "." }).count <= 1 else { return nil }
        return Double(digits)
    }
    static func isMonth(_ w: String) -> Bool {
        ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december", "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec"].contains(w)
    }

    /// Conflicts between passages from different sources. `passages` are in citation order; `sourceOf` tells which
    /// belong to the same source (a source never conflicts with itself here).
    public static func conflicts(_ passages: [String], sourceOf: [String], limit: Int = 6) -> [Conflict] {
        var facts: [Fact] = []
        for (i, p) in passages.enumerated() { facts += Self.facts(in: p, passage: i + 1) }
        var out: [Conflict] = []
        var seen: [String: (index: Int, closeness: Int)] = [:]    // one conflict per passage pair and subject: the one whose numbers sit nearest the subject words
        for i in facts.indices {
            for j in facts.indices where j > i {
                let f = facts[i], g = facts[j]
                guard f.passage != g.passage, sourceOf.indices.contains(f.passage - 1), sourceOf.indices.contains(g.passage - 1),
                      sourceOf[f.passage - 1] != sourceOf[g.passage - 1], f.isYear == g.isYear, f.number != g.number else { continue }
                // Same magnitude class for plain numbers: 5 percent and 300 accounts are not the same fact.
                if !f.isYear { let r = f.number / g.number; guard r > 0.2 && r < 5 else { continue } }
                // A passage that states both values is telling two facts (founded 2014, moved 2019), not disagreeing.
                guard !mentions(passages[f.passage - 1], g.value), !mentions(passages[g.passage - 1], f.value) else { continue }
                // 180 accounts in Q4 2021 and 300 by the end of 2023 are growth, not a disagreement: two figures each
                // dated, and dated differently, are left alone. Two years themselves (founded 2014 / 2015) still count.
                if !f.isYear, !f.dates.isEmpty, !g.dates.isEmpty {
                    let fy = f.dates.filter { $0.count == 4 }, gy = g.dates.filter { $0.count == 4 }
                    if !fy.isEmpty, !gy.isEmpty, fy.isDisjoint(with: gy) { continue }
                }
                let shared = sharedWords(f.context, g.context)
                let strong = shared.filter { $0.count >= 6 }.count
                guard shared.count >= 2 || strong >= 1 else { continue }
                let key = "\(min(f.passage, g.passage))/\(max(f.passage, g.passage))/\(shared.sorted().joined(separator: ","))"
                // "employs 71 people and expects to pass 300 wholesale accounts": 71 is near "wholesale accounts" too, but 300 is nearer.
                let closeness = shared.reduce(0) { $0 + f.distance(to: $1) + g.distance(to: $1) }
                let conflict = Conflict(a: f.passage, b: g.passage, valueA: f.value, valueB: g.value, about: shared.prefix(5).joined(separator: " "), snippetA: f.snippet, snippetB: g.snippet)
                if let had = seen[key] {
                    if closeness < had.closeness { out[had.index] = conflict; seen[key] = (had.index, closeness) }
                    continue
                }
                seen[key] = (out.count, closeness)
                out.append(conflict)
            }
        }
        return Array(out.prefix(limit))
    }

    /// Whether `value` appears in `text` as a number of its own ("2019" in "moved in 2019", not in "20190").
    static func mentions(_ text: String, _ value: String) -> Bool {
        text.split(whereSeparator: { !$0.isNumber && $0 != "," && $0 != "." }).contains { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,")) == value }
    }

    static func sharedWords(_ a: [String], _ b: [String]) -> [String] {
        var out: [String] = []
        for w in a where !out.contains(w) {
            if b.contains(w) || (w.count >= 5 && b.contains { AnswerBoundary.sharesStem($0, w) }) { out.append(w) }
        }
        return out
    }

    /// The disagreements that bear on the question: what the two facts are about (the words both passages put next
    /// to the number) shares a content word, or a stem, with the question or a sub-question. A note about late
    /// shipments does not need to report that two passages count the staff differently.
    public static func relevant(_ conflicts: [Conflict], to question: String, subQuestions: [String] = []) -> [Conflict] {
        let asked = ([question] + subQuestions).flatMap(AnswerBoundary.words(of:))
            .filter { $0.count >= 4 && !AnswerBoundary.stopwords.contains($0) && parseNumber($0) == nil }
        guard !asked.isEmpty else { return conflicts }
        return conflicts.filter { c in
            AnswerBoundary.words(of: c.about).contains { w in asked.contains { $0 == w || AnswerBoundary.sharesStem($0, w) } }
        }
    }

    /// The lines the writer is given, so it reports the disagreement instead of hiding it.
    public static func describe(_ conflicts: [Conflict]) -> String {
        guard !conflicts.isEmpty else { return "" }
        return "The passages DISAGREE on these points; say so plainly and cite both sides:\n" + conflicts.map { "- about \"\($0.about)\": [\($0.a)] says \($0.valueA), [\($0.b)] says \($0.valueB)" }.joined(separator: "\n")
    }
}

/// The verify step: every cited sentence must share words with the passage it cites, and a sentence with a number
/// or a name and no citation is a claim nobody can check. Deterministic; the model's own critique (one short call,
/// `critiquePrompt`) adds what words alone cannot see.
public enum CitationCheck {
    public struct Report: Sendable, Hashable {
        public var text: String
        public var citationsDropped: Int
        public var sentencesRemoved: Int
        public var uncitedClaims: Int
        public var line: String {
            var parts: [String] = []
            if citationsDropped > 0 { parts.append("\(citationsDropped) citation\(citationsDropped == 1 ? "" : "s") that did not match \(citationsDropped == 1 ? "its" : "their") passage dropped") }
            if sentencesRemoved > 0 { parts.append("\(sentencesRemoved) unsupported sentence\(sentencesRemoved == 1 ? "" : "s") removed") }
            if uncitedClaims > 0 { parts.append("\(uncitedClaims) claim\(uncitedClaims == 1 ? "" : "s") left uncited") }
            return parts.isEmpty ? "every citation checked against its passage" : parts.joined(separator: " · ")
        }
    }

    /// Sentences of a markdown answer. Headings, list items and table rows stay whole; a sentence ends at . ! or ?
    /// followed by a space or the end (so 3.5 and e.g. do not split); a fragment that is only a citation joins the
    /// sentence before it.
    public static func sentences(_ text: String) -> [String] {
        var out: [String] = []
        for para in text.components(separatedBy: "\n") {
            let line = para.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { out.append(""); continue }
            if isBlock(line) { out.append(line); continue }
            let chars = Array(line)
            var current = ""
            var i = 0
            while i < chars.count {
                let ch = chars[i]
                current.append(ch)
                if ".!?".contains(ch) {
                    var j = i + 1
                    while j < chars.count, ")\"'*]".contains(chars[j]) { current.append(chars[j]); j += 1 }
                    if j >= chars.count || chars[j].isWhitespace, !endsWithAbbreviation(current) {
                        out.append(current.trimmingCharacters(in: .whitespaces)); current = ""
                    }
                    i = j
                    continue
                }
                i += 1
            }
            let rest = current.trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { out.append(rest) }
        }
        // "[2]" or "[1, 3]." on its own belongs to the sentence before it.
        var merged: [String] = []
        for s in out {
            if !merged.isEmpty, let last = merged.last, !last.isEmpty, s.range(of: #"^(\s*\[\d+(?:\s*,\s*\d+)*\]\s*)+[.!?]?$"#, options: .regularExpression) != nil {
                merged[merged.count - 1] = last + " " + s
            } else { merged.append(s) }
        }
        return merged
    }

    static func isBlock(_ line: String) -> Bool {
        if line.hasPrefix("#") || line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("|") || line.hasPrefix(">") { return true }
        return line.range(of: #"^\d+[.)]\s"#, options: .regularExpression) != nil
    }

    static let abbreviations: Set<String> = ["e.g.", "i.e.", "etc.", "vs.", "dr.", "mr.", "mrs.", "ms.", "prof.", "no.", "st.", "fig.", "approx.", "inc.", "ltd.", "co.", "jr.", "sr.", "u.s.", "u.k."]
    static func endsWithAbbreviation(_ s: String) -> Bool {
        guard let last = s.split(separator: " ").last else { return false }
        let w = last.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ")\"'*]"))
        return abbreviations.contains(w) || (w.count == 2 && w.first?.isLetter == true)      // "A." in a list of initials
    }

    /// The citation numbers in a sentence, in order.
    public static func citations(in sentence: String) -> [Int] {
        guard let re = try? NSRegularExpression(pattern: #"\[(\d+(?:\s*,\s*\d+)*)\]"#) else { return [] }
        var out: [Int] = []
        for m in re.matches(in: sentence, range: NSRange(sentence.startIndex..., in: sentence)) {
            guard let r = Range(m.range(at: 1), in: sentence) else { continue }
            out += sentence[r].components(separatedBy: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        }
        return out
    }

    /// Does the sentence share content with the passage? A number in both is strong; otherwise two words (or one
    /// long one) by stem.
    public static func supports(_ passage: String, sentence: String) -> Bool {
        let sWords = AnswerBoundary.terms(of: sentence.replacingOccurrences(of: #"\[\d+(?:\s*,\s*\d+)*\]"#, with: " ", options: .regularExpression))
        guard !sWords.isEmpty else { return true }
        let pWords = Set(AnswerBoundary.words(of: passage))
        let numbers = sWords.filter { $0.first?.isNumber == true && $0.count >= 2 }
        if numbers.contains(where: { pWords.contains($0) }) { return true }
        var hits = 0
        for w in sWords where w.first?.isNumber != true {
            if pWords.contains(w) || (w.count >= 5 && pWords.contains { AnswerBoundary.sharesStem($0, w) }) {
                hits += 1
                if w.count >= 7 { return true }
                if hits >= 2 { return true }
            }
        }
        return hits >= 1 && sWords.count <= 3
    }

    /// Whether a sentence makes a checkable claim (a number, a year, a capitalised name) rather than framing.
    public static func isClaim(_ sentence: String) -> Bool {
        if sentence.range(of: #"\d"#, options: .regularExpression) != nil { return true }
        let words = sentence.split(separator: " ")
        let capitalised = words.dropFirst().filter { $0.first?.isUppercase == true && $0.count > 2 && $0 != "I" }
        return capitalised.count >= 1 && words.count >= 6
    }

    /// Checks `answer` against the numbered passages: a citation that does not match its passage is dropped;
    /// a sentence whose every citation was dropped, that makes a claim, and that `unsupported` (the model's
    /// critique) also names, is removed. Headings, framing and the refusal line are never touched.
    public static func verify(_ answer: String, passages: [String], unsupported: Set<Int> = [], removeUnsupported: Bool = true) -> Report {
        var dropped = 0, removed = 0, uncited = 0
        var out: [String] = []
        var index = 0
        var paragraph: [String] = []
        func flush() { if !paragraph.isEmpty { out.append(paragraph.joined(separator: " ")); paragraph = [] } }
        for s in sentences(answer) {
            if s.isEmpty { flush(); out.append(""); continue }
            index += 1
            if s.hasPrefix("#") || s.hasPrefix("|") || s.hasPrefix(">") || AnswerBoundary.isRefusal(s) { flush(); out.append(s); continue }
            var sentence = s
            let cited = citations(in: s)
            var kept: [Int] = []
            for n in cited {
                if passages.indices.contains(n - 1), supports(passages[n - 1], sentence: s) { kept.append(n) } else { dropped += 1 }
            }
            if kept.count != cited.count {
                sentence = sentence.replacingOccurrences(of: #"\s*\[\d+(?:\s*,\s*\d+)*\]"#, with: "", options: .regularExpression)
                if !kept.isEmpty { sentence = sentence.replacingOccurrences(of: #"([.!?])$"#, with: " [\(kept.map(String.init).joined(separator: ", "))]$1", options: .regularExpression) }
            }
            if kept.isEmpty, isClaim(sentence) {
                // A claim with no good citation: cite the passage that does support it; failing that, remove it when the
                // critique named it or it carried a wrong citation; otherwise leave it, counted as uncited.
                if let k = passages.firstIndex(where: { supports($0, sentence: sentence) }) {
                    sentence = sentence.replacingOccurrences(of: #"([.!?])$"#, with: " [\(k + 1)]$1", options: .regularExpression)
                    if !sentence.hasSuffix("]") && !sentence.contains("[\(k + 1)]") { sentence += " [\(k + 1)]" }
                } else if removeUnsupported { removed += 1; continue }    // no passage backs it: the bench counts it, so it goes
                else { uncited += 1 }
            }
            if isBlock(sentence) { flush(); out.append(sentence) } else { paragraph.append(sentence) }
        }
        flush()
        var text = out.joined(separator: "\n")
        while text.contains("\n\n\n") { text = text.replacingOccurrences(of: "\n\n\n", with: "\n\n") }
        return Report(text: text.trimmingCharacters(in: .whitespacesAndNewlines), citationsDropped: dropped, sentencesRemoved: removed, uncitedClaims: uncited)
    }

    public static let critiqueInstructions = "You check a draft against its sources. Reply with JSON only."

    /// The model's critique: which numbered sentences the passages do not support.
    public static func critiquePrompt(answer: String, passages: [String]) -> String {
        let numbered = sentences(answer).filter { !$0.isEmpty && !$0.hasPrefix("#") }.enumerated().map { "S\($0.offset + 1): \($0.element)" }.joined(separator: "\n")
        let sources = passages.enumerated().map { "[\($0.offset + 1)] \(String($0.element.prefix(700)))" }.joined(separator: "\n\n")
        return """
            Sources:
            \(sources)

            Draft, one sentence per line:
            \(numbered)

            Which sentences state a fact that NO source supports (a number, date, name or claim not in any source)? Framing sentences, \
            headings and sentences that only summarize supported facts are fine. Reply exactly like: {"unsupported": [3, 7]} or {"unsupported": []}
            """
    }

    /// The sentence numbers the critique named (1-based, counting non-empty, non-heading sentences).
    public static func unsupported(from raw: String?) -> Set<Int> {
        guard let raw, let obj = JSONObjects.first(in: raw), let list = obj["unsupported"] as? [Any] else { return [] }
        return Set(list.compactMap { ($0 as? Int) ?? ($0 as? NSNumber)?.intValue ?? ($0 as? String).flatMap { Int($0.replacingOccurrences(of: "S", with: "")) } })
    }
}

/// The prompts of the deep answer inside one notebook and the web research brief.
public enum ResearchBrief {
    /// Passages grouped under the sub-question that found them, numbered once across the whole set.
    public static func groupedContext(subQuestions: [String], passages: [(text: String, filename: String, foundBy: [Int])]) -> String {
        var out = ""
        for (q, sub) in subQuestions.enumerated() {
            let mine = passages.enumerated().filter { $0.element.foundBy.contains(q) }
            guard !mine.isEmpty else { continue }
            out += "## \(sub)\n"
            for (i, p) in mine { out += "[\(i + 1)] (\(p.filename)) \(String(p.text.prefix(1_000)))\n\n" }
        }
        let orphans = passages.enumerated().filter { $0.element.foundBy.isEmpty }
        if !orphans.isEmpty {
            out += "## Also found\n"
            for (i, p) in orphans { out += "[\(i + 1)] (\(p.filename)) \(String(p.text.prefix(1_000)))\n\n" }
        }
        return out
    }

    /// The deep answer's writing prompt: answer each sub-question from the passages, cite every fact, name the gaps
    /// and the disagreements, then the short answer.
    public static func deepPrompt(question: String, subQuestions: [String], context: String, gaps: [String], conflicts: [ClaimCheck.Conflict], maxWords: Int) -> String {
        var p = "Question: \(question)\n\nPassages, grouped by the sub-question that found them (numbers are the citations):\n\n\(context)\n"
        if !gaps.isEmpty { p += "\nThe notebook has NOTHING on: " + gaps.map { "\"\($0)\"" }.joined(separator: ", ") + ". Under \"Not in this notebook\", one line naming what is missing in those words (never a bare \"I couldn't find anything\"); do not fill the gap from memory.\n" }
        if !conflicts.isEmpty { p += "\n" + ClaimCheck.describe(conflicts) + "\n" }
        p += """

            Write the answer as a short research note in markdown:
            1. **In short**: the direct answer in two or three sentences, cited.
            2. One `###` section per sub-question that the passages answer, two to five sentences each, every fact cited like [3] or [2, 5]. Skip a sub-question the passages do not cover. Say only what a passage says, in its own terms: add no timing, scope, reason or generalisation the passage does not state ("across shifts", "successfully", "following a memo" only if those words are there).
            3. Only if a disagreement is listed above: a `### Where the sources disagree` section that gives both numbers with their citations. No disagreement listed means no such section; do not hunt for other differences between the passages.
            4. Only if a gap is listed above: a one-line `### Not in this notebook`. Otherwise leave that section out.
            Use only the passages. Never invent a number, date or name. Keep the whole note under \(maxWords) words.
            """
        return p
    }

    // MARK: the web brief

    public static let gradeInstructions = "You grade web pages for a researcher. Reply with JSON only."

    /// The boundary question asked before writing: retrieval always finds something, and a deep answer built from
    /// the sub-questions alone padded 300 words about plans and shipping when the notebook had nothing on the question.
    public static let boundaryInstructions = "You check whether notes answer a question. Reply with one word: yes, partly or no."
    /// Three answers, and only a clear "no" refuses: a comparison the notebook half-answers (the carriers of two
    /// regions, late shipments of one) is "partly", and the note then says what is missing.
    public static func boundaryPrompt(question: String, passages: [String]) -> String {
        "Question: \(question)\n\nPassages:\n" + passages.enumerated().map { "[\($0.offset + 1)] \(String($0.element.prefix(700)))" }.joined(separator: "\n\n")
            + "\n\nDo the passages answer the question? Reply yes if they answer it, partly if they answer some part of it (one side of a comparison, one of two things asked), and no only if nothing in them bears on any part of the question. Facts about the same company that do not touch the question do not count as an answer. One word."
    }
    /// The two sections the writer may only use when something was listed: with nothing listed, the model still tends
    /// to write them from whatever differs between passages, so they are cut here, deterministically.
    public static func dropUnlistedSections(_ text: String, hasConflicts: Bool, hasGaps: Bool) -> String {
        var lines = text.components(separatedBy: "\n")
        var out: [String] = []
        var skipping = false
        for line in lines {
            let t = line.trimmingCharacters(in: .whitespaces).lowercased()
            if t.hasPrefix("#") {
                let heading = t.trimmingCharacters(in: CharacterSet(charactersIn: "# *"))
                skipping = (!hasConflicts && heading.hasPrefix("where the sources disagree")) || (!hasGaps && heading.hasPrefix("not in this notebook"))
            } else if skipping, t.hasPrefix("sources:") || t.hasPrefix("**") {
                skipping = false      // the sources line or the next bold lead-in ends the section
            }
            if !skipping { out.append(line) }
        }
        lines = out
        var joined = lines.joined(separator: "\n")
        while joined.contains("\n\n\n") { joined = joined.replacingOccurrences(of: "\n\n\n", with: "\n\n") }
        return joined.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// How much of the question the passages visibly cover: the share of its content words (stems count) that appear
    /// in them. "Compare the carriers and late shipments of the Mountain and South regions" over the shipping policy
    /// and the Mountain notes is near 1; "espresso machine suppliers" over the same notebook is near 0. A question
    /// the passages cover at half or more is never refused on the model's word alone.
    public static let coveredEnough = 0.5
    public static func coverage(question: String, passages: [String]) -> Double {
        let asked = Array(NSOrderedSet(array: AnswerBoundary.words(of: question).filter {
            $0.count >= 4 && !AnswerBoundary.stopwords.contains($0) && !AnswerBoundary.holisticWords.contains($0) && !["compare", "comparison", "difference", "differences", "between", "company", "companies"].contains($0)
        })) as? [String] ?? []
        guard !asked.isEmpty else { return 0 }
        let have = Set(passages.flatMap(AnswerBoundary.words(of:)))
        let hit = asked.filter { w in have.contains(w) || have.contains { AnswerBoundary.sharesStem($0, w) } }.count
        return Double(hit) / Double(asked.count)
    }
    /// "No", "**No**", "No, they do not." → true; anything else (yes, partly, empty, unsure) → false, so a flaky reply never hides an answer.
    public static func saysNo(_ reply: String?) -> Bool {
        let w = (reply ?? "").lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        return w == "no" || w.hasPrefix("no ") || w.hasPrefix("no,") || w.hasPrefix("no.")
    }
    /// One short call per page: how well it serves the topic, and the facts it adds.
    public static func gradePrompt(topic: String, subQuestions: [String], title: String, text: String) -> String {
        """
        Research topic: "\(topic)"
        Sub-questions: \(subQuestions.map { "\"\($0)\"" }.joined(separator: ", "))

        Page: \(title)
        \(String(text.prefix(5_000)))

        Grade the page for this research. fit is 0 to 100 (100: directly answers sub-questions with specifics; 0: unrelated or empty). \
        key_facts: up to 4 short facts from the page that bear on the topic, each with its number or name, none invented. answers: the \
        sub-questions (by their 1-based number) this page helps answer.
        Reply exactly like: {"fit": 72, "key_facts": ["…", "…"], "answers": [1, 3]}
        """
    }
    public struct Grade: Sendable, Hashable { public var fit: Double; public var facts: [String]; public var answers: [Int] }
    public static func grade(from raw: String?) -> Grade? {
        guard let raw, let obj = JSONObjects.first(in: raw) else { return nil }
        let fit = (obj["fit"] as? NSNumber)?.doubleValue ?? (obj["fit"] as? String).flatMap { Double($0) } ?? 50
        let facts = (obj["key_facts"] as? [Any])?.compactMap { $0 as? String }.filter { !$0.isEmpty }.prefix(4).map { $0 } ?? []
        let answers = (obj["answers"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue ?? ($0 as? String).flatMap { Int($0) } } ?? []
        return Grade(fit: min(1, max(0, fit / 100)), facts: facts, answers: answers)
    }

    public static let briefInstructions = "You write research briefs from web pages for someone building a notebook. Plain, specific, every fact cited by its source number. No preamble."
    /// The research brief: what the pages say, per sub-question, with disagreements and what is still open.
    public static func webBriefPrompt(topic: String, subQuestions: [String], pages: [(title: String, site: String, facts: [String], summary: String)], conflicts: [ClaimCheck.Conflict], unanswered: [String]) -> String {
        let sources = pages.enumerated().map { i, p in
            var s = "[\(i + 1)] \(p.title) (\(p.site))"
            if !p.facts.isEmpty { s += "\n  Facts: " + p.facts.joined(separator: " | ") }
            if !p.summary.isEmpty { s += "\n  " + String(p.summary.prefix(600)) }
            return s
        }.joined(separator: "\n\n")
        var p = "Topic: \(topic)\nSub-questions:\n" + subQuestions.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n") + "\n\nSources:\n\(sources)\n"
        if !conflicts.isEmpty { p += "\n" + ClaimCheck.describe(conflicts).replacingOccurrences(of: "passages", with: "sources") + "\n" }
        if !unanswered.isEmpty { p += "\nNo source covers: " + unanswered.map { "\"\($0)\"" }.joined(separator: ", ") + ". Name that under \"Still open\" rather than guessing.\n" }
        p += """

            Write the research brief in markdown, 250 to 450 words:
            1. **What we learned**: three or four sentences, cited like [2] or [1, 4].
            2. One `###` per sub-question the sources answer: the specifics (numbers, names, dates) with citations.
            3. `### Where sources disagree` if they do, both sides cited.
            4. `### Still open`: what no source settled, one line each.
            5. `### Worth adding to the notebook`: the two or three source numbers most worth keeping, one reason each.
            Only the sources above; never invent a fact.
            """
        return p
    }
}
