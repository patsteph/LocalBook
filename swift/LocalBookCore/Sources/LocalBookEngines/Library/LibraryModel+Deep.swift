import Foundation
import LocalBookCore
import MLX
import MLXLMCommon

/// The deep answer: `/deep <question>` or "Go deeper" under an answer. The five steps of `ResearchPipeline`, inside
/// one notebook: PLAN sub-questions (rules plus one short model call), GATHER passages for each with the normal
/// retrieval and its second look, CHECK the passages against each other for numbers that disagree, WRITE one cited
/// note that streams in, VERIFY every citation against its passage and drop what nothing supports. `deepAnswer` is the
/// UI-free pipeline (the research bench runs it too); `askDeep` shows it in the live area with the step rail.
extension LibraryModel {
    public static let deepPassageCap = 12

    public struct DeepAnswer: Sendable {
        public let answer: String
        public let sources: [LibraryHit]
        public let subQuestions: [String]
        public let gaps: [String]
        public let conflicts: [ClaimCheck.Conflict]
        public let check: CitationCheck.Report?
        public let progress: ResearchProgress
        public let stopped: Bool
        public var seconds: Double { progress.seconds }
        public var statusLine: String {
            if stopped { return "Stopped" }
            if sources.isEmpty { return "Deep answer · nothing in this notebook about that · \(Int(seconds)) s" }
            var line = "Deep answer · \(subQuestions.count) sub-questions · \(sources.count) passages from \(Set(sources.map(\.sourceId)).count) sources"
            if !conflicts.isEmpty { line += " · \(conflicts.count) disagreement\(conflicts.count == 1 ? "" : "s") named" }
            if !gaps.isEmpty { line += " · \(gaps.count) gap\(gaps.count == 1 ? "" : "s")" }
            return line + " · \(Int(seconds)) s"
        }
    }

    /// The pipeline, UI-free. `onProgress` gets every change of the step rail, `onDraft` the answer as it streams
    /// with the passages it cites. Throws only when the search model or the answer model is not there.
    public func deepAnswer(question: String, notebook scope: String, track: Bool = false,
                           onProgress: (@MainActor (ResearchProgress) -> Void)? = nil,
                           onDraft: (@MainActor (String, [LibraryHit]) -> Void)? = nil) async throws -> DeepAnswer {
        guard store != nil, engine != nil, tokenizer != nil else { throw LibraryError.badResponse("search model not ready") }
        var progress = ResearchProgress()
        func show() { onProgress?(progress) }
        let title = notebookTitle(scope)

        // PLAN
        progress.begin(.plan); show()
        if gemma == nil {
            Memory.cacheLimit = 64 * 1024 * 1024
            gemma = try await AnswerModels.loadContainer()
        }
        guard let gemma else { throw LibraryError.badResponse("answer model not loaded") }
        guard GPUGuard.canStart else { throw LibraryError.badResponse("answers can't run while the screen is off") }
        let names = await sources(in: scope).map(\.name)
        let planRaw = await AgentText.generate(gemma, instructions: ResearchPlanner.planInstructions, prompt: ResearchPlanner.planPrompt(question: question, notebook: title, sourceNames: names), tokens: 160, temperature: 0.2, label: "deep")
        let subs = ResearchPlanner.plan(from: planRaw, question: question)
        for s in subs { progress.note(.plan, s) }
        progress.finish(.plan); show()

        // GATHER
        progress.begin(.gather); show()
        struct Found { var hit: LibraryHit; var rerank: Double; var foundBy: [Int] }
        var found: [Found] = []
        var gaps: [String] = []
        for (i, sub) in subs.enumerated() {
            progress.note(.gather, "\(sub) …"); show()
            guard let first = try? await retrieve(question: sub, notebook: scope) else { progress.update(.gather, "\(sub): search not ready", ok: false); continue }
            var result = first
            if result.nothingRelevant || result.hits.isEmpty,
               let second = try? await correctiveRetrieve(question: sub, notebook: scope, first: first.pool), !second.nothingRelevant, !second.hits.isEmpty {
                result = second
            }
            if result.nothingRelevant || result.hits.isEmpty {
                gaps.append(sub)
                progress.update(.gather, "\(sub): nothing in this notebook", ok: false)
            } else {
                let cited = Set(result.hits.map(\.id))
                var added = 0
                for r in result.pool where cited.contains(r.hit.id) {
                    if let k = found.firstIndex(where: { $0.hit.id == r.hit.id }) {
                        found[k].rerank = max(found[k].rerank, r.rerank)
                        if !found[k].foundBy.contains(i) { found[k].foundBy.append(i) }
                    } else { found.append(Found(hit: r.hit, rerank: r.rerank, foundBy: [i])); added += 1 }
                }
                progress.update(.gather, "\(sub): \(result.hits.count) passage\(result.hits.count == 1 ? "" : "s")\(added < result.hits.count ? ", \(result.hits.count - added) already found" : "")", ok: true)
            }
            show()
            onDraft?("", found.sorted { $0.rerank > $1.rerank }.map(\.hit))
        }
        found.sort { $0.rerank > $1.rerank }
        found = Array(found.prefix(Self.deepPassageCap))
        // Retrieval finds something for nearly any question; the model says whether what it found answers THIS one.
        if let main = subs.first, !gaps.contains(main), !found.isEmpty {
            // The passages the question itself found first, then the sub-questions' best, six in all.
            let byMain = found.filter { $0.foundBy.contains(0) }, rest = found.filter { !$0.foundBy.contains(0) }
            let shown = Array((byMain + rest).prefix(6)).map(\.hit.text)
            let verdict = await AgentText.generate(gemma, instructions: ResearchBrief.boundaryInstructions, prompt: ResearchBrief.boundaryPrompt(question: question, passages: shown), tokens: 4, temperature: 0, label: "deep")
            let said = (verdict ?? "").trimmingCharacters(in: CharacterSet.alphanumerics.inverted).lowercased()
            let covered = ResearchBrief.coverage(question: question, passages: shown)
            progress.note(.gather, "does the notebook answer this? " + (said.isEmpty ? "no clear reply, going on" : said) + String(format: " · %.0f %% of the question's words are in the passages", covered * 100))
            // The model's "no" refuses only when the passages visibly lack the question's words too; a half-answered
            // comparison is written with its gap named, not refused.
            if ResearchBrief.saysNo(verdict), covered < ResearchBrief.coveredEnough { gaps.insert(main, at: 0) }
        }
        // The first sub-question is the question itself. When the notebook has nothing on it, the deep path refuses
        // as the plain path does; what the narrower sub-questions pulled in would only pad an answer about
        // something else (the plain path's boundary, kept here).
        if let main = subs.first, gaps.contains(main) {
            progress.note(.gather, "nothing in this notebook on the question itself", ok: false)
            progress.finish(.gather); progress.skip(.check); progress.skip(.write); progress.skip(.verify); progress.end(); show()
            return DeepAnswer(answer: AnswerBoundary.noAnswer(notebook: title), sources: [], subQuestions: subs, gaps: gaps, conflicts: [], check: nil, progress: progress, stopped: false)
        }
        progress.note(.gather, "\(found.count) passages kept from \(Set(found.map(\.hit.sourceId)).count) sources", ok: true)
        progress.finish(.gather); show()
        guard !found.isEmpty else {
            progress.skip(.check); progress.skip(.write); progress.skip(.verify); progress.end(); show()
            return DeepAnswer(answer: AnswerBoundary.noAnswer(notebook: title), sources: [], subQuestions: subs, gaps: gaps, conflicts: [], check: nil, progress: progress, stopped: false)
        }
        let ordered = found.map(\.hit)
        let texts = ordered.map(\.text)

        // CHECK
        progress.begin(.check); show()
        let allConflicts = ClaimCheck.conflicts(texts, sourceOf: ordered.map(\.sourceId))
        let conflicts = ClaimCheck.relevant(allConflicts, to: question, subQuestions: subs)
        if conflicts.isEmpty { progress.note(.check, allConflicts.isEmpty ? "no numbers or dates disagree" : "\(allConflicts.count) disagreement\(allConflicts.count == 1 ? "" : "s") in the passages, none about the question", ok: true) }
        for c in conflicts { progress.note(.check, "[\(c.a)] says \(c.valueA), [\(c.b)] says \(c.valueB) about \(c.about)", ok: false) }
        if !gaps.isEmpty { progress.note(.check, "not in this notebook: " + gaps.joined(separator: "; ")) }
        progress.finish(.check); show()

        // WRITE
        progress.begin(.write); show()
        let withContext = await withMeetingContext(ordered)
        let context = ResearchBrief.groupedContext(subQuestions: subs, passages: withContext.enumerated().map { (text: $0.element.text, filename: $0.element.filename, foundBy: found[$0.offset].foundBy) })
        let words = max(250, AnswerLength.current.words * 2)
        let prompt = ResearchBrief.deepPrompt(question: question, subQuestions: subs, context: context, gaps: gaps, conflicts: conflicts, maxWords: words)
        let style = recipe?.systemPrompts["complex"] ?? recipe?.systemPrompts["synthesis"] ?? Self.localInstructions
        let instructions = VoiceModifier.apply(to: AnswerBoundary.instructions(notebook: title) + "\n\n" + style + "\n\nWrite plain markdown: `###` headings, short paragraphs, citations like [2] right after the fact they support. No LaTeX, no tables.", modelId: AnswerModels.chosenId)
        let tokens = min(1_600, words * 2 + 200)
        let params = recipe?.parameters(maxTokens: tokens) ?? GenerateParameters(maxTokens: tokens, temperature: 0.3)
        let session = ChatSession(gemma, instructions: instructions, generateParameters: params)
        var draft = ""
        var info: GenerateCompletionInfo?
        let work = Task { @MainActor in
            for try await item in session.streamDetails(to: prompt) {
                switch item {
                case .chunk(let c): draft += c; onDraft?(draft, ordered)
                case .info(let i): info = i
                default: break
                }
            }
        }
        if track { trackGeneration(Task<Void, Never> { do { try await work.value } catch {} }) }
        let observer = GPUGuard.protect(work, label: "deep")
        do { try await work.value } catch {}
        NotificationCenter.default.removeObserver(observer)
        if work.isCancelled {
            progress.note(.write, "stopped"); progress.skip(.verify); progress.end(); show()
            return DeepAnswer(answer: draft, sources: ordered, subQuestions: subs, gaps: gaps, conflicts: conflicts, check: nil, progress: progress, stopped: true)
        }
        var cleaned = recipe.map { r in r.fixCitations(r.clean(draft), count: ordered.count) } ?? draft
        if info?.stopReason == .length, let r = recipe { cleaned = r.trimUnfinished(cleaned) }
        cleaned = ResearchBrief.dropUnlistedSections(cleaned, hasConflicts: !conflicts.isEmpty, hasGaps: !gaps.isEmpty)
        progress.note(.write, "\(ResearchQuality.wordCount(cleaned)) words, \(Set(CitationCheck.sentences(cleaned).flatMap { CitationCheck.citations(in: $0) }).count) passages cited", ok: true)
        progress.finish(.write); show()
        if AnswerBoundary.isRefusal(cleaned) {
            progress.skip(.verify); progress.end(); show()
            return DeepAnswer(answer: AnswerBoundary.noAnswer(notebook: title), sources: [], subQuestions: subs, gaps: gaps, conflicts: conflicts, check: nil, progress: progress, stopped: false)
        }

        // VERIFY
        progress.begin(.verify); show()
        onDraft?(cleaned, ordered)
        let critique = await AgentText.generate(gemma, instructions: CitationCheck.critiqueInstructions, prompt: CitationCheck.critiquePrompt(answer: cleaned, passages: texts), tokens: 60, temperature: 0, label: "deep")
        let report = CitationCheck.verify(cleaned, passages: texts, unsupported: CitationCheck.unsupported(from: critique))
        progress.note(.verify, report.line, ok: report.sentencesRemoved == 0 && report.citationsDropped == 0 ? true : nil)
        progress.end(); show()
        return DeepAnswer(answer: report.text.isEmpty ? cleaned : report.text, sources: ordered, subQuestions: subs, gaps: gaps, conflicts: conflicts, check: report, progress: progress, stopped: false)
    }

    /// `/deep …` and "Go deeper": the pipeline in the live area, with the step rail in `deepProgress`.
    public func askDeep(_ ask: String) async {
        let question = ask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answering, !question.isEmpty, let scope = scopeToNotebook else { return }
        beginExternalAnswer(question: question, status: "Planning the research…", notebook: scope)
        deepProgress = ResearchProgress()
        defer { endExternalAnswer() }
        let awake = KeepAwake.begin(reason: "Deep answer")
        defer { awake.end() }
        do {
            let result = try await deepAnswer(question: question, notebook: scope, track: true) { [weak self] p in
                self?.deepProgress = p
                if let line = Self.statusLine(for: p) { self?.setAnswerStatus(line) }
            } onDraft: { [weak self] text, hits in
                self?.showExternalAnswer(text: text, sources: hits, status: text.isEmpty ? "Gathering passages… \(hits.count) so far" : "Writing…")
            }
            showExternalAnswer(text: result.answer, sources: result.sources, status: result.statusLine)
            if !result.stopped, !result.sources.isEmpty { await suggestFollowUps(question: question, answer: result.answer) }
        } catch {
            if let p = deepProgress { var q = p; q.end(); deepProgress = q }
            showExternalAnswer(text: "", sources: [], status: "Could not answer: \(error.localizedDescription)")
        }
    }

    static func statusLine(for p: ResearchProgress) -> String? {
        switch p.current {
        case .plan: "Planning the research…"
        case .gather: "Gathering passages…"
        case .check: "Checking the passages against each other…"
        case .write: "Writing…"
        case .verify: "Checking every citation against its passage…"
        case nil: nil
        }
    }

    // MARK: pieces every answer uses

    /// A multi-part question ("A and B?", "compare A with B") retrieves for each part as well, so one part is never
    /// starved by the other, then the union is reranked against the whole question. Nil when the question is one
    /// thing or the reranker is not loaded.
    public func retrieveParts(question: String, notebook: String, first: Retrieval) async throws -> Retrieval? {
        let parts = ResearchPlanner.parts(of: question)
        guard parts.count >= 2, let reranker, let r = recipe else { return nil }
        let t0 = Date()
        var all = first.pool.map(\.hit)
        var seen = Set(all.map(\.id))
        var scanned = first.scanned
        for part in parts.prefix(3) {
            guard let found = try? await retrieve(question: part, notebook: notebook) else { continue }
            scanned = max(scanned, found.scanned)
            for p in found.pool where !seen.contains(p.hit.id) { all.append(p.hit); seen.insert(p.hit.id) }
        }
        guard all.count > first.pool.count else { return nil }
        let scores = try await reranker.scores(query: question, passages: all.map(\.text))
        let keep = r.retrieval.rerankKeep + min(3, parts.count)
        let top = zip(all, scores).map { Ranked(hit: $0, rerank: Double($1)) }.sorted { $0.rerank > $1.rerank }.prefix(keep)
        let (cited, nothing) = cite(Array(top), didRerank: true, question: question)
        return Retrieval(hits: cited, reranked: true, candidates: all.count, scanned: scanned, embedSeconds: first.embedSeconds,
                         seconds: first.seconds + Date().timeIntervalSince(t0), nothingRelevant: nothing, pool: Array(top))
    }

    /// Three follow-up questions the notebook could answer next, from the answer model (one short call), shown
    /// under the answer. Nothing for a refusal, and nothing if another question has taken the live area meanwhile.
    public func suggestFollowUps(question: String, answer: String) async {
        followUps = []
        guard let gemma, GPUGuard.canStart, !answer.isEmpty, !AnswerBoundary.isRefusal(answer), shownQuestion == question else { return }
        let prompt = """
            Question: \(question)
            Answer: \(String(answer.prefix(1_500)))

            Write three short follow-up questions a reader would ask next, each under 12 words and about something the answer touched. \
            Reply exactly like: {"questions": ["…", "…", "…"]}
            """
        guard let raw = await AgentText.generate(gemma, instructions: "You suggest follow-up questions. JSON only.", prompt: prompt, tokens: 90, temperature: 0.5, label: "followups"),
              shownQuestion == question,
              let obj = JSONObjects.first(in: raw), let list = obj["questions"] as? [Any] else { return }
        followUps = list.compactMap { $0 as? String }.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.count > 8 && $0.count < 120 }.prefix(3).map { $0 }
    }
}
