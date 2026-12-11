import Foundation

/// The fast-jobs course of the model lab: the "System 1" work the old app gave Phi-4-mini (which action the user
/// means, three follow-up questions, a rewritten search query), scored for any set-up that can do it: the answer model
/// alone (today), another generative model, or a decision head over the search embedder's vectors. Pure: the gold set,
/// the grading, the decision head's maths and the machine profiles that project a run onto a smaller Mac.
public enum FastJobs {

    // MARK: routing

    /// What the user can mean in the Ask bar, as the Mac routes it. The decision head and the models pick one of these.
    public static let routes = ["ask", "deep", "note", "web", "sources", "record", "brief", "research", "mail", "collect", "people", "studio"]

    public struct Utterance: Codable, Sendable, Hashable, Identifiable {
        public var id: String { text }
        public var text: String
        public var route: String
        /// Seed lines train the decision head; the rest are held out and grade every set-up.
        public var seed: Bool
        public init(_ text: String, _ route: String, seed: Bool = false) { self.text = text; self.route = route; self.seed = seed }
    }

    /// Four lines per route: two seeds, two held out. Plain requests a person types, not the slash commands.
    public static let utterances: [Utterance] = [
        Utterance("How many employees does Harbor Lights have?", "ask", seed: true),
        Utterance("What does the handbook say about late shipments?", "ask", seed: true),
        Utterance("Who is Daniel Okafor?", "ask"),
        Utterance("When was the Lighthouse subscription launched?", "ask"),
        Utterance("Dig into this properly: why did the Mountain region grow faster than the South?", "deep", seed: true),
        Utterance("Give me a thorough, checked answer on the wellness program with every source", "deep", seed: true),
        Utterance("Go deeper on the carrier comparison and verify each claim", "deep"),
        Utterance("I want the full research treatment on the founding year dispute", "deep"),
        Utterance("Note to self: call Marcus about the credit policy on Monday", "note", seed: true),
        Utterance("Jot this down: the roaster wants beans twice a week from now on", "note", seed: true),
        Utterance("Save a note that the wellness pilot starts in January", "note"),
        Utterance("Write down: ask Hana for the sleep consultation numbers", "note"),
        Utterance("Find pages on the web about coffee roastery staffing", "web", seed: true),
        Utterance("Search the internet for articles on night-shift wellness programs", "web", seed: true),
        Utterance("Look online for the latest on UPS and FedEx late-delivery credits", "web"),
        Utterance("Can you find some websites about subscription coffee clubs?", "web"),
        Utterance("Add these PDFs to the notebook", "sources", seed: true),
        Utterance("Import the handbook file from my Downloads folder", "sources", seed: true),
        Utterance("Put this spreadsheet into the notebook's sources", "sources"),
        Utterance("I have a document to add", "sources"),
        Utterance("Start recording the meeting", "record", seed: true),
        Utterance("Record this call and write it up afterwards", "record", seed: true),
        Utterance("Begin a meeting recording now", "record"),
        Utterance("Capture the audio of this stand-up", "record"),
        Utterance("What did I miss? Give me my morning brief", "brief", seed: true),
        Utterance("Catch me up on what happened across my notebooks", "brief", seed: true),
        Utterance("Morning summary please", "brief"),
        Utterance("What's new since yesterday?", "brief"),
        Utterance("Run a research job on regional growth trends in specialty coffee", "research", seed: true),
        Utterance("Start a research project about late-shipment policies in retail", "research", seed: true),
        Utterance("Kick off research into employee wellness programs for night shifts", "research"),
        Utterance("Research the history of subscription cafes for me", "research"),
        Utterance("Check my mail for anything about the Mountain region", "mail", seed: true),
        Utterance("Any new emails from Marcus about credits?", "mail", seed: true),
        Utterance("Look through my inbox for shipment complaints", "mail"),
        Utterance("Fetch mail now", "mail"),
        Utterance("Collect new articles for this notebook", "collect", seed: true),
        Utterance("Run the collector on the coffee feeds", "collect", seed: true),
        Utterance("Pull in fresh items from the watched pages", "collect"),
        Utterance("Gather the latest from my feeds", "collect"),
        Utterance("Build a profile of Rosa Alvarez", "people", seed: true),
        Utterance("Who is Hana Sato, professionally? Pull her public profile together", "people", seed: true),
        Utterance("Profile the regional manager before my call", "people"),
        Utterance("What can you find out about Nadia Reyes the roaster?", "people"),
        Utterance("Make a quiz from this notebook", "studio", seed: true),
        Utterance("Turn the handbook into a podcast", "studio", seed: true),
        Utterance("Create flashcards on the shipping policy", "studio"),
        Utterance("Generate a video explainer of the wellness program", "studio"),
    ]

    public static var heldOut: [Utterance] { utterances.filter { !$0.seed } }
    public static var seeds: [Utterance] { utterances.filter(\.seed) }

    /// The one-word question a generative model is asked for routing.
    public static func routingPrompt(_ text: String) -> String {
        "A person typed this into their notebook app:\n\n\"\(text)\"\n\nWhich action do they want? Reply with exactly one word from this list and nothing else: \(routes.joined(separator: ", ")).\n\nask = a question about the notebook; deep = a thorough, verified answer; note = save a note; web = find pages on the web; sources = add files; record = record a meeting; brief = what happened lately; research = start a research job; mail = check email; collect = run the collector on feeds; people = profile a person; studio = make a quiz, flashcards, podcast or video."
    }

    /// The route a model's reply names, or nil.
    public static func route(in reply: String) -> String? {
        let words = reply.lowercased().split { !$0.isLetter }.map(String.init)
        return words.first { routes.contains($0) }
    }

    // MARK: follow-ups and rewrites

    public struct FollowUpCase: Codable, Sendable, Hashable, Identifiable {
        public var id: String { question }
        public var question: String
        public var answer: String
    }

    public static let followUpCases: [FollowUpCase] = [
        FollowUpCase(question: "What happens when a shipment is late?", answer: "Late shipments are credited at 5 percent after two days [1]. The regional manager signs off on each credit, and Marcus Lindqvist handles the Mountain region's cases [2]."),
        FollowUpCase(question: "What is the night-shift wellness program?", answer: "Launched in January 2024, the program gives night-shift staff a sleep consultation with Hana Sato and moves the latest shift end to 2 am [1]. Eight employees joined in the first month [3]."),
        FollowUpCase(question: "How many members does the Lighthouse subscription have?", answer: "The Lighthouse subscription, started in February 2023, had 2,400 members by June [2]."),
    ]

    public static func followUpPrompt(_ c: FollowUpCase) -> String {
        "Question: \(c.question)\nAnswer: \(c.answer)\n\nWrite three short follow-up questions a reader would ask next, each under 12 words and about something the answer touched. Reply exactly like: {\"questions\": [\"…\", \"…\", \"…\"]}"
    }

    /// Three real questions, each short, each about the answer, none a repeat of the question.
    public static func gradeFollowUps(_ c: FollowUpCase, reply: String) -> ModelLab.Grade {
        guard let obj = jsonObject(in: reply), let list = obj["questions"] as? [Any] else { return ModelLab.Grade(score: 0, note: "no JSON list") }
        let qs = list.compactMap { $0 as? String }.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !qs.isEmpty else { return ModelLab.Grade(score: 0, note: "empty list") }
        let answerWords = Set(words(c.answer))
        let questionWords = Set(words(c.question))
        var good = 0
        for q in qs.prefix(3) {
            let w = words(q)
            let onTopic = !Set(w).intersection(answerWords.subtracting(stopWords)).isEmpty
            let fresh = Set(w).subtracting(questionWords).count >= 2
            if q.hasSuffix("?"), w.count <= 14, w.count >= 3, onTopic, fresh { good += 1 }
        }
        var s = Double(good) / 3
        if qs.count != 3 { s -= 0.2 }
        return ModelLab.Grade(score: s, note: "\(good) of 3 good question\(good == 1 ? "" : "s")" + (qs.count != 3 ? ", \(qs.count) returned" : ""))
    }

    public struct RewriteCase: Codable, Sendable, Hashable, Identifiable {
        public var id: String { question }
        public var question: String
        /// A rewrite must keep at least one of these (the thing the question is about).
        public var keep: [String]
    }

    public static let rewriteCases: [RewriteCase] = [
        RewriteCase(question: "How fast did the Mountain region grow in the year to June 2023?", keep: ["mountain", "growth", "grow", "grew"]),
        RewriteCase(question: "Who handles the credit when a shipment is late?", keep: ["credit", "late", "shipment"]),
        RewriteCase(question: "What is the Lighthouse subscription?", keep: ["lighthouse", "subscription"]),
    ]

    public static func rewritePrompt(_ c: RewriteCase) -> String {
        "Rewrite this question as two different short search queries that would find the same facts in a set of notes, using other words where you can. One query per line, nothing else.\n\nQuestion: \(c.question)"
    }

    /// Two lines, different from each other and from the question, each short and still about the subject.
    public static func gradeRewrite(_ c: RewriteCase, reply: String) -> ModelLab.Grade {
        let lines = reply.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "-•*0123456789.) \"")) }.filter { !$0.isEmpty }
        guard !lines.isEmpty else { return ModelLab.Grade(score: 0, note: "no lines") }
        let qw = Set(words(c.question))
        var good = 0
        for l in lines.prefix(2) {
            let w = words(l)
            let keeps = c.keep.contains { k in w.contains { $0.hasPrefix(k) } }
            let differs = Set(w).subtracting(qw).count >= 2 && Set(w) != qw
            if keeps, differs, w.count <= 15 { good += 1 }
        }
        let distinct = lines.count >= 2 ? Set(lines.prefix(2).map { $0.lowercased() }).count == 2 : false
        var s = Double(good) / 2
        if !distinct { s -= 0.3 }
        if lines.count != 2 { s -= 0.1 }
        return ModelLab.Grade(score: s, note: "\(good) of 2 usable" + (distinct ? "" : ", not two distinct lines"))
    }

    static let stopWords: Set<String> = ["the", "a", "an", "and", "or", "of", "to", "in", "on", "at", "is", "are", "was", "were", "for", "by", "with", "it", "its", "this", "that", "what", "who", "how", "when", "does", "do", "did", "has", "have", "had", "from", "as", "be", "there", "their", "they", "each", "after", "per", "percent"]

    static func words(_ s: String) -> [String] {
        s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 1 }
    }

    static func jsonObject(in text: String) -> [String: Any]? { ModelLab.jsonObject(in: text) }

    // MARK: the decision head

    /// A decision model that costs nothing to run: one prototype per route in the search embedder's vector space.
    /// Trained in closed form (a mean per class), it learns from new examples by moving a prototype, so the big model's
    /// calls and the user's corrections can keep teaching it on the device, with no gradient pass and no training run.
    public struct DecisionHead: Codable, Sendable, Hashable {
        public struct Prototype: Codable, Sendable, Hashable {
            public var label: String
            public var sum: [Float]
            public var count: Int
            public var vector: [Float] { DecisionHead.normalized(sum) }
        }
        public var prototypes: [Prototype] = []
        /// Below this margin between the best and second-best route, the head is unsure and the big model decides.
        public var unsureBelow: Float = 0.05

        public init() {}

        public static func normalized(_ v: [Float]) -> [Float] {
            let n = v.reduce(0) { $0 + $1 * $1 }.squareRoot()
            return n > 0 ? v.map { $0 / n } : v
        }

        static func dot(_ a: [Float], _ b: [Float]) -> Float {
            var s: Float = 0
            for i in 0..<min(a.count, b.count) { s += a[i] * b[i] }
            return s
        }

        /// Adds one example: the prototype for its route moves toward it (a running mean).
        public mutating func learn(_ vector: [Float], label: String) {
            let v = Self.normalized(vector)
            if let i = prototypes.firstIndex(where: { $0.label == label }) {
                for j in 0..<min(prototypes[i].sum.count, v.count) { prototypes[i].sum[j] += v[j] }
                prototypes[i].count += 1
            } else {
                prototypes.append(Prototype(label: label, sum: v, count: 1))
            }
        }

        public static func trained(_ examples: [(vector: [Float], label: String)]) -> DecisionHead {
            var h = DecisionHead()
            for e in examples { h.learn(e.vector, label: e.label) }
            return h
        }

        public struct Decision: Sendable, Hashable {
            public var label: String
            /// Cosine to the winning prototype.
            public var similarity: Float
            /// Winning similarity minus the runner-up's: the head's confidence.
            public var margin: Float
            public var unsure: Bool
        }

        public func decide(_ vector: [Float]) -> Decision? {
            guard !prototypes.isEmpty else { return nil }
            let v = Self.normalized(vector)
            let scored = prototypes.map { ($0.label, Self.dot($0.vector, v)) }.sorted { $0.1 > $1.1 }
            let margin = scored.count > 1 ? scored[0].1 - scored[1].1 : scored[0].1
            return Decision(label: scored[0].0, similarity: scored[0].1, margin: margin, unsure: margin < unsureBelow)
        }

        /// Right answers over a labelled set, and how many it would have handed to the big model.
        public func accuracy(_ examples: [(vector: [Float], label: String)]) -> (correct: Int, unsure: Int, total: Int) {
            var correct = 0, unsure = 0
            for e in examples {
                guard let d = decide(e.vector) else { continue }
                if d.label == e.label { correct += 1 }
                if d.unsure { unsure += 1 }
            }
            return (correct, unsure, examples.count)
        }

        /// The gate a retrained head must pass before it replaces the one in use: at least as right on the gold set.
        public static func accepts(_ candidate: DecisionHead, over current: DecisionHead, gold: [(vector: [Float], label: String)]) -> Bool {
            candidate.accuracy(gold).correct >= current.accuracy(gold).correct
        }
    }

    // MARK: machine profiles

    /// A Mac the lab projects a run onto. Decode speed on Apple silicon tracks memory bandwidth almost one to one for
    /// models of this size, so a run measured on one chip is scaled by the bandwidth ratio; memory fit is against the
    /// profile's GPU working set (about three quarters of its memory). A projection, labelled as one in the report.
    public struct MachineProfile: Codable, Sendable, Hashable, Identifiable {
        public var id: String { name }
        public var name: String
        public var chip: String
        public var memoryGB: Double
        /// GB/s, from Apple's published figures.
        public var bandwidth: Double
        public var workingSetGB: Double { memoryGB * 0.75 }
        public init(name: String, chip: String, memoryGB: Double, bandwidth: Double) { self.name = name; self.chip = chip; self.memoryGB = memoryGB; self.bandwidth = bandwidth }
    }

    public static let profiles: [MachineProfile] = [
        MachineProfile(name: "M2 · 16 GB", chip: "M2", memoryGB: 16, bandwidth: 100),
        MachineProfile(name: "M2 Pro · 16 GB", chip: "M2 Pro", memoryGB: 16, bandwidth: 200),
        MachineProfile(name: "M3 · 16 GB", chip: "M3", memoryGB: 16, bandwidth: 100),
        MachineProfile(name: "M3 Pro · 18 GB", chip: "M3 Pro", memoryGB: 18, bandwidth: 150),
        MachineProfile(name: "M4 · 16 GB", chip: "M4", memoryGB: 16, bandwidth: 120),
        MachineProfile(name: "M4 Pro · 24 GB", chip: "M4 Pro", memoryGB: 24, bandwidth: 273),
        MachineProfile(name: "M5 · 24 GB", chip: "M5", memoryGB: 24, bandwidth: 153),
    ]

    /// Memory bandwidth of the chip a Mac reports ("Apple M5 Pro" → 300), for the ratio; nil when unknown.
    public static func bandwidth(ofChip brand: String) -> Double? {
        let b = brand.lowercased()
        let table: [(String, Double)] = [
            ("m5 ultra", 1_200), ("m5 max", 614), ("m5 pro", 300), ("m5", 153),
            ("m4 ultra", 1_092), ("m4 max", 546), ("m4 pro", 273), ("m4", 120),
            ("m3 ultra", 819), ("m3 max", 400), ("m3 pro", 150), ("m3", 100),
            ("m2 ultra", 800), ("m2 max", 400), ("m2 pro", 200), ("m2", 100),
            ("m1 ultra", 800), ("m1 max", 400), ("m1 pro", 200), ("m1", 68),
        ]
        return table.first { b.contains($0.0) }?.1
    }

    /// Seconds measured here, projected onto the profile: slower by the bandwidth ratio.
    public static func project(seconds: Double, measuredBandwidth: Double, onto p: MachineProfile) -> Double {
        guard measuredBandwidth > 0 else { return seconds }
        return seconds * measuredBandwidth / p.bandwidth
    }

    /// Whether models adding up to `gb` (with the embedder and the app, about 1.5 GB) fit the profile.
    public static func fit(modelsGB gb: Double, on p: MachineProfile) -> String {
        let need = gb + 1.5
        if need <= p.workingSetGB * 0.8 { return "fits" }
        if need <= p.workingSetGB { return "tight" }
        return "too big"
    }

    // MARK: a run

    public struct Result: Codable, Sendable, Hashable, Identifiable {
        public var id: UUID
        public var date: Date
        /// "Answer model alone", a model's short name, or "Decision head".
        public var setup: String
        public var modelId: String
        public var family: String
        public var device: String
        /// The chip's bandwidth on the Mac that ran it, for projections.
        public var bandwidth: Double?
        public var routingCorrect: Int
        public var routingTotal: Int
        public var routingUnsure: Int
        public var routingSeconds: Double        // per utterance
        public var followUps: Double?            // 0…1 mean, nil for the head
        public var followUpSeconds: Double?
        public var rewrites: Double?
        public var rewriteSeconds: Double?
        public var modelGB: Double
        public var problems: [String]

        public init(id: UUID = UUID(), date: Date = Date(), setup: String, modelId: String, family: String, device: String, bandwidth: Double?,
                    routingCorrect: Int, routingTotal: Int, routingUnsure: Int, routingSeconds: Double,
                    followUps: Double?, followUpSeconds: Double?, rewrites: Double?, rewriteSeconds: Double?, modelGB: Double, problems: [String]) {
            self.id = id; self.date = date; self.setup = setup; self.modelId = modelId; self.family = family; self.device = device; self.bandwidth = bandwidth
            self.routingCorrect = routingCorrect; self.routingTotal = routingTotal; self.routingUnsure = routingUnsure; self.routingSeconds = routingSeconds
            self.followUps = followUps; self.followUpSeconds = followUpSeconds; self.rewrites = rewrites; self.rewriteSeconds = rewriteSeconds
            self.modelGB = modelGB; self.problems = problems
        }

        public var routingAccuracy: Double { routingTotal > 0 ? Double(routingCorrect) / Double(routingTotal) : 0 }

        /// Seconds a person would wait on the profile for one routing call, one follow-up set and one rewrite.
        public func projected(_ p: MachineProfile) -> (routing: Double, followUps: Double?, rewrites: Double?) {
            let b = bandwidth ?? p.bandwidth
            return (FastJobs.project(seconds: routingSeconds, measuredBandwidth: b, onto: p),
                    followUpSeconds.map { FastJobs.project(seconds: $0, measuredBandwidth: b, onto: p) },
                    rewriteSeconds.map { FastJobs.project(seconds: $0, measuredBandwidth: b, onto: p) })
        }
    }

    // MARK: the bar

    /// The pass bar, fixed before any result (Patrick, 2026-12-03): the app works well as it is, so a fast layer earns its
    /// place only with no loss in quality, a saving a person feels on a 16 GB Mac, and a fit beside the answer model.
    public struct Verdict: Codable, Sendable, Hashable {
        public var passes: Bool
        public var lines: [String]
    }

    public static let bar = "No loss: routing at least as right as the answer model alone; follow-ups and rewrites at least 90% of its scores. "
        + "Felt saving: projected onto M2 · 16 GB, the fast jobs take at most half the answer model's time and save at least 2 s per answer. "
        + "Fit: loaded beside the answer model, the pair fits the 16 GB working set with room (not tight). "
        + "Decision head: at most 1 in 10 lines handed back as unsure."

    /// `candidate` against `baseline` (the answer model alone), on `profile` (the M2 16 GB profile by default).
    public static func verdict(_ candidate: Result, against baseline: Result, answerModelGB: Double, profile p: MachineProfile = profiles[0]) -> Verdict {
        var lines: [String] = []
        var ok = true
        func check(_ pass: Bool, _ line: String) { lines.append((pass ? "✓ " : "✗ ") + line); if !pass { ok = false } }
        check(candidate.routingCorrect >= baseline.routingCorrect,
              "routing \(candidate.routingCorrect) of \(candidate.routingTotal) right, answer model \(baseline.routingCorrect)")
        if let f = candidate.followUps, let b = baseline.followUps {
            check(f >= 0.9 * b, "follow-ups \(pct(100 * f)) against \(pct(100 * b))")
        }
        if let r = candidate.rewrites, let b = baseline.rewrites {
            check(r >= 0.9 * b, "rewrites \(pct(100 * r)) against \(pct(100 * b))")
        }
        let c = candidate.projected(p), base = baseline.projected(p)
        let candidateJob = c.routing + (c.followUps ?? 0) + (c.rewrites ?? 0)
        let baseJob = base.routing + (base.followUps ?? 0) + (base.rewrites ?? 0)
        let saved = baseJob - candidateJob
        check(candidateJob <= baseJob / 2 && saved >= 2,
              "on \(p.name): fast jobs \(fmt(candidateJob, 1)) s against \(fmt(baseJob, 1)) s, saving \(fmt(saved, 1)) s per answer (needs half the time and 2 s)")
        let together = answerModelGB + candidate.modelGB
        check(fit(modelsGB: together, on: p) == "fits", "memory beside the answer model: \(fmt(together, 1)) GB, \(fit(modelsGB: together, on: p)) on \(p.name)")
        if candidate.setup == "Decision head" {
            check(candidate.routingUnsure * 10 <= candidate.routingTotal, "unsure on \(candidate.routingUnsure) of \(candidate.routingTotal) lines (at most 1 in 10)")
        }
        return Verdict(passes: ok, lines: lines)
    }

    public static func markdown(_ results: [Result], answerModelGB: Double, profile: MachineProfile?) -> String {
        var md = "# Fast jobs · \(results.count) set-up\(results.count == 1 ? "" : "s")\n\n"
        md += "Routing: \(heldOut.count) held-out lines over \(routes.count) actions. Follow-ups: \(followUpCases.count) cases. Rewrites: \(rewriteCases.count) cases.\n\n"
        md += "| Set-up | Routing | Unsure | s / route | Follow-ups | s | Rewrites | s | Model GB |\n|---|---|---|---|---|---|---|---|---|\n"
        for r in results {
            md += "| \(r.setup) | \(pct(100 * r.routingAccuracy)) (\(r.routingCorrect)/\(r.routingTotal)) | \(r.routingUnsure) | \(fmt(r.routingSeconds, 2)) | \(r.followUps.map { pct(100 * $0) } ?? "–") | \(r.followUpSeconds.map { fmt($0, 1) } ?? "–") | \(r.rewrites.map { pct(100 * $0) } ?? "–") | \(r.rewriteSeconds.map { fmt($0, 1) } ?? "–") | \(fmt(r.modelGB, 1)) |\n"
        }
        md += "\n## The bar\n\n\(bar)\n\n"
        if let base = results.first(where: { $0.setup == "Answer model alone" }) {
            for r in results where r.setup != "Answer model alone" {
                let v = verdict(r, against: base, answerModelGB: answerModelGB, profile: profile ?? profiles[0])
                md += "### \(r.setup): \(v.passes ? "PASSES the bar" : "does not clear the bar")\n\n" + v.lines.map { "- \($0)" }.joined(separator: "\n") + "\n\n"
            }
        } else {
            md += "No run of the answer model alone yet: nothing to judge against.\n\n"
        }
        if let p = profile {
            md += "\n## Projected onto \(p.name) (a projection by memory bandwidth, not a measurement)\n\n| Set-up | s / route | Follow-ups s | Rewrites s | Fits with the answer model? |\n|---|---|---|---|---|\n"
            for r in results {
                let pr = r.projected(p)
                let together = r.setup == "Answer model alone" ? answerModelGB : answerModelGB + r.modelGB
                md += "| \(r.setup) | \(fmt(pr.routing, 2)) | \(pr.followUps.map { fmt($0, 1) } ?? "–") | \(pr.rewrites.map { fmt($0, 1) } ?? "–") | \(fit(modelsGB: together, on: p)) (\(fmt(together, 1)) GB) |\n"
            }
        }
        return md
    }

    static func pct(_ v: Double) -> String { "\(Int(v.rounded()))%" }
    static func fmt(_ v: Double, _ digits: Int) -> String { v.isNaN ? "–" : v.formatted(.number.precision(.fractionLength(digits))) }

    public static func historyURL(in folder: URL) -> URL { folder.appending(path: "fast-jobs.json") }
    public static func history(in folder: URL) -> [Result] {
        guard let data = try? Data(contentsOf: historyURL(in: folder)) else { return [] }
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return (try? d.decode([Result].self, from: data)) ?? []
    }
    public static func save(_ results: [Result], in folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? e.encode(Array(results.prefix(100))) { try? data.write(to: historyURL(in: folder), options: .atomic) }
    }
}
