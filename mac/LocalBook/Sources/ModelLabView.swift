import AppKit
import LocalBookCore
import LocalBookEngines
import Observation
import SwiftUI

/// Settings › Models › Lab, shown only with Developer tools on (Settings › General). The speed test with its history,
/// and the old app's Evaluator for the Swift Mac: pick a model already on this Mac, run it through the course (speed, probes, the notebook questions of the
/// research bench), keep the run, and lay any two runs side by side. The model that answers is not changed by a run;
/// "Use this model" after a run is the one-click switch.
@MainActor @Observable
final class ModelLabModel {
    private(set) var history: [ModelLab.Run] = ModelLab.history(in: DiagnosticsFiles.folder)
    private(set) var running = false
    private(set) var progress = LibraryModel.ModelLabProgress(done: 0, total: 1, line: "")
    private(set) var last: ModelLab.Run?
    private(set) var lastReportURL: URL?
    private(set) var compareURL: URL?
    var candidateId: String = AnswerModels.chosenId
    var notebookId: String?
    var includeNotebook = true
    var fixture = ResearchBench.standard
    var fixtureName = "built-in (Harbor Insights)"
    var runA: UUID?
    var runB: UUID?
    var errorMessage: String?
    private var task: Task<Void, Never>?

    // Fast jobs
    private(set) var fastResults: [FastJobs.Result] = FastJobs.history(in: DiagnosticsFiles.folder)
    private(set) var fastRunning = false
    private(set) var fastReportURL: URL?
    var profileName: String = FastJobs.profiles[0].name
    var profile: FastJobs.MachineProfile { FastJobs.profiles.first { $0.name == profileName } ?? FastJobs.profiles[0] }
    var baseline: FastJobs.Result? { fastResults.first { $0.setup == "Answer model alone" } }
    var answerModelGB: Double { Double(AnswerModels.downloaded().first { $0.id == AnswerModels.chosenId }?.bytes ?? 0) / 1_073_741_824 }

    enum FastKind { case model, head, apple }

    func runFast(library: LibraryModel, head: Bool) { runFast(library: library, kind: head ? .head : .model) }

    func runFast(library: LibraryModel, kind: FastKind) {
        guard !running, !fastRunning else { return }
        fastRunning = true
        progress = .init(done: 0, total: 1, line: kind == .head ? "Decision head…" : "Starting…")
        let id = candidateId
        task = Task { [weak self] in
            let r: FastJobs.Result
            switch kind {
            case .head: r = await library.runDecisionHead()
            case .model where id == AppleFastJobs.modelId: r = await AppleFastJobs.run { p in self?.progress = p }
            case .model: r = await library.runFastJobs(modelId: id) { p in self?.progress = p }
            case .apple: r = await AppleFastJobs.run { p in self?.progress = p }
            }
            guard let self else { return }
            fastResults.removeAll { $0.setup == r.setup }          // one row per set-up, the latest
            fastResults.insert(r, at: 0)
            FastJobs.save(fastResults, in: DiagnosticsFiles.folder)
            writeFastReport()
            fastRunning = false
        }
    }

    func writeFastReport() {
        let url = DiagnosticsFiles.folder.appending(path: "fast-jobs-\(Int(Date().timeIntervalSince1970)).md")
        try? FastJobs.markdown(fastResults, answerModelGB: answerModelGB, profile: profile).data(using: .utf8)?.write(to: url)
        fastReportURL = url
    }

    func forgetFast(_ setup: String) {
        fastResults.removeAll { $0.setup == setup }
        FastJobs.save(fastResults, in: DiagnosticsFiles.folder)
    }

    func openFixture(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            fixture = try ResearchBench.Fixture.load(try Data(contentsOf: url))
            fixtureName = url.lastPathComponent
        } catch { errorMessage = error.localizedDescription }
    }

    func pickNotebook(_ library: LibraryModel) {
        if notebookId == nil || !library.notebooks.contains(where: { $0.id == notebookId }) {
            notebookId = library.notebooks.first { $0.title.caseInsensitiveCompare(fixture.notebookTitle) == .orderedSame }?.id ?? library.scopeToNotebook
        }
    }

    func run(library: LibraryModel) {
        guard !running else { return }
        running = true; last = nil; lastReportURL = nil
        progress = .init(done: 0, total: 1, line: "Starting…")
        let id = candidateId
        let notebook = includeNotebook ? notebookId : nil
        let fixture = includeNotebook ? fixture : nil
        task = Task { [weak self] in
            let run: ModelLab.Run
            if id == AppleFastJobs.modelId {
                run = await AppleFastJobs.runCourse(library: library, fixture: fixture, notebook: notebook) { p in self?.progress = p }
            } else {
                run = await library.runModelLab(modelId: id, fixture: fixture, notebook: notebook) { p in self?.progress = p }
            }
            guard let self else { return }
            last = run
            history.insert(run, at: 0)
            ModelLab.save(history, in: DiagnosticsFiles.folder)
            let url = DiagnosticsFiles.folder.appending(path: "model-lab-\(Int(run.date.timeIntervalSince1970))-\(run.model).md")
            try? ModelLab.markdown(run).data(using: .utf8)?.write(to: url)
            lastReportURL = url
            if runA == nil { runA = history.dropFirst().first?.id }
            runB = run.id
            running = false
        }
    }

    func stop() { task?.cancel() }

    func forget(_ ids: Set<UUID>) {
        history.removeAll { ids.contains($0.id) }
        ModelLab.save(history, in: DiagnosticsFiles.folder)
        if let a = runA, ids.contains(a) { runA = nil }
        if let b = runB, ids.contains(b) { runB = nil }
    }

    func run(_ id: UUID?) -> ModelLab.Run? { id.flatMap { x in history.first { $0.id == x } } }

    func writeComparison() {
        guard let a = run(runA), let b = run(runB) else { return }
        let url = DiagnosticsFiles.folder.appending(path: "model-lab-compare-\(Int(Date().timeIntervalSince1970)).md")
        try? ModelLab.markdown(comparing: a, with: b).data(using: .utf8)?.write(to: url)
        compareURL = url
        NSWorkspace.shared.open(url)
    }
}

struct ModelLabView: View {
    @Environment(AppModel.self) private var model
    @Bindable var lab: ModelLabModel
    let studio: LLMStudioModel
    @State private var selection: Set<UUID> = []
    @State private var benchSelection: Set<UUID> = []
    @State private var importing = false

    private var library: LibraryModel { model.library }

    var body: some View {
        Form {
            speedSection
            setup
            if lab.running || lab.fastRunning { progressSection }
            if let r = lab.last { resultSection(r) }
            historySection
            compareSection
            fastSection
            if !lab.fastResults.isEmpty { fastResultsSection }
        }
        .formStyle(.grouped)
        .onAppear { lab.pickNotebook(library); if !candidates.contains(lab.candidateId) { lab.candidateId = AnswerModels.chosenId } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result { lab.openFixture(url) }
        }
        .alert("Model lab", isPresented: Binding(get: { lab.errorMessage != nil }, set: { if !$0 { lab.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(lab.errorMessage ?? "") }
    }

    // MARK: speed test

    /// The speed test alone (the course runs it too): a 500-token prompt and a 160-token answer on the model answering now,
    /// kept so models can be compared across runs.
    private var speedSection: some View {
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Speed test on \(AnswerModels.shortName(studio.chosenId))")
                    Text("A 500-token prompt and a 160-token answer; first word, words per second and memory are kept.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                if studio.benchRunning { ProgressView().controlSize(.small) }
                Button("Run") { Task { await studio.bench(library: library) } }
                    .disabled(studio.benchRunning || library.answerModelState != .ready || library.answering || lab.running || lab.fastRunning)
            }
            if library.answerModelState != .ready { Text("The answer model is not loaded yet.").font(.footnote).foregroundStyle(.secondary) }
            if let p = studio.benchProblem { Text(p).font(.footnote).foregroundStyle(.orange) }
            if studio.history.isEmpty {
                Text("No runs yet.").font(.callout).foregroundStyle(.secondary)
            } else {
                Table(studio.history, selection: $benchSelection) {
                    TableColumn("Model") { Text($0.model).lineLimit(1) }.width(min: 140)
                    TableColumn("When") { Text($0.date.formatted(date: .abbreviated, time: .shortened)) }.width(min: 110)
                    TableColumn("First word") { Text(seconds($0.firstWordSeconds)) }.width(70)
                    TableColumn("Tokens/s") { Text(number($0.tokensPerSecond, 1)) }.width(70)
                    TableColumn("Peak memory") { Text("\(Int($0.peakFootprintMB)) MB") }.width(90)
                }
                .frame(height: min(220, 28 + CGFloat(studio.history.count) * 24))
                .contextMenu(forSelectionType: UUID.self) { ids in
                    Button("Remove", role: .destructive) { studio.forget(ids) }
                }
            }
        } header: { Text("Speed test") }
    }

    private func seconds(_ v: Double) -> String { v.isNaN ? "–" : v.formatted(.number.precision(.fractionLength(2))) + " s" }
    private func number(_ v: Double, _ digits: Int) -> String { v.isNaN ? "–" : v.formatted(.number.precision(.fractionLength(digits))) }

    // MARK: setup

    /// Models on this Mac, the one answering first even when its files are not where the Locker looks.
    private var candidates: [String] {
        var ids = studio.downloaded.map(\.id)
        if !ids.contains(AnswerModels.chosenId) { ids.insert(AnswerModels.chosenId, at: 0) }
        if AppleFastJobs.unavailable == nil { ids.append(AppleFastJobs.modelId) }
        return ids
    }

    /// The short name the lab shows for a candidate: a Hugging Face id's, or Apple's model.
    private func labName(_ id: String) -> String { id == AppleFastJobs.modelId ? AppleFastJobs.setup : AnswerModels.shortName(id) }
    private func labFamily(_ id: String) -> String { id == AppleFastJobs.modelId ? AppleFastJobs.family : ModelLab.family(of: id) }

    private var setup: some View {
        Section {
            Picker("Model under test", selection: $lab.candidateId) {
                ForEach(candidates, id: \.self) { id in
                    Text("\(labName(id)) · \(labFamily(id))\(id == AnswerModels.chosenId ? " · answering now" : id == AppleFastJobs.modelId ? " · on this Mac, nothing to load" : "")").tag(id)
                }
            }
            Toggle("Ask the notebook questions too", isOn: $lab.includeNotebook)
            if lab.includeNotebook {
                Picker("Notebook", selection: $lab.notebookId) {
                    Text("Choose…").tag(String?.none)
                    ForEach(library.notebooks) { nb in Text(nb.title).tag(Optional(nb.id)) }
                }
                LabeledContent("Questions", value: "\(lab.fixture.questions.count) · \(lab.fixtureName)")
            }
            HStack {
                Button("Open a question file…") { importing = true }
                Spacer()
                if lab.running {
                    Button("Stop", role: .destructive) { lab.stop() }
                } else {
                    Button("Run the course") { lab.run(library: library) }
                        .buttonStyle(.borderedProminent)
                        .disabled(!canRun || lab.fastRunning)
                }
            }
            if library.answerModelState != .ready, !lab.running { Text("The answer model is still loading; the lab waits for it.").font(.footnote).foregroundStyle(.secondary) }
        } header: { Text("Model lab") } footer: {
            Text("Only models already on this Mac are listed (download in Browse). The model under test takes the answer model's place for the length of the run, then the chosen model is loaded back: nothing you chose changes. The course: a speed test, \(ModelLab.probes.count) rule-graded probes (instructions, JSON, a three-bullet summary, a needle in prose, the notebook boundary) and the research bench's questions through the real answer path. Every model is named with its family and maker.")
        }
    }

    private var canRun: Bool {
        library.answerModelState == .ready && !library.answering && (!lab.includeNotebook || (lab.notebookId != nil && library.notebooks.contains { $0.id == lab.notebookId }))
    }

    private var progressSection: some View {
        Section {
            ProgressView(value: Double(lab.progress.done), total: Double(max(1, lab.progress.total))) {
                Text(lab.progress.line.isEmpty ? "Working…" : lab.progress.line).lineLimit(1)
            }
            Text("Questions asked in the Ask bar during a run go to the model under test.").font(.footnote).foregroundStyle(.secondary)
        } header: { Text(lab.fastRunning ? "Running fast jobs" : "Running · \(labName(lab.candidateId))") }
    }

    // MARK: one run

    private func resultSection(_ r: ModelLab.Run) -> some View {
        Section {
            ForEach(ModelLab.Category.allCases, id: \.self) { c in
                LabeledContent(c.title) {
                    if let s = r.score(c) { scoreText(s) } else { Text("not run").foregroundStyle(.secondary) }
                }
            }
            if let s = r.speed {
                LabeledContent("Speed", value: "first word \(sec(s.firstWordSeconds)) · \(num(s.tokensPerSecond, 1)) tok/s · peak \(Int(s.peakFootprintMB)) MB")
            }
            if let spa = r.secondsPerAnswer { LabeledContent("Seconds per notebook answer", value: sec(spa)) }
            if r.hallucinations > 0 { Text("Answered outside the notebook \(r.hallucinations) time\(r.hallucinations == 1 ? "" : "s").").foregroundStyle(.red) }
            ForEach(r.problems, id: \.self) { Text($0).font(.footnote).foregroundStyle(.orange) }
            HStack {
                if let url = lab.lastReportURL {
                    Button("Open report") { NSWorkspace.shared.open(url) }
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }
                Spacer()
                if r.modelId != AnswerModels.chosenId, r.modelId != AppleFastJobs.modelId, r.problems.isEmpty || r.speed != nil {
                    Button("Use this model") { Task { await studio.choose(r.modelId, library: library) } }
                }
            }
        } header: {
            HStack {
                Text("\(r.model) · \(r.family)")
                Spacer()
                Text("\(Int(r.overall.rounded()))% · \(r.grade)").monospacedDigit().foregroundStyle(r.overall >= 80 ? .green : r.overall >= 60 ? .orange : .red)
            }
        } footer: {
            Text("Weights: " + ModelLab.Category.allCases.map { "\($0.title) \(Int($0.weight))" }.joined(separator: ", ") + ". Speed is reported, not scored. \(Int(r.durationSeconds)) s in all.")
        }
    }

    // MARK: history and compare

    private var historySection: some View {
        Section {
            if lab.history.isEmpty {
                Text("No runs yet.").foregroundStyle(.secondary)
            } else {
                Table(lab.history, selection: $selection) {
                    TableColumn("Model") { Text("\($0.model)").lineLimit(1).help($0.family) }.width(min: 160)
                    TableColumn("When") { Text($0.date.formatted(date: .abbreviated, time: .shortened)) }.width(min: 110)
                    TableColumn("Overall") { r in Text("\(Int(r.overall.rounded()))% \(r.grade)") }.width(70)
                    TableColumn("Answers") { r in Text(r.score(.answers).map { "\(Int($0.rounded()))%" } ?? "–") }.width(60)
                    TableColumn("Tok/s") { r in Text(r.speed.map { num($0.tokensPerSecond, 1) } ?? "–") }.width(50)
                    TableColumn("Notebook") { Text($0.notebookTitle).lineLimit(1) }.width(min: 90)
                }
                .frame(minHeight: 120, maxHeight: 200)
                .contextMenu(forSelectionType: UUID.self) { ids in
                    Button("Compare as A") { lab.runA = ids.first }
                    Button("Compare as B") { lab.runB = ids.first }
                    Button("Remove", role: .destructive) { lab.forget(ids) }
                }
            }
        } header: { Text("Runs on this Mac") } footer: {
            Text("Right-click a run to make it side A or B, or to remove it. Reports are Markdown files in the Diagnostics folder.")
        }
    }

    @ViewBuilder private var compareSection: some View {
        if lab.history.count >= 2 {
            Section {
                Picker("A", selection: $lab.runA) {
                    Text("Choose…").tag(UUID?.none)
                    ForEach(lab.history) { r in Text(runLabel(r)).tag(Optional(r.id)) }
                }
                Picker("B", selection: $lab.runB) {
                    Text("Choose…").tag(UUID?.none)
                    ForEach(lab.history) { r in Text(runLabel(r)).tag(Optional(r.id)) }
                }
                if let a = lab.run(lab.runA), let b = lab.run(lab.runB), a.id != b.id {
                    if let c = ModelLab.caveat(a, b) { Label(c, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout) }
                    compareTable(a, b)
                    HStack {
                        Button("Open the comparison") { lab.writeComparison() }
                        Spacer()
                        Text(verdict(a, b)).font(.callout).foregroundStyle(.secondary)
                    }
                }
            } header: { Text("Compare two runs") } footer: {
                Text("B against A: green where B is better, red where A is. The comparison file puts every answer side by side, question by question.")
            }
        }
    }

    private func compareTable(_ a: ModelLab.Run, _ b: ModelLab.Run) -> some View {
        let deltas = ModelLab.compare(a, b)
        return VStack(spacing: 4) {
            HStack {
                Text("").frame(maxWidth: .infinity, alignment: .leading)
                Text("A · \(a.model)").frame(width: 140, alignment: .trailing).lineLimit(1)
                Text("B · \(b.model)").frame(width: 140, alignment: .trailing).lineLimit(1)
                Text("B − A").frame(width: 90, alignment: .trailing)
            }
            .font(.caption).foregroundStyle(.secondary)
            ForEach(deltas) { d in
                HStack {
                    Text(d.name).frame(maxWidth: .infinity, alignment: .leading)
                    Text(d.a.map { cell($0, d.unit) } ?? "–").frame(width: 140, alignment: .trailing)
                    Text(d.b.map { cell($0, d.unit) } ?? "–").frame(width: 140, alignment: .trailing)
                    Text(d.delta.map { ($0 >= 0 ? "+" : "") + cell($0, d.unit) } ?? "–")
                        .frame(width: 90, alignment: .trailing)
                        .foregroundStyle(d.leans > 0 ? Color.green : d.leans < 0 ? Color.red : Color.secondary)
                }
                .font(.callout).monospacedDigit()
            }
        }
    }

    // MARK: fast jobs (System 1)

    private var fastSection: some View {
        Section {
            Picker("Judge on", selection: $lab.profileName) {
                ForEach(FastJobs.profiles) { p in Text(p.name).tag(p.name) }
            }
            HStack {
                Button("Run fast jobs on \(labName(lab.candidateId))") { lab.runFast(library: library, head: false) }
                    .disabled(!canRun || lab.fastRunning || lab.running)
                Button("Run the decision head") { lab.runFast(library: library, head: true) }
                    .disabled(lab.fastRunning || lab.running || library.searchState != .ready)
                Spacer()
                if lab.fastRunning { Button("Stop", role: .destructive) { lab.stop() } }
            }
            if let why = AppleFastJobs.unavailable {
                Label(why, systemImage: "apple.intelligence").font(.caption).foregroundStyle(.orange)
            } else {
                Label("Apple Intelligence is on: pick “Apple Foundation Model” under Model under test to run the course or the fast jobs on it, beside the answer model, nothing to download.", systemImage: "apple.intelligence")
                    .font(.caption).foregroundStyle(.secondary)
            }
        } header: { Text("Fast jobs · is a System 1 worth it?") } footer: {
            Text("The old app gave Phi-4-mini the small jobs: which action a line means (\(FastJobs.heldOut.count) held-out lines over \(FastJobs.routes.count) actions), three follow-up questions (\(FastJobs.followUpCases.count) cases) and a rewritten search query (\(FastJobs.rewriteCases.count) cases). Run the answer model alone first (the model marked “answering now”), then any other model on this Mac, then Apple's on-device model (the set-up Patrick leans to: it runs in the system's own memory while the answer model answers, so the small jobs can start as soon as retrieval is done), then the decision head: a prototype per action in the search embedder's vector space, trained on \(FastJobs.seeds.count) seed lines, nothing loaded. Times are measured here and projected onto the Mac chosen above by memory bandwidth; a projection, not a measurement. The bar, fixed before any result: \(FastJobs.bar)")
        }
    }

    private var fastResultsSection: some View {
        Section {
            ForEach(lab.fastResults) { r in fastRow(r) }
            HStack {
                if let url = lab.fastReportURL { Button("Open report") { NSWorkspace.shared.open(url) } }
                Button("Write report") { lab.writeFastReport() }
                Spacer()
                if lab.baseline == nil { Text("Run the answer model alone first: everything is judged against it.").font(.footnote).foregroundStyle(.orange) }
            }
        } header: { Text("Fast jobs · results, projected onto \(lab.profile.name)") } footer: {
            Text("Right-click a row to remove it. One row per set-up: a new run replaces the old.")
        }
    }

    private func fastRow(_ r: FastJobs.Result) -> some View {
        let p = r.projected(lab.profile)
        let together = r.setup == "Answer model alone" ? lab.answerModelGB : lab.answerModelGB + r.modelGB
        let verdict: FastJobs.Verdict? = (r.setup != "Answer model alone" && lab.baseline != nil) ? FastJobs.verdict(r, against: lab.baseline!, answerModelGB: lab.answerModelGB, profile: lab.profile) : nil
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(r.setup).font(.body)
                Text("· \(r.family)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let v = verdict {
                    Label(v.passes ? "Passes the bar" : "Below the bar", systemImage: v.passes ? "checkmark.seal.fill" : "xmark.seal")
                        .foregroundStyle(v.passes ? Color.green : Color.orange).font(.callout)
                } else if r.setup == "Answer model alone" {
                    Text("the baseline").font(.callout).foregroundStyle(.secondary)
                }
            }
            Text(fastLine(r, p, together)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            if let v = verdict { ForEach(v.lines, id: \.self) { Text($0).font(.caption2).foregroundStyle($0.hasPrefix("✓") ? Color.secondary : Color.orange) } }
            ForEach(r.problems.prefix(2), id: \.self) { Text($0).font(.caption2).foregroundStyle(.orange) }
        }
        .contextMenu { Button("Remove", role: .destructive) { lab.forgetFast(r.setup) } }
    }

    private func fastLine(_ r: FastJobs.Result, _ p: (routing: Double, followUps: Double?, rewrites: Double?), _ together: Double) -> String {
        var parts = ["routing \(Int((100 * r.routingAccuracy).rounded()))% (\(r.routingCorrect)/\(r.routingTotal)\(r.routingUnsure > 0 ? ", \(r.routingUnsure) unsure" : "")) in \(num(p.routing, 2)) s"]
        if let f = r.followUps, let fs = p.followUps { parts.append("follow-ups \(Int((100 * f).rounded()))% in \(num(fs, 1)) s") }
        if let w = r.rewrites, let ws = p.rewrites { parts.append("rewrites \(Int((100 * w).rounded()))% in \(num(ws, 1)) s") }
        parts.append("\(num(together, 1)) GB loaded: \(FastJobs.fit(modelsGB: together, on: lab.profile))")
        return parts.joined(separator: " · ")
    }

    private func verdict(_ a: ModelLab.Run, _ b: ModelLab.Run) -> String {
        let d = b.overall - a.overall
        if abs(d) < 1 { return "A tie on quality." }
        return d > 0 ? "B is ahead by \(Int(d.rounded())) points." : "A is ahead by \(Int((-d).rounded())) points."
    }

    private func runLabel(_ r: ModelLab.Run) -> String {
        "\(r.model) · \(r.date.formatted(date: .abbreviated, time: .shortened)) · \(Int(r.overall.rounded()))%"
    }

    private func scoreText(_ s: Double) -> some View {
        Text("\(Int(s.rounded()))%").monospacedDigit().foregroundStyle(s >= 80 ? Color.green : s >= 60 ? Color.orange : Color.red)
    }

    private func cell(_ v: Double, _ unit: String) -> String {
        let digits = unit == "MB" ? 0 : 1
        return num(v, digits) + (unit.isEmpty ? "" : " " + unit)
    }
    private func sec(_ v: Double) -> String { v.isNaN ? "–" : v.formatted(.number.precision(.fractionLength(1))) + " s" }
    private func num(_ v: Double, _ digits: Int) -> String { v.isNaN ? "–" : v.formatted(.number.precision(.fractionLength(digits))) }
}
