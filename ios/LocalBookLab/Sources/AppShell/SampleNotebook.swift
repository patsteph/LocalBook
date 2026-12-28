import LocalBookCore
import LocalBookEngines
import SwiftUI

/// The small notebook that comes with the app, so the phone has something to search and answer before a Mac is
/// paired (and so a reviewer without the Mac app sees the whole flow). Rules (Patrick, 2026-12-28): it is OFFERED on
/// the welcome screen only, never installed on a phone that already has notebooks, and once removed it never comes
/// back. Its sources are bundled Markdown files (`SampleNotebook/` in the project); they are stored with empty
/// vectors and embedded by `indexPending()` as soon as the search model is here, like any other local source.
/// Sync leaves it alone: it is marked as made on this device and nothing about it is ever queued for the Mac.
enum SampleNotebook {
    static let id = "sample-notebook"
    static let title = "Welcome to LocalBook"
    static let color = "#5B8DEF"
    static let folder = "SampleNotebook"
    private static let installedKey = "sampleNotebook.installed"
    private static let removedKey = "sampleNotebook.removed"

    /// Installed and never removed: the tabs open without a Mac.
    static var isInstalled: Bool { UserDefaults.standard.bool(forKey: installedKey) }
    static var wasRemoved: Bool { UserDefaults.standard.bool(forKey: removedKey) }
    /// Whether the welcome screen may offer it: not after it was removed, and never while there are notebooks.
    @MainActor static func canOffer(_ library: LibraryModel) -> Bool { !isInstalled && !wasRemoved && library.notebooks.isEmpty }
    static func isSample(_ notebook: LibraryNotebookInfo) -> Bool { notebook.id == id }
    @MainActor static func isPresent(in library: LibraryModel) -> Bool { library.notebooks.contains(where: isSample) }

    /// What the Ask intro suggests in this notebook (each is answered by one of its four sources).
    static let questions = [
        "How does LocalBook keep my notes private?",
        "How do I pair this phone with my Mac?",
        "When does Harbor Lights open on Saturdays?",
    ]

    struct NotAvailable: LocalizedError { var errorDescription: String? { "The sample notebook is not in this build." } }

    /// The bundled sources, in reading order (their names start with a number).
    static func bundledFiles() -> [URL] {
        // A folder reference in the project (like RerankerTokenizer): the folder is copied into the bundle whole.
        guard let dir = Bundle.main.url(forResource: folder, withExtension: nil),
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.pathExtension == "md" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// Creates the notebook and stores its sources. Does nothing on a phone that already has notebooks.
    @MainActor static func install(into library: LibraryModel) async throws {
        await library.open()
        guard let store = library.store else { throw LibraryError.badResponse("library not open") }
        guard library.notebooks.isEmpty, !(await store.notebooks().contains { $0.id == id }) else { return }
        let files = bundledFiles()
        guard !files.isEmpty else { throw NotAvailable() }
        try await store.createNotebook(id: id, title: title, color: color)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            // "01 Welcome to LocalBook" → "Welcome to LocalBook"; a fixed source id so a reinstall never doubles a source.
            let stem = file.deletingPathExtension().lastPathComponent
            let name = stem.drop { $0.isNumber }.trimmingCharacters(in: .whitespaces)
            let sourceId = LibraryStore.localNotePrefix + "sample-" + String(stem.prefix(2))
            try await library.stageText(text, title: name, format: "md", notebook: id, url: nil, sourceId: sourceId)
        }
        UserDefaults.standard.set(true, forKey: installedKey)
        UserDefaults.standard.set(id, forKey: "lastNotebook")
        await library.refresh()
        library.scopeToNotebook = id
        SoakTrace.log("sample notebook installed (\(files.count) sources)")
        Task { await library.indexPending() }               // a no-op until the search model is ready; it runs again then
    }

    /// The whole library was deleted (Settings › Remove this Mac): the sample went with it, by that choice rather than
    /// its own Remove, so the welcome screen may offer it again.
    static func libraryWiped() { UserDefaults.standard.set(false, forKey: installedKey) }

    /// Deletes the notebook here (nothing is queued for a Mac: it was never there) and remembers that, for good.
    @MainActor static func remove(from library: LibraryModel) async -> String? {
        if let problem = await library.editNotebooks("delete", ["notebook_id": id]) { return problem }
        UserDefaults.standard.set(true, forKey: removedKey)
        UserDefaults.standard.set(false, forKey: installedKey)
        if UserDefaults.standard.string(forKey: "lastNotebook") == id { UserDefaults.standard.removeObject(forKey: "lastNotebook") }
        SoakTrace.log("sample notebook removed")
        return nil
    }
}

/// App Review guideline 4.2.3(ii): an app that downloads large files after install says so. Shown once, before the
/// first download starts, on a phone whose answer model is not here yet; the download still starts by itself after
/// Continue (nothing in the app is optional). An update on a phone that already has the model never sees it.
enum ModelDownloadNotice {
    private static let key = "modelDownloadNotice.shown"
    static var needed: Bool { !UserDefaults.standard.bool(forKey: key) && !AnswerModels.isDownloaded(AnswerModels.chosenId) }
    static func markShown() { UserDefaults.standard.set(true, forKey: key) }
    static let searchSize = "about 530 MB"
    static let answerSize = "about 5 GB"
}

struct ModelDownloadNoticeView: View {
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "arrow.down.circle").font(.system(size: 56)).foregroundStyle(.tint)
            Text("One download, then it's all on your phone").font(.title2.bold()).multilineTextAlignment(.center)
            Text("LocalBook answers with models that run on this phone. The first time, it downloads them once: a search model (\(ModelDownloadNotice.searchSize)) and an answer model (\(ModelDownloadNotice.answerSize)). After that, everything works offline.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 8) {
                Label("Wi-Fi is recommended: it is a large download, and it only happens once.", systemImage: "wifi")
                Label("Keep the app open. You can ask a question while it downloads; the answer starts when the models are ready.", systemImage: "hourglass")
                Label("Nothing about you is sent anywhere. The models are public files; your notebooks and questions stay on this phone.", systemImage: "lock.shield")
            }
            .font(.footnote).foregroundStyle(.secondary)
            Spacer()
            Button { onContinue() } label: { Text("Continue").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding(24)
        .interactiveDismissDisabled()
    }
}

/// Where the privacy policy and support pages live (the same addresses the App Store listing gives).
enum AppLinks {
    static let privacyPolicy = URL(string: "https://www.patrickjstephens.com/projects/localbook/privacy")!
    static let support = URL(string: "https://www.patrickjstephens.com/projects/localbook/support")!
}
