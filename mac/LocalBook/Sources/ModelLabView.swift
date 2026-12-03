import AppKit
import LocalBookCore
import LocalBookEngines
import Observation
import SwiftUI

/// Settings › Models › Lab, shown only with developer tools on (Settings › Diagnostics). The old app's Evaluator for the
/// Swift Mac: pick a model already on this Mac, run it through the course (speed, probes, the notebook questions of the
/// research bench), keep the run, and lay any two runs side by side. The model that answers is not changed by a run;
/// "Use this model" after a run is the one-click switch.
@MainActor @Observable
final class ModelLabModel {
    private(set) var history: [ModelLab.Run] = ModelLab.history(in: ParityDiagnostics.folder)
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
            let run = await library.runModelLab(modelId: id, fixture: fixture, notebook: notebook) { p in self?.progress = p }
            guard let self else { return }
            last = run
            history.insert(run, at: 0)
            ModelLab.save(history, in: ParityDiagnostics.folder)
            let url = ParityDiagnostics.folder.appending(path: "model-lab-\(Int(run.date.timeIntervalSince1970))-\(run.model).md")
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
        ModelLab.save(history, in: ParityDiagnostics.folder)
        if let a = runA, ids.contains(a) { runA = nil }
        if let b = runB, ids.contains(b) { runB = nil }
    }

    func run(_ id: UUID?) -> ModelLab.Run? { id.flatMap { x in history.first { $0.id == x } } }

    func writeComparison() {
        guard let a = run(runA), let b = run(runB) else { return }
        let url = ParityDiagnostics.folder.appending(path: "model-lab-compare-\(Int(Date().timeIntervalSince1970)).md")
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
    @State private var importing = false

    private var library: LibraryModel { model.library }

    var body: some View {
        Form {
            setup
            if lab.running { progressSection }
            if let r = lab.last { resultSection(r) }
            historySection
            compareSection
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

    // MARK: setup

    /// Models on this Mac, the one answering first even when its files are not where the Locker looks.
    private var candidates: [String] {
        var ids = studio.downloaded.map(\.id)
        if !ids.contains(AnswerModels.chosenId) { ids.insert(AnswerModels.chosenId, at: 0) }
        return ids
    }

    private var setup: some View {
        Section {
            Picker("Model under test", selection: $lab.candidateId) {
                ForEach(candidates, id: \.self) { id in
                    Text("\(AnswerModels.shortName(id)) · \(ModelLab.family(of: id))\(id == AnswerModels.chosenId ? " · answering now" : "")").tag(id)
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
                        .disabled(!canRun)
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
        } header: { Text("Running · \(AnswerModels.shortName(lab.candidateId))") }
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
                if r.modelId != AnswerModels.chosenId, r.problems.isEmpty || r.speed != nil {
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
