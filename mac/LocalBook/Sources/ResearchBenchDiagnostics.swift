import AppKit
import LocalBookCore
import LocalBookEngines
import SwiftUI

/// Settings › Diagnostics › Research bench: the built-in question set (or a fixture file of the same shape) asked of
/// one notebook twice, plain and deep, scored and laid out as blind pairs. Reports land beside the other diagnostics.
@MainActor @Observable
final class ResearchBenchDiagnostics {
    private(set) var fixture = ResearchBench.standard
    private(set) var fixtureName = "built-in (Harbor Insights)"
    private(set) var running = false
    private(set) var done = 0
    private(set) var total = 0
    private(set) var current = ""
    private(set) var report: ResearchBench.Report?
    private(set) var reportURL: URL?
    private(set) var blindURL: URL?
    var notebookId: String?
    var errorMessage: String?
    private var task: Task<Void, Never>?

    func open(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            fixture = try ResearchBench.Fixture.load(try Data(contentsOf: url))
            fixtureName = url.lastPathComponent
            report = nil; reportURL = nil; blindURL = nil
        } catch { errorMessage = error.localizedDescription }
    }

    /// The notebook the fixture names, when it is here.
    func pickNotebook(_ library: LibraryModel) {
        if notebookId == nil || !library.notebooks.contains(where: { $0.id == notebookId }) {
            // Only the fixture's own notebook: a run on whatever is on screen scores a notebook without the planted facts.
            notebookId = library.notebooks.first { $0.title.caseInsensitiveCompare(fixture.notebookTitle) == .orderedSame }?.id
        }
    }

    func run(library: LibraryModel) {
        guard let notebookId, !running else { return }
        running = true; report = nil; done = 0; total = fixture.questions.count * 2; current = ""
        let fixture = fixture
        task = Task { [weak self] in
            let result = await library.runResearchBench(fixture, notebook: notebookId) { done, total, line in
                self?.done = done; self?.total = total; self?.current = line
            }
            guard let self, !Task.isCancelled else { self?.running = false; return }
            report = result
            let stamp = Int(Date().timeIntervalSince1970)
            let folder = ParityDiagnostics.folder
            try? result.json().write(to: folder.appending(path: "research-bench-\(stamp).json"))
            let md = folder.appending(path: "research-bench-\(stamp).md")
            try? result.markdown().data(using: .utf8)?.write(to: md)
            let blind = result.blind()
            let sheet = folder.appending(path: "research-bench-\(stamp)-blind.md")
            try? blind.sheet.data(using: .utf8)?.write(to: sheet)
            try? blind.key.data(using: .utf8)?.write(to: folder.appending(path: "research-bench-\(stamp)-blind-key.md"))
            reportURL = md; blindURL = sheet
            running = false
        }
    }

    func stop() { task?.cancel(); running = false }
}

struct ResearchBenchSection: View {
    @Bindable var bench: ResearchBenchDiagnostics
    let library: LibraryModel
    let choose: () -> Void

    var body: some View {
        Section {
            LabeledContent("Questions", value: "\(bench.fixture.questions.count) · \(bench.fixtureName)")
            Picker("Notebook", selection: $bench.notebookId) {
                Text("Choose…").tag(String?.none)
                ForEach(library.notebooks) { nb in Text(nb.title).tag(Optional(nb.id)) }
            }
            if bench.notebookId == nil {
                Text("The built-in questions are about a notebook called “\(bench.fixture.notebookTitle)” (testdata/flights/insights-notebook, five files). Make it, or pick it above if it has another name; any other notebook scores 0 on the planted facts.")
                    .font(.caption).foregroundStyle(.orange)
            }
            HStack {
                Button("Open a fixture…", action: choose)
                Button(bench.running ? "Running…" : "Run the bench") { bench.run(library: library) }.disabled(bench.running || bench.notebookId == nil || !library.notebooks.contains { $0.id == bench.notebookId })
                if bench.running { Button("Stop", role: .destructive) { bench.stop() } }
            }
            if bench.running {
                ProgressView(value: Double(bench.done), total: Double(max(1, bench.total))) { Text(bench.current.isEmpty ? "Working…" : bench.current).lineLimit(1) }
            }
        } header: { Text("Research bench · plain answer vs deep answer") } footer: {
            Text("Each question is asked of the notebook twice: the plain path (one retrieval, one answer, one second look) and the deep pipeline (plan, gather, check, write, verify). Both are scored on the facts a complete answer states, whether every citation matches its passage, whether a planted disagreement is given both ways, claims no passage supports, and the notebook boundary. The blind sheet shows the pairs as A and B without names; the key is a separate file. The bar: the deep path wins or ties every question, catches every planted disagreement, never answers outside the notebook.")
        }
        .onAppear { bench.pickNotebook(library) }
        if let r = bench.report {
            let s = r.summary
            Section {
                row("Composite", s.compositeOld, s.compositeNew)
                row("Fact coverage", s.coverageOld, s.coverageNew)
                row("Citation accuracy", s.citationOld, s.citationNew)
                LabeledContent("Planted disagreements caught", value: "plain \(s.conflictsOld) of \(s.conflictsPlanted) · deep \(s.conflictsNew) of \(s.conflictsPlanted)")
                LabeledContent("Unsupported claims", value: "plain \(s.unsupportedOld) · deep \(s.unsupportedNew)")
                LabeledContent("Answered outside the notebook", value: "plain \(s.hallucinationsOld) · deep \(s.hallucinationsNew)").foregroundStyle(s.hallucinationsNew > 0 ? .red : .primary)
                LabeledContent("Time per question", value: "plain \(sec(s.secondsOld)) · deep \(sec(s.secondsNew))")
                LabeledContent("Deep wins / ties / losses", value: "\(s.wins) / \(s.ties) / \(s.losses)")
            } header: {
                Label(s.passes ? "Deep answer passes the bar" : "Below the bar", systemImage: s.passes ? "checkmark.seal.fill" : "doc.text.magnifyingglass")
                    .foregroundStyle(s.passes ? .green : .orange)
            }
            Section("Questions") {
                ForEach(r.pairs) { p in
                    LabeledContent {
                        Text("\(p.verdict == "new" ? "deep" : (p.verdict == "old" ? "plain" : "tie")) · plain \(pct(p.old.score.composite)) · deep \(pct(p.new.score.composite))")
                            .font(.caption).monospacedDigit().foregroundStyle(p.verdict == "old" ? .orange : .secondary)
                    } label: { Text(p.question.question).lineLimit(1) }
                }
                HStack {
                    if let url = bench.reportURL { Button("Open report") { NSWorkspace.shared.open(url) } }
                    if let url = bench.blindURL { Button("Open blind sheet") { NSWorkspace.shared.open(url) } }
                    if let url = bench.reportURL { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) } }
                }
            }
        }
    }

    private func row(_ label: String, _ old: Double, _ new: Double) -> some View {
        LabeledContent(label) {
            HStack(spacing: 6) {
                Text("plain \(pct(old))").foregroundStyle(.secondary)
                Text("·").foregroundStyle(.secondary)
                Text("deep \(pct(new))").foregroundStyle(new.isNaN || old.isNaN ? Color.secondary : (new >= old ? Color.green : Color.orange))
            }.monospacedDigit()
        }
    }
    private func pct(_ v: Double) -> String { v.isNaN ? "–" : "\(Int((v * 100).rounded())) %" }
    private func sec(_ v: Double) -> String { v.isNaN ? "–" : String(format: "%.0f s", v) }
}
