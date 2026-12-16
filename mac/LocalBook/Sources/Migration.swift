import AppKit
import LocalBookCore
import LocalBookEngines
import Observation
import SwiftUI

/// One-click migration from the LocalBook that came before (the Python app) to this one.
///
/// At the first launch the app looks for the old app on this Mac: its folder when the sandbox lets it be read (a
/// development build), otherwise the installed app itself (Launch Services), in which case the user points at the
/// library folder once and the grant is kept as a bookmark. When a library is there and this app has none, the sheet
/// offers **Migrate**. Saying yes wakes the old app if it is not
/// running (its loopback API hands everything over: notebooks, passages with vectors, the text of every source, Canvas
/// notes, Studio items, topics; the agent keys are copied from its folder), draws a calm picture while it moves, then
/// shows What's New. The old app's folder is never changed; it keeps its own copy.
@MainActor @Observable
final class MigrationController {
    static let shared = MigrationController()

    enum Phase: Equatable {
        /// Looking for the old library (a moment at most).
        case looking
        /// Nothing readable was found: offer the folder chooser.
        case nothingFound
        /// The old library is there; the sheet asks.
        case offer
        /// Waiting for the old app to answer (launched by us, or starting).
        case waking(seconds: Int)
        case running
        case done
        case failed(String)
        case whatsNew
    }

    private(set) var phase: Phase = .looking
    private(set) var found: OldLibrary.Found?
    /// 0…1 while running.
    private(set) var fraction = 0.0
    private(set) var line = ""
    private(set) var report: LibraryImport.Report?
    /// The folder the user chose when the sandbox would not let the usual one be read; kept in scope while the app runs.
    private var chosenFolder: URL?
    /// Whether the old app is installed on this Mac (Launch Services knows, sandbox or not).
    private(set) var oldAppInstalled = false
    /// The last reason the old app did not answer while we wait for it (shown after a while, and in the timeout).
    private(set) var waitProblem = ""
    private var stopWaiting = false

    static let declinedKey = "migration.offerDeclined"
    /// The chosen folder's security-scoped bookmark, so the chooser is a once-only step.
    static let folderBookmarkKey = "migration.oldFolderBookmark"
    static let oldAppBundleId = "com.localbook.desktop"
    /// How long we wait for the old app to start answering after launching it.
    static let wakeLimit = 90

    /// At launch: when this app has no notebooks and no pairing, and the old app's library is on this Mac, the sheet
    /// comes up by itself once. "Not now" keeps it away; Settings and the sidebar still offer it.
    static func shouldOffer(model: AppModel) async -> Bool {
        guard !model.paired, model.library.notebooks.isEmpty else { return false }
        guard !UserDefaults.standard.bool(forKey: declinedKey) else { return false }
        if let store = model.library.store, await store.meta("imported_from") != nil { return false }
        return OldLibrary.find() != nil || isOldAppInstalled
    }

    /// Both apps are a file called LocalBook.app, so installing this one over the old one (TestFlight does that) replaces it.
    /// The library folder is untouched; the move then reads the folder instead of asking the old app.
    static let oldAppMissingMessage = "The LocalBook you had is not installed any more (installing this app over it replaced the file), so its folder is read directly."
    /// True while the move reads the folder itself (the old app could not hand its index over).
    private(set) var viaFolder = false
    /// Why the old app's own hand-over was not used, for the log and the sheet.
    private(set) var fallbackReason = ""

    static var isOldAppInstalled: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: oldAppBundleId) != nil
    }

    /// The sheet opened: look again, so the counts are current.
    func look() {
        phase = .looking
        oldAppInstalled = Self.isOldAppInstalled
        if chosenFolder == nil { chosenFolder = Self.restoreFolder() }
        if let chosenFolder {
            found = OldLibrary.peek(folder: chosenFolder)     // access began in chooseFolder/restoreFolder and lasts the session
        } else {
            found = OldLibrary.find()
        }
        phase = found == nil ? .nothingFound : .offer
    }

    /// The folder chosen on an earlier visit, its access started again from the bookmark.
    private static func restoreFolder() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: folderBookmarkKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, bookmarkDataIsStale: &stale), !stale else {
            UserDefaults.standard.removeObject(forKey: folderBookmarkKey); return nil
        }
        return url.startAccessingSecurityScopedResource() ? url : nil
    }

    /// The user points at the old folder: the one step the sandbox needs, since another app's folder in Library is
    /// not readable without the user's say-so. The grant is kept as a bookmark so it is asked once.
    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = OldLibrary.candidateFolders.first
        panel.prompt = "Use This Folder"
        panel.message = "Choose the folder of the LocalBook you had (Library › Application Support › LocalBook)."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        chosenFolder = url
        _ = url.startAccessingSecurityScopedResource()
        if let data = try? url.bookmarkData(options: .withSecurityScope) { UserDefaults.standard.set(data, forKey: Self.folderBookmarkKey) }
        look()
    }

    func notNow() {
        UserDefaults.standard.set(true, forKey: Self.declinedKey)
    }

    /// Migrate: wake the old app when it is not answering, then move everything.
    func migrate(model: AppModel) {
        guard let found else { return }
        fraction = 0; line = ""; report = nil
        Task { await run(found, model: model) }
    }

    private func run(_ found: OldLibrary.Found, model: AppModel) async {
        // The old app's backend binds the phone-link port (47603) and port 8000 at startup and exits when either is
        // taken; this app holds both from its first second. Let go of them while the old app wakes and hands over,
        // and take them back when the move ends either way (Patrick's work laptop, 2026-12-14).
        await model.phoneHost.stop()
        model.localAPI.stop()
        defer { Task { await model.phoneHost.start(); await model.localAPI.start() } }
        viaFolder = false; fallbackReason = ""
        let fraction: @Sendable (Double) -> Void = { f in Task { @MainActor in MigrationController.shared.fraction = max(MigrationController.shared.fraction, f) } }
        let progress: @Sendable (String) -> Void = { text in Task { @MainActor in MigrationController.shared.line = text } }
        var result: LibraryImport.Report?
        // First choice: the old app hands its index over (exact passages and vectors, fast). Anything that keeps
        // that from working, including the old app being gone, falls through to reading its folder.
        if Self.isOldAppInstalled {
            do {
                let app = try await wake(found.folder)
                phase = .running
                line = "Starting…"
                result = try await model.library.importOldApp(app, fraction: fraction, progress: progress)
                if let mac = MacLink.paired, !app.deviceId.isEmpty, mac.deviceId == app.deviceId { model.forgetPairingKeepingLibrary() }
            } catch {
                fallbackReason = error.localizedDescription
                SoakTrace.log("migration: the old app's hand-over did not work (\(fallbackReason)); reading the folder instead")
            }
        } else {
            fallbackReason = Self.oldAppMissingMessage
            SoakTrace.log("migration: old app not installed; reading the folder")
        }
        if result == nil {
            viaFolder = true
            phase = .running
            self.fraction = 0
            line = "Reading the folder…"
            do { result = try await model.library.importOldFolder(found.folder, fraction: fraction, progress: progress) }
            catch {
                let why = fallbackReason.isEmpty ? "" : " The LocalBook you had could not hand it over either: \(fallbackReason)"
                phase = .failed("Reading the folder did not finish: \(error.localizedDescription)\(why)")
                return
            }
        }
        guard let r = result else { return }
        report = r
        fraction(1)
        model.importDone()
        Agents.correspondent.reload()                    // the blocklist, weekly bundles and rules were written to its file
        if let primary = r.agents.primaryNotebook { model.selection = .notebook(primary) }
        if r.agents.phones > 0 || !model.phoneHost.phones.isEmpty { await model.phoneHost.openPairing() }
        SoakTrace.log("migration: done, \(r.notebooks) notebooks, \(r.agents.collectors) collectors, \(r.agents.phones) phones, \(r.problems.count) problems, via folder: \(r.viaFolder)")
        phase = .done
    }

    /// The old app answering on loopback, launched (hidden) when it was not. Its token changes on every launch, so the
    /// folder is read again on each try.
    private func wake(_ folder: URL) async throws -> LibraryImport.OldApp {
        waitProblem = ""; stopWaiting = false
        do { return try await LibraryImport.find(folder: folder) }
        catch { waitProblem = error.localizedDescription; SoakTrace.log("migration: old app not answering yet: \(waitProblem)") }
        if waitProblem.contains("HTTP 404") || waitProblem.contains("refused the token") { stopWaiting = false; _ = try await retryOnce(folder) }
        phase = .waking(seconds: 0)
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.oldAppBundleId) else {
            throw LabError.model("The LocalBook you had is not installed any more.")
        }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: Self.oldAppBundleId).first
        if running == nil {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            config.hides = true
            do { _ = try await NSWorkspace.shared.openApplication(at: url, configuration: config) }
            catch { throw LabError.model("Could not open the LocalBook you had (\(error.localizedDescription)). Open it yourself, wait for it to finish starting, and try again.") }
        }
        let started = Date()
        while Date().timeIntervalSince(started) < Double(Self.wakeLimit) {
            try? await Task.sleep(for: .seconds(2))
            if stopWaiting { throw LabError.model("You chose not to wait for it. \(waitProblem)") }
            let waited = Int(Date().timeIntervalSince(started))
            phase = .waking(seconds: waited)
            do { return try await LibraryImport.find(folder: folder) }
            catch {
                waitProblem = error.localizedDescription
                // The old app is up but cannot do this: waiting longer changes nothing.
                if waitProblem.contains("HTTP 404") {
                    throw LabError.model("The LocalBook you had is running but has no migration routes (HTTP 404): it is a build from before 16 November 2026. Update it (git pull origin dev, ./build.sh --rebuild), open it, and try again.")
                }
                if waitProblem.contains("refused the token") {
                    throw LabError.model("The LocalBook you had is running but the token in the chosen folder is not its own (HTTP 401). It is using the other folder (LocalBook or LocalBook-dev): choose that one and try again.")
                }
            }
        }
        SoakTrace.log("migration: gave up waiting for the old app: \(waitProblem)")
        throw LabError.model("The LocalBook you had did not answer in \(Self.wakeLimit) seconds. Last reply: \(waitProblem)")
    }

    /// The "Read the folder instead" button while waking: the next check ends the wait and the folder path takes over.
    func stopWaitingForOldApp() { stopWaiting = true }

    /// One more try that turns a 404 or 401 into its own message at once (the loop above does the same later).
    private func retryOnce(_ folder: URL) async throws -> LibraryImport.OldApp {
        do { return try await LibraryImport.find(folder: folder) }
        catch {
            let why = error.localizedDescription
            if why.contains("HTTP 404") {
                throw LabError.model("The LocalBook you had is running but has no migration routes (HTTP 404): it is a build from before 16 November 2026. Update it (git pull origin dev, ./build.sh --rebuild), open it, and try again.")
            }
            throw LabError.model("The LocalBook you had is running but the token in the chosen folder is not its own (HTTP 401). It is using the other folder (LocalBook or LocalBook-dev): choose that one and try again.")
        }
    }

    func showWhatsNew() { phase = .whatsNew }

    /// Opening from the sidebar or Settings after a move: the sheet starts fresh.
    func reset() {
        phase = .looking; fraction = 0; line = ""; report = nil
    }
}

extension AppModel {
    /// Launch: one offer, when the old library is here and this app is empty.
    func offerMigrationIfNeeded() async {
        if await MigrationController.shouldOffer(model: self) { showImport = true }
    }
}

extension Notification.Name {
    /// Help › What's New in LocalBook.
    static let showWhatsNew = Notification.Name("LocalBook.showWhatsNew")
}
