import Foundation
import LocalBookCore
import Observation

/// `@research`: the five-step pipeline (`ResearchPipeline`) on the web. PLAN sub-questions with the answer model;
/// GATHER by searching the sites that fit for the topic and each sub-question, the results streaming into the job as
/// they land; for a deep research, READ the top pages (a few at a time), grade each (a deterministic quality score plus
/// one short model grade with the facts it adds), CHECK the pages against each other for numbers that disagree, WRITE a
/// cited brief that streams in, VERIFY its citations. Results go to the notebook's Collector queue, the brief stays
/// with the job (and can be kept as a note or a source). A job can be asked about by id (the local API's
/// `start_research` / `get_job`).
@MainActor @Observable
public final class ResearchEngine {
    public private(set) var jobs: [ResearchJob] = ResearchStore.load()
    public private(set) var running: String?
    private weak var library: LibraryModel?

    public init() {}

    public func job(_ id: String) -> ResearchJob? { jobs.first { $0.id == id } }
    public func jobs(for notebook: String) -> [ResearchJob] { jobs.filter { $0.notebookId == notebook }.sorted { $0.created > $1.created } }

    /// Queues a job and runs it when nothing else is running. Returns the job id at once.
    @discardableResult
    public func start(topic: String, notebook: String, mode: ResearchJob.Mode, site: SiteSearch.Site? = nil, library: LibraryModel) -> String {
        self.library = library
        let job = ResearchJob(topic: topic.trimmingCharacters(in: .whitespacesAndNewlines), notebookId: notebook, mode: mode, site: site?.rawValue)
        jobs.append(job); jobs = Array(jobs.suffix(200)); ResearchStore.save(jobs)
        Task { await runNext() }
        return job.id
    }

    public func delete(_ id: String) { jobs.removeAll { $0.id == id && $0.status != .running }; ResearchStore.save(jobs) }

    /// Keeps a job's brief as a note of its notebook, or as a source (so Ask can cite it). Returns a problem line.
    public func keepBrief(_ id: String, asSource: Bool, library: LibraryModel) async -> String? {
        guard let j = job(id), let brief = j.brief, !brief.isEmpty else { return "There is no brief to keep." }
        let title = "Research: \(j.topic)"
        let body = brief + "\n\n---\nSources:\n" + j.results.enumerated().map { "[\($0.offset + 1)] \($0.element.title) — \($0.element.url)" }.joined(separator: "\n")
        do {
            if asSource { _ = try await library.ingestText(body, title: title, format: "research", notebook: j.notebookId, url: nil, enrich: false) }
            else { try await library.addNote(notebook: j.notebookId, title: title, text: body, kind: "research") }
        } catch { return error.localizedDescription }
        set(id) { $0.briefSavedAs = asSource ? "source" : "note" }
        EventLog.record("research_kept", notebook: j.notebookId, title: title, detail: asSource ? "as a source" : "as a note")
        return nil
    }

    private func set(_ id: String, save: Bool = true, _ change: (inout ResearchJob) -> Void) {
        guard let i = jobs.firstIndex(where: { $0.id == id }) else { return }
        change(&jobs[i])
        if save { ResearchStore.save(jobs) }
    }

    private func runNext() async {
        guard running == nil, let library, let next = jobs.first(where: { $0.status == .queued }) else { return }
        running = next.id
        set(next.id) { $0.status = .running; $0.progress = "Planning…" }
        await run(next, library: library)
        running = nil
        await runNext()
    }

    // MARK: the pipeline

    private func run(_ job: ResearchJob, library: LibraryModel) async {
        var progress = ResearchProgress()
        func show(_ line: String? = nil, save: Bool = false) {
            set(job.id, save: save) { $0.steps = progress; if let line { $0.progress = line } }
        }
        let awake = KeepAwake.begin(reason: "Research")
        defer { awake.end() }
        let words = ResearchQuality.topicWords(job.topic)
        var problems: [String] = []
        let gemma = GPUGuard.canStart ? await AgentText.model(library) : nil

        // PLAN
        progress.begin(.plan); show("Planning sub-questions…")
        let names = await library.sources(in: job.notebookId).map(\.name)
        let notebookTitle = library.notebooks.first { $0.id == job.notebookId }?.title
        var planRaw: String?
        if let gemma {
            planRaw = await AgentText.generate(gemma, instructions: ResearchPlanner.planInstructions, prompt: ResearchPlanner.planPrompt(question: job.topic, notebook: notebookTitle, sourceNames: names, web: true), tokens: 180, temperature: 0.2, label: "research")
        } else { progress.note(.plan, "answer model not loaded: rule-based plan") }
        let subs = ResearchPlanner.plan(from: planRaw, question: job.topic)
        for s in subs { progress.note(.plan, s) }
        progress.finish(.plan); set(job.id, save: false) { $0.subQuestions = subs }; show()

        // GATHER: the topic on the sites that fit, then each sub-question on the same sites, streaming into the list.
        progress.begin(.gather); show("Searching…")
        let existing = await CollectorEngine.existingURLs(notebook: job.notebookId, library: library)
        var results: [ResearchJob.Result] = []
        var seen = Set<String>()
        func add(_ batch: [SiteSearch.Result]) -> Int {
            var n = 0
            for r in batch {
                let key = CollectorEngine.normalized(r.url)
                guard !existing.contains(key), seen.insert(key).inserted else { continue }
                results.append(.init(title: r.title, url: r.url, snippet: r.snippet, site: r.site.label, published: r.published)); n += 1
            }
            return n
        }
        var sites: [SiteSearch.Site]
        if job.mode == .site, let raw = job.site, let site = SiteSearch.Site(rawValue: raw) {
            sites = [site]
            progress.note(.gather, "\(job.topic) on \(site.label)…")
            let (batches, p) = await SiteSearchClient.searchAll([site], query: job.topic, max: 12)
            problems += p
            let n = add(batches.flatMap { $0 })
            progress.update(.gather, "\(job.topic) on \(site.label): \(n) found", ok: n > 0 ? true : nil)
        } else {
            progress.note(.gather, "choosing sites for the topic…")
            let d = await library.discoverSources(intent: job.topic, notebook: job.notebookId)
            problems += d.problems
            sites = d.plan.sites.isEmpty ? [.wikipedia, .hackerNews] : d.plan.sites
            let n = add(d.results)
            progress.update(.gather, "\(job.topic) on \(sites.map(\.label).joined(separator: ", ")): \(n) found", ok: n > 0 ? true : nil)
        }
        set(job.id, save: false) { $0.results = results; $0.problems = problems }; show("\(results.count) found so far…")
        for sub in subs.dropFirst().prefix(3) {
            progress.note(.gather, "\(sub) …"); show()
            let (batches, p) = await SiteSearchClient.searchAll(Array(sites.prefix(3)), query: sub, max: 6)
            problems += p
            let n = add(batches.flatMap { $0 })
            progress.update(.gather, "\(sub): \(n) new", ok: n > 0 ? true : nil)
            set(job.id, save: false) { $0.results = results; $0.problems = problems }; show("\(results.count) found so far…")
        }
        if results.isEmpty {
            progress.finish(.gather); progress.skip(.check); progress.skip(.write); progress.skip(.verify); progress.end()
            set(job.id) { $0.steps = progress; $0.results = []; $0.problems = problems; $0.status = problems.isEmpty ? .done : .failed; $0.finished = Date()
                $0.progress = problems.first ?? "Nothing new found (the notebook may already have these pages)" }
            EventLog.record("research_done", notebook: job.notebookId, title: job.topic, detail: "nothing found")
            return
        }

        guard job.mode == .deep else {
            progress.note(.gather, "\(results.count) pages found", ok: true)
            progress.finish(.gather); progress.skip(.check, "a web search lists; a deep research reads and checks"); progress.skip(.write); progress.skip(.verify); progress.end()
            finish(job, results: results, problems: problems, progress: progress)
            return
        }

        // READ (deep): the top pages, a few at a time, then one short grade each.
        let toRead = Array(results.prefix(ResearchQuality.readCap))
        progress.note(.gather, "reading 0 of \(toRead.count) pages…"); show("Reading pages…")
        var pages: [(result: ResearchJob.Result, text: String)] = []
        var readCount = 0
        for chunk in stride(from: 0, to: toRead.count, by: ResearchQuality.concurrentReads) {
            let slice = Array(toRead[chunk..<min(chunk + ResearchQuality.concurrentReads, toRead.count)])
            let fetched: [(Int, WebFetched?)] = await withTaskGroup(of: (Int, WebFetched?).self) { group in
                for (i, r) in slice.enumerated() {
                    group.addTask { guard let url = URL(string: r.url) else { return (i, nil) }; return (i, try? await WebExtract.fetch(url)) }
                }
                var out: [(Int, WebFetched?)] = []
                for await item in group { out.append(item) }
                return out.sorted { $0.0 < $1.0 }
            }
            for (i, page) in fetched {
                readCount += 1
                var r = slice[i]
                guard case .text(let title, let text, _, _, let date)? = page, !text.isEmpty else {
                    progress.update(.gather, "reading \(readCount) of \(toRead.count) pages… (\(URL(string: r.url)?.host() ?? "one") would not read)"); show()
                    continue
                }
                r.wordCount = ResearchQuality.wordCount(text)
                let links = text.components(separatedBy: "http").count - 1
                let age: Int? = (date ?? r.published).flatMap(FeedParser.date).map { Int(Date().timeIntervalSince($0) / 86_400) }
                r.quality = ResearchQuality.score(wordCount: r.wordCount, outboundLinks: links, ageDays: age, topicHits: ResearchQuality.hits(text, words: words), topicWords: words.count)
                if r.title.isEmpty { r.title = title }
                pages.append((r, text))
                progress.update(.gather, "reading \(readCount) of \(toRead.count) pages…"); show()
            }
        }
        // Grade: thin pages go; the rest get the model's fit and facts, and the list reorders live.
        pages.removeAll { $0.result.wordCount < ResearchQuality.minWordCount / 3 }
        for (i, page) in pages.enumerated() {
            var r = page.result
            if let gemma {
                show("Grading \(i + 1) of \(pages.count): \(r.title.prefix(50))…")
                let raw = await AgentText.generate(gemma, instructions: ResearchBrief.gradeInstructions, prompt: ResearchBrief.gradePrompt(topic: job.topic, subQuestions: subs, title: r.title, text: page.text), tokens: 240, temperature: 0.1, label: "research")
                if let g = ResearchBrief.grade(from: raw) {
                    r.fit = g.fit; r.facts = g.facts; r.answers = g.answers.filter { $0 >= 1 && $0 <= subs.count }
                    r.summary = g.facts.joined(separator: " · ")
                }
            }
            pages[i].result = r
            let graded = pages.map(\.result).sorted { $0.combined > $1.combined }
            let rest = results.filter { res in !pages.contains { $0.result.url == res.url } && !toRead.contains { $0.url == res.url } }
            set(job.id, save: false) { $0.results = graded + rest }
        }
        pages.sort { $0.result.combined > $1.result.combined }
        let keep = pages.filter { $0.result.combined >= 0.4 || ($0.result.fit ?? 0) >= 0.6 }.prefix(ResearchQuality.readCap).map { $0 }
        progress.note(.gather, "\(keep.count) of \(pages.count) pages worth keeping", ok: keep.isEmpty ? false : true)
        progress.finish(.gather); show()
        guard !keep.isEmpty else {
            progress.skip(.check); progress.skip(.write); progress.skip(.verify); progress.end()
            let unread = results.filter { res in !toRead.contains { $0.url == res.url } }
            finish(job, results: unread, problems: problems + ["The pages read were too thin or off-topic to keep"], progress: progress)
            return
        }
        let kept = keep.map(\.result)

        // CHECK: numbers that disagree across pages, and sub-questions no page answered.
        progress.begin(.check); show("Cross-checking \(kept.count) pages…")
        let conflicts = ClaimCheck.conflicts(keep.map { String($0.text.prefix(8_000)) }, sourceOf: keep.map { URL(string: $0.result.url)?.host() ?? $0.result.url })
        if conflicts.isEmpty { progress.note(.check, "no numbers or dates disagree across the pages", ok: true) }
        for c in conflicts { progress.note(.check, "[\(c.a)] says \(c.valueA), [\(c.b)] says \(c.valueB) about \(c.about)", ok: false) }
        let answered = Set(kept.flatMap { $0.answers ?? [] })
        let unanswered = subs.enumerated().filter { !answered.contains($0.offset + 1) && kept.contains { $0.fit != nil } }.map(\.element)
        if !unanswered.isEmpty { progress.note(.check, "no page answers: " + unanswered.joined(separator: "; ")) }
        progress.finish(.check); set(job.id, save: false) { $0.conflicts = conflicts }; show()

        // WRITE: the brief, streaming into the job.
        var brief: String?
        if let gemma {
            progress.begin(.write); show("Writing the brief…")
            let prompt = ResearchBrief.webBriefPrompt(topic: job.topic, subQuestions: subs, pages: kept.map { ($0.title, $0.site, $0.facts ?? [], $0.summary.isEmpty ? $0.snippet : $0.summary) }, conflicts: conflicts, unanswered: unanswered)
            brief = await AgentText.generate(gemma, instructions: ResearchBrief.briefInstructions, prompt: prompt, tokens: 900, temperature: 0.3, label: "research") { [weak self] text in
                self?.set(job.id, save: false) { $0.brief = text }
            }
            if let b = brief { progress.note(.write, "\(ResearchQuality.wordCount(b)) words", ok: true); progress.finish(.write) }
            else { progress.note(.write, "stopped before the brief was written", ok: false); progress.finish(.write) }
        } else { progress.skip(.write, "the answer model is not loaded, so no brief") }
        show()

        // VERIFY: every citation against the page it names.
        if var b = brief, let gemma {
            progress.begin(.verify); show("Checking the brief's citations…")
            let evidence = keep.map { ($0.result.facts ?? []).joined(separator: ". ") + "\n" + String($0.text.prefix(2_500)) }
            let critique = await AgentText.generate(gemma, instructions: CitationCheck.critiqueInstructions, prompt: CitationCheck.critiquePrompt(answer: b, passages: evidence.map { String($0.prefix(900)) }), tokens: 60, temperature: 0, label: "research")
            let report = CitationCheck.verify(b, passages: evidence, unsupported: CitationCheck.unsupported(from: critique))
            if !report.text.isEmpty { b = report.text }
            progress.note(.verify, report.line, ok: report.sentencesRemoved == 0 && report.citationsDropped == 0 ? true : nil)
            progress.finish(.verify)
            brief = b
        } else { progress.skip(.verify) }
        progress.end()
        set(job.id, save: false) { $0.brief = brief; $0.conflicts = conflicts }
        finish(job, results: kept, problems: problems, progress: progress)
    }

    private func finish(_ job: ResearchJob, results: [ResearchJob.Result], problems: [String], progress: ResearchProgress) {
        let queued = Agents.collector.enqueue(results, topic: job.topic, notebook: job.notebookId)
        set(job.id) { j in
            j.steps = progress; j.results = results; j.problems = problems; j.finished = Date(); j.queuedToCollector = queued
            j.status = results.isEmpty && !problems.isEmpty ? .failed : .done
            var line = results.isEmpty ? (problems.first ?? "Nothing found") : "\(results.count) result\(results.count == 1 ? "" : "s"), \(queued) queued for approval"
            if j.brief != nil { line += " · brief written" }
            else if job.mode != .deep, !results.isEmpty { line += " · a web search lists pages; Deep research also reads, checks and writes a brief" }
            line += " · \(Int(progress.seconds)) s"
            j.progress = line
        }
        EventLog.record("research_done", notebook: job.notebookId, title: job.topic, detail: "\(results.count) results\(job.mode == .deep ? ", brief" : "")")
    }
}
