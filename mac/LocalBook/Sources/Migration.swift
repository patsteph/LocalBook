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
        /// The old library is locked inside its encrypted image: the sheet shows the one Terminal command that opens it.
        case locked(OldLibraryLock.Locked)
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
    /// The empty data folder the person chose (its image, if any, is beside it where this app may not look).
    private(set) var emptyPick: URL?
    /// The image was seen before any folder was chosen: the sandbox says a path exists but will not let it be read,
    /// so the chooser comes first and the unlock step after it (Patrick's Mac, 2026-12-18: the locked screen came up
    /// without a grant, and the mounted volume stayed unreadable).
    private(set) var lockedHint = false
    /// While the library is locked: looks every two seconds for the volume to appear, so the sheet moves on by itself.
    private var unlockWatch: Task<Void, Never>?
    /// Whether "Copy" was pressed (the button says so for a moment).
    private(set) var copiedCommand = false
    /// Why the move came back to the locked screen (the old app was woken and did not open the volume in time).
    private(set) var lockedNote = ""
    /// An earlier move was cut short (the app quit, the Mac slept): this offer finishes it; only what is missing is copied.
    private(set) var resuming = false
    /// The old app was opened by this move (hidden), so it is quit again when the move ends; one the person opened stays.
    private var launchedOldApp = false
    /// Written when a move starts and cleared by `imported_from` at its end, so a cut-short move is offered again.
    static let startedKey = "migration.started"

    static let declinedKey = "migration.offerDeclined"
    /// The chosen folder's security-scoped bookmark, so the chooser is a once-only step.
    static let folderBookmarkKey = "migration.oldFolderBookmark"
    static let oldAppBundleId = "com.localbook.desktop"
    /// How long we wait for the old app to start answering after launching it.
    static let wakeLimit = 90

    /// At launch: when this app has no notebooks and no pairing, and the old app's library is on this Mac, the sheet
    /// comes up by itself once. "Not now" keeps it away; Settings and the sidebar still offer it.
    static func shouldOffer(model: AppModel) async -> Bool {
        guard !model.paired else { return false }
        if let store = model.library.store, await store.meta("imported_from") != nil { return false }
        // A move that was cut short left notebooks here but no "imported_from": offer again, whatever was declined.
        if let store = model.library.store, await store.meta(startedKey) != nil {
            shared.resuming = true
            return true
        }
        guard model.library.notebooks.isEmpty else { return false }
        guard !UserDefaults.standard.bool(forKey: declinedKey) else { return false }
        return OldLibrary.find() != nil || isOldAppInstalled || OldLibrary.dataSeemsPresent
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
        unlockWatch?.cancel(); unlockWatch = nil
        emptyPick = nil; lockedHint = false; lockedNote = ""
        oldAppInstalled = Self.isOldAppInstalled
        if chosenFolder == nil { chosenFolder = Self.restoreFolder() }
        let look: OldLibrary.Look
        if let chosenFolder {
            look = OldLibrary.inspect(chosen: chosenFolder)       // access began in chooseFolder/restoreFolder and lasts the session
        } else if let f = OldLibrary.find() {
            look = .library(f)
        } else {
            // Only a build outside the sandbox reads the folder without a grant. The sandbox still answers "exists"
            // for an image it will not let us read, and would keep the mounted volume unreadable too: a locked
            // verdict here means "ask for the folder first", never the unlock step itself.
            switch OldLibrary.inspect(chosen: OldLibrary.supportFolder) {
            case .library(let f): look = .library(f)
            case .locked: lockedHint = true; look = .nothing
            case .emptyDataFolder, .nothing: look = .nothing
            }
        }
        switch look {
        case .library(let f): found = f; phase = .offer
        case .locked(let l):
            found = nil; phase = .locked(l)
            SoakTrace.log("migration: the old library is locked in \(l.image.lastPathComponent) (\(l.bytes) bytes seen)")
            watchForUnlock(l)
        case .emptyDataFolder(let url): found = nil; emptyPick = url; phase = .nothingFound
        case .nothing: found = nil; phase = .nothingFound
        }
    }

    /// The person runs the command in Terminal; the moment the volume is up, the sheet reads the library and offers.
    private func watchForUnlock(_ locked: OldLibraryLock.Locked) {
        unlockWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self, case .locked = self.phase else { return }
                if OldLibraryLock.locked(folder: locked.folder) == nil { self.look(); return }
            }
        }
    }

    /// The unlock command, on the clipboard.
    func copyUnlockCommand(_ locked: OldLibraryLock.Locked) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(locked.unlockCommand, forType: .string)
        copiedCommand = true
        Task { try? await Task.sleep(for: .seconds(2)); copiedCommand = false }
    }

    /// Terminal, in front, so the command can be pasted.
    func openTerminal() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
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
        panel.directoryURL = OldLibrary.supportFolder
        panel.prompt = "Use This Folder"
        // The parent of the old data folder, not the folder itself: beside it sit the encrypted image, the flag and the
        // keys of a library the old app kept encrypted, and this app may only look where the person pointed.
        panel.message = "This is Library › Application Support, which holds the LocalBook you had. Click Use This Folder here, without opening anything inside."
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
        Task { await run(folder: found.folder, model: model) }
    }

    /// Migrate while the library is still locked and the old app is installed: that app opens its own volume when it
    /// starts (its launcher attaches the image with the key from its Keychain), so the usual path, wake it and let it
    /// hand over, is also the unlock. The ports are let go first, as always, so its backend can come up. Patrick,
    /// 2026-12-18: both apps open is fine; only the timing of ports and the locked volume matters.
    func migrateLocked(_ locked: OldLibraryLock.Locked, model: AppModel) {
        unlockWatch?.cancel(); unlockWatch = nil
        fraction = 0; line = ""; report = nil
        SoakTrace.log("migration: library locked, old app installed: waking it to open the volume and hand over")
        Task { await run(folder: locked.folder, model: model) }
    }

    private func run(folder: URL, model: AppModel) async {
        // The old app's backend binds the phone-link port (47603) and port 8000 at startup and exits when either is
        // taken; this app holds both from its first second. Let go of them while the old app wakes and hands over,
        // and take them back when the move ends either way (Patrick's work laptop, 2026-12-14).
        await model.phoneHost.stop()
        model.localAPI.stop()
        launchedOldApp = false
        defer { Task { await self.finish(model: model) } }
        viaFolder = false; fallbackReason = ""
        if let store = model.library.store { try? await store.setMeta(Self.startedKey, folder.path) }   // cleared by imported_from at the end
        let fraction: @Sendable (Double) -> Void = { f in Task { @MainActor in MigrationController.shared.fraction = max(MigrationController.shared.fraction, f) } }
        let progress: @Sendable (String) -> Void = { text in Task { @MainActor in MigrationController.shared.line = text } }
        var result: LibraryImport.Report?
        // First choice: the old app hands its index over (exact passages and vectors, fast). Anything that keeps
        // that from working, including the old app being gone, falls through to reading its folder.
        if Self.isOldAppInstalled {
            do {
                let app = try await wake(folder)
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
            // The library is still inside its locked image (the old app was woken but has not opened it, or is gone):
            // reading the empty folder would only fail. Back to the locked screen, which moves on by itself the moment
            // the volume is up, and names why the wake did not do it.
            if let l = OldLibraryLock.locked(folder: folder) {
                lockedNote = fallbackReason
                SoakTrace.log("migration: folder still locked after the wake (\(fallbackReason)); back to the unlock step")
                phase = .locked(l)
                watchForUnlock(l)
                return
            }
            viaFolder = true
            phase = .running
            self.fraction = 0
            line = "Reading the folder…"
            do { result = try await model.library.importOldFolder(folder, fraction: fraction, progress: progress) }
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
        if let store = model.library.store { try? await store.deleteMeta(Self.startedKey) }
        resuming = false
        phase = .done
    }

    /// The move ended, either way: the old app opened by this move is quit again (the person's own stays), then this
    /// app takes its ports back once they are free, so agents and the phone link work without a relaunch.
    private func finish(model: AppModel) async {
        if launchedOldApp, let old = NSRunningApplication.runningApplications(withBundleIdentifier: Self.oldAppBundleId).first {
            SoakTrace.log("migration: quitting the LocalBook this move opened")
            old.terminate()
            for _ in 0..<10 where !old.isTerminated { try? await Task.sleep(for: .milliseconds(500)) }
            launchedOldApp = false
        }
        await model.phoneHost.start()
        await model.localAPI.start()
        // The ports were still held (an old app still starting or quitting): one more try a little later.
        if !model.localAPI.isListening {
            try? await Task.sleep(for: .seconds(5))
            await model.phoneHost.start()
            await model.localAPI.start()
        }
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
            do { _ = try await NSWorkspace.shared.openApplication(at: url, configuration: config); launchedOldApp = true }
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
                    throw LabError.model("The LocalBook you had is running but cannot hand its library over (it is a build from before 16 November 2026, with no migration routes), so its folder is read instead.")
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
                throw LabError.model("The LocalBook you had is running but cannot hand its library over (it is a build from before 16 November 2026, with no migration routes), so its folder is read instead.")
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
