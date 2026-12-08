import AppKit
import LocalBookCore
import LocalBookEngines
import SwiftUI
import UniformTypeIdentifiers

/// Where the diagnostics' reports land (the research bench, the model lab, fast jobs): User Files/Diagnostics.
enum DiagnosticsFiles {
    static var folder: URL {
        let url = AppFolders.userFiles.appending(path: "Diagnostics", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

/// Settings › Diagnostics, shown only while Developer tools (Settings › General) is on: the research bench, the library's
/// repair commands, which compute the search model runs on, and the event trace. The Phase 3 gates against the old app
/// (embedding parity, ingestion diff, citation gate, visual golden set) passed and were retired with the settings cleanup
/// of 2026-12-08.
struct DiagnosticsSettings: View {
    @Environment(AppModel.self) private var model
    @State private var bench = ResearchBenchDiagnostics()
    @State private var importingBench = false
    @AppStorage("searchUnits") private var searchUnits = "ane"

    private var library: LibraryModel { model.library }

    var body: some View {
        Form {
            ResearchBenchSection(bench: bench, library: library, choose: { importingBench = true })
            MaintenanceSection(library: library)
            Section {
                Picker("Search runs on", selection: $searchUnits) {
                    Text("Neural Engine").tag("ane")
                    Text("GPU").tag("gpu")
                }
                Text("Takes effect the next time the app opens. Answers always run on the GPU (MLX).").font(.callout).foregroundStyle(.secondary)
            } header: { Text("Compute") }
            Section("Logs") {
                HStack {
                    Text("The app's event trace (model loads, answers, memory).").font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([SoakTrace.url]) }
                }
                HStack {
                    Text("Reports from the bench and the lab.").font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Show Reports") { NSWorkspace.shared.activateFileViewerSelecting([DiagnosticsFiles.folder]) }
                }
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $importingBench, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result { bench.open(url) }
        }
        .alert("Research bench", isPresented: Binding(get: { bench.errorMessage != nil }, set: { if !$0 { bench.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(bench.errorMessage ?? "") }
    }
}

/// The repair commands: cut and embed the sources this Mac read again, and give a vector to passages that have none.
struct MaintenanceSection: View {
    let library: LibraryModel
    @State private var counts = LibraryStore.Counts()
    @State private var busy = false
    @State private var status = ""

    var body: some View {
        Section {
            LabeledContent("Sources made here", value: "\(counts.localSources)")
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Re-index sources made here")
                    Text("Cuts and embeds the \(counts.localSources) sources this Mac read itself again, with the current search model.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Re-index") { run { let r = await library.reindexLocalSources(enrich: false) { s in status = s }; status = done(r) } }
                    .disabled(busy || counts.localSources == 0)
            }
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Repair empty vectors")
                    Text(counts.emptyVectors == 0 ? "Every passage has its vector." : "\(counts.emptyVectors) passages have no vector and cannot be found by meaning.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Repair") { run { let r = await library.repairEmptyVectors { s in status = s }; status = done(r) } }
                    .disabled(busy || counts.emptyVectors == 0)
            }
            if busy || !status.isEmpty {
                HStack(spacing: 8) {
                    if busy { ProgressView().controlSize(.small) }
                    Text(status).font(.callout).foregroundStyle(.secondary)
                }
            }
        } header: { Text("Maintenance") }
        .task { await reload() }
    }

    private func reload() async {
        guard let store = library.store else { return }
        counts = await store.counts()
    }

    private func run(_ work: @escaping @MainActor () async -> Void) {
        busy = true
        Task { @MainActor in
            await work()
            busy = false
            await reload()
            NotificationCenter.default.post(name: .librarySynced, object: nil)
        }
    }

    private func done(_ r: LibraryModel.MaintenanceReport) -> String {
        r.failed.isEmpty ? "Done: \(r.done)." : "Done: \(r.done); \(r.failed.count) failed. \(r.failed.first ?? "")"
    }
}
