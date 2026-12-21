import AppKit
import LocalBookCore
import LocalBookEngines
import Observation
import SwiftUI

/// The app's health on this Mac, read from what the app already knows: the library file and its passages, the models
/// on disk and in memory, the phone link, the disk, the backups. The old app's health portal (`health_portal.py`: four
/// sections, thirty checks, twenty repairs, a support export) reduced to the checks that still mean something in a
/// native app, each with its repair beside it. Shown in Settings › Library › Health and as the light at the foot of the
/// sidebar; a library that lives on this Mac is home, never "unpaired" (Patrick, 2026-12-21).
@Observable @MainActor
final class LibraryHealth {
    /// Worst last, so the overall state is the maximum.
    enum Status: Int, Comparable {
        case good, note, warn, bad
        static func < (a: Status, b: Status) -> Bool { a.rawValue < b.rawValue }
        var color: Color {
            switch self { case .good: .green; case .note: .secondary; case .warn: .orange; case .bad: .red }
        }
    }

    enum Repair: Equatable {
        case repairVectors, removeOrphans, removeDuplicates, backUpNow, syncNow
        case openModels, openSync, openSecurity, openLibrary
        var label: String {
            switch self {
            case .repairVectors: "Repair"; case .removeOrphans: "Clean Up"; case .removeDuplicates: "Remove Copies"
            case .backUpNow: "Back Up Now"; case .syncNow: "Sync Now"
            case .openModels: "Open Models"; case .openSync: "Open Sync"; case .openSecurity: "Open Security"; case .openLibrary: "Show"
            }
        }
    }

    struct Check: Identifiable {
        let id: String
        let title: String
        let detail: String
        let status: Status
        var repair: Repair? = nil
    }

    private(set) var checks: [Check] = []
    private(set) var checkedAt: Date?
    private(set) var running = false
    private(set) var repairing = false
    private(set) var repairLine = ""
    /// `quick_check` reads the whole library file, so it runs at most every ten minutes; the rest runs on every refresh.
    private var lastQuickCheck: Date?
    private var quickCheckProblem: String?

    var overall: Status { checks.map(\.status).max() ?? .note }
    /// "Healthy", or the first thing that is off.
    var word: String {
        switch overall {
        case .good, .note: checks.isEmpty ? "Checking…" : "Healthy"
        case .warn, .bad: checks.first { $0.status == overall }?.title ?? "Needs attention"
        }
    }
    /// The problems, one a line, for a tooltip; the totals when there are none.
    var summary: String {
        let off = checks.filter { $0.status >= .warn }
        if off.isEmpty { return checks.first { $0.id == "passages" }?.detail ?? "" }
        return off.map { "\($0.title): \($0.detail)" }.joined(separator: "\n")
    }

    // MARK: the checks

    func run(model: AppModel) async {
        guard !running else { return }
        running = true
        defer { running = false }
        let library = model.library
        var out: [Check] = []

        // The library file.
        guard let store = library.store else {
            let why: String = if case .failed(let w) = library.syncState { w } else { "it did not open" }
            out.append(Check(id: "library", title: "Library", detail: "The library could not be opened: \(why)", status: .bad, repair: .openSecurity))
            checks = out; checkedAt = Date()
            return
        }
        if lastQuickCheck.map({ Date().timeIntervalSince($0) > 600 }) ?? true {
            quickCheckProblem = await store.quickCheck()
            lastQuickCheck = Date()
        }
        let bytes = await store.fileBytes()
        if let problem = quickCheckProblem {
            out.append(Check(id: "library", title: "Library file", detail: "SQLite reports a problem: \(problem). Restore the latest backup from Settings › Security.", status: .bad, repair: .openSecurity))
        } else {
            out.append(Check(id: "library", title: "Library file", detail: "Sound, \(Self.gb(bytes)) on disk.", status: .good))
        }

        // Passages and sources.
        let counts = await store.counts()
        let totals = "\(counts.notebooks) notebook\(counts.notebooks == 1 ? "" : "s"), \(counts.sources.formatted()) sources, \(counts.chunks.formatted()) passages"
        if counts.emptyVectors > 0 {
            if let line = library.indexingLine {
                out.append(Check(id: "passages", title: "Indexing", detail: "\(line). \(totals).", status: .note))
            } else {
                out.append(Check(id: "passages", title: "Passages without a vector", detail: "\(counts.emptyVectors.formatted()) passages cannot be found by meaning yet. \(totals).", status: .warn, repair: .repairVectors))
            }
        } else {
            out.append(Check(id: "passages", title: "Passages", detail: "\(totals); every passage has its vector.", status: .good))
        }
        let empty = await store.sourcesWithoutPassages()
        if empty > 0 {
            out.append(Check(id: "empty", title: "Sources with nothing to search", detail: "\(empty) source\(empty == 1 ? " has" : "s have") no passages (a reading that failed partway). Add the file\(empty == 1 ? "" : "s") again.", status: .warn, repair: .openLibrary))
        }
        let copies = await store.duplicateSources()
        if !copies.isEmpty {
            let names = copies.prefix(3).map(\.title).joined(separator: ", ")
            out.append(Check(id: "duplicates", title: "Duplicate sources", detail: "\(copies.count) extra cop\(copies.count == 1 ? "y" : "ies") of a source added twice to one notebook (\(names)\(copies.count > 3 ? ", …" : "")). The oldest copy stays.", status: .warn, repair: .removeDuplicates))
        }
        let orphans = await store.orphanedChunkCount()
        if orphans > 0 {
            out.append(Check(id: "orphans", title: "Passages of removed notebooks", detail: "\(orphans.formatted()) passages belong to notebooks that are gone.", status: .warn, repair: .removeOrphans))
        }

        // Models.
        switch library.searchState {
        case .ready:
            out.append(Check(id: "search", title: "Search model", detail: "EmbeddingGemma 2 is loaded" + (library.vision != nil ? ", with picture search." : "."), status: .good))
        case .preparing(let line):
            out.append(Check(id: "search", title: "Search model", detail: line.isEmpty ? "Loading." : line, status: .note))
        case .notReady:
            out.append(Check(id: "search", title: "Search model", detail: library.searchDownload.map { "Downloading, \(Int($0 * 100))%." } ?? "Not loaded yet; it loads after the app opens.", status: .note))
        case .failed(let why):
            out.append(Check(id: "search", title: "Search model", detail: why, status: .bad, repair: .openModels))
        }
        let answerName = AnswerModels.shortName(AnswerModels.chosenId)
        switch library.answerModelState {
        case .ready:
            out.append(Check(id: "answer", title: "Answer model", detail: "\(answerName) is loaded" + (AnswerModels.loadedWithVision ? " and can look at pictures." : "."), status: .good))
        case .downloading(let p):
            out.append(Check(id: "answer", title: "Answer model", detail: "\(answerName) is downloading, \(Int(p * 100))%.", status: .note))
        case .loading:
            out.append(Check(id: "answer", title: "Answer model", detail: "\(answerName) is loading.", status: .note))
        case .idle:
            out.append(Check(id: "answer", title: "Answer model", detail: "\(answerName) is not loaded yet.", status: .note))
        case .failed(let why):
            out.append(Check(id: "answer", title: "Answer model", detail: "\(answerName): \(why)", status: .bad, repair: .openModels))
        }
        if let weights = AnswerModels.downloaded().first(where: { $0.id == AnswerModels.chosenId }) {
            let budget = AnswerModels.budget()
            switch AnswerModels.fit(bytes: weights.bytes, budget: budget) {
            case .tooBig:
                out.append(Check(id: "memory", title: "Memory", detail: "\(answerName) weighs \(Self.gb(weights.bytes)); this Mac's GPU can hold about \(Self.gb(Int64(budget.workingSetGB * 1_073_741_824))). Pick a smaller model in Models › Browse.", status: .warn, repair: .openModels))
            case .tight:
                out.append(Check(id: "memory", title: "Memory", detail: "\(answerName) (\(Self.gb(weights.bytes))) fits this Mac with little to spare; big documents and pictures will be slower.", status: .note))
            case .fits:
                out.append(Check(id: "memory", title: "Memory", detail: "\(Self.gb(weights.bytes)) of weights in \(Int(budget.physicalGB.rounded())) GB; room to spare.", status: .good))
            }
        }
        let appleSpeech: Bool = if let t = await SpeechModel.transcriber() { await SpeechModel.isInstalled(for: t) } else { false }
        if appleSpeech || ParakeetTranscriber.isInstalled {
            out.append(Check(id: "speech", title: "Speech model", detail: "Meetings, dictation and recordings transcribe on this Mac" + (appleSpeech ? "." : " (Parakeet)."), status: .good))
        } else {
            out.append(Check(id: "speech", title: "Speech model", detail: "Still coming down; it is fetched by itself after the app opens.", status: .note))
        }
        if let imagery = model.imagery {
            switch imagery.state {
            case .ready: out.append(Check(id: "image", title: "Image model", detail: "\(imagery.name) is ready to paint.", status: .good))
            case .downloading(let p, let part): out.append(Check(id: "image", title: "Image model", detail: "\(imagery.name): downloading \(part), \(Int(p * 100))%.", status: .note))
            case .absent: out.append(Check(id: "image", title: "Image model", detail: "\(imagery.name) comes down once the models that answer are warm.", status: .note))
            case .failed(let why): out.append(Check(id: "image", title: "Image model", detail: "\(imagery.name): \(why)", status: .warn, repair: .openModels))
            }
        }

        // Disk.
        if let free = try? AppFolders.base.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage {
            let gb = Double(free) / 1_073_741_824
            let status: Status = gb < 2 ? .bad : (gb < 8 ? .warn : .good)
            out.append(Check(id: "disk", title: "Disk", detail: "\(Int(gb.rounded())) GB free" + (status == .good ? "." : "; models and recordings need room."), status: status))
        }

        // The phone link and the paired Mac.
        switch model.phoneHost.status {
        case .listening:
            let n = model.phoneHost.phones.count
            out.append(Check(id: "link", title: "Phone link", detail: n == 0 ? "Listening; nothing paired yet." : "Listening for \(n) paired device\(n == 1 ? "" : "s").", status: .good))
        case .failed(let why):
            out.append(Check(id: "link", title: "Phone link", detail: why, status: .warn, repair: .openSync))
        case .off:
            out.append(Check(id: "link", title: "Phone link", detail: "Not listening.", status: .note, repair: .openSync))
        }
        if model.paired {
            let pending = await store.pendingEditCount()
            let mac = MacLink.paired?.name ?? "the Mac"
            if case .failed(let why) = library.syncState {
                out.append(Check(id: "sync", title: "Sync", detail: why, status: .warn, repair: .syncNow))
            } else if pending > 0 {
                out.append(Check(id: "sync", title: "Sync", detail: "\(pending) change\(pending == 1 ? "" : "s") waiting for \(mac).", status: .warn, repair: .syncNow))
            } else {
                out.append(Check(id: "sync", title: "Sync", detail: "Following \(mac); \(library.lastSyncLine.lowercased()).", status: .good))
            }
        }

        // Watched folders.
        let folders = await store.watchedFolders()
        let unreachable = folders.filter { !LibraryModel.folderIsReachable($0) }
        if !unreachable.isEmpty {
            let names = unreachable.map { URL(filePath: $0.path).lastPathComponent }.joined(separator: ", ")
            out.append(Check(id: "folders", title: "Watched folders", detail: "\(names) can't be opened any more. Add the folder again to keep reading it.", status: .warn, repair: .openLibrary))
        } else if !folders.isEmpty {
            out.append(Check(id: "folders", title: "Watched folders", detail: "\(folders.count) folder\(folders.count == 1 ? "" : "s") read every five minutes.", status: .good))
        }

        // Backups.
        let backup = model.backup
        if backup.folder == nil {
            out.append(Check(id: "backup", title: "Backups", detail: "No backup folder chosen yet.", status: .note, repair: .openSecurity))
        } else if let last = backup.lastBackup {
            let days = Date().timeIntervalSince(last) / 86_400
            if days > 7 {
                out.append(Check(id: "backup", title: "Backups", detail: "Last backup \(Self.ago(last)).", status: .warn, repair: .backUpNow))
            } else {
                out.append(Check(id: "backup", title: "Backups", detail: "Last backup \(Self.ago(last)).", status: .good))
            }
        } else {
            out.append(Check(id: "backup", title: "Backups", detail: "A folder is chosen but no backup has been made.", status: .warn, repair: .backUpNow))
        }

        checks = out
        checkedAt = Date()
    }

    // MARK: repairs

    func repair(_ repair: Repair, model: AppModel) async {
        switch repair {
        case .openModels: SettingsOpener.open("models"); return
        case .openSync: SettingsOpener.open("sync"); return
        case .openSecurity: SettingsOpener.open("security"); return
        case .openLibrary: SettingsOpener.open("library"); return
        case .syncNow: model.syncNow(); return
        case .backUpNow, .repairVectors, .removeOrphans, .removeDuplicates: break
        }
        guard !repairing else { return }
        repairing = true
        defer { repairing = false }
        let library = model.library
        switch repair {
        case .backUpNow:
            repairLine = "Backing up…"
            await model.backup.backUpNow()
            repairLine = model.backup.errorLine ?? "Backed up."
        case .repairVectors:
            let r = await library.repairEmptyVectors { [weak self] s in self?.repairLine = s }
            repairLine = Self.done(r, noun: "passage")
        case .removeOrphans:
            let r = await library.removeOrphanedPassages()
            repairLine = Self.done(r, noun: "passage")
        case .removeDuplicates:
            let r = await library.removeDuplicateSources { [weak self] s in self?.repairLine = s }
            repairLine = Self.done(r, noun: "copy")
        default: break
        }
        NotificationCenter.default.post(name: .librarySynced, object: nil)
        await run(model: model)
    }

    private static func done(_ r: LibraryModel.MaintenanceReport, noun: String) -> String {
        let plural = noun == "copy" ? "copies" : noun + "s"
        let what = "\(r.done) \(r.done == 1 ? noun : plural)"
        return r.failed.isEmpty ? "Done: \(what)." : "Done: \(what); \(r.failed.count) failed. \(r.failed.first ?? "")"
    }

    // MARK: the report

    /// Writes the checks, the versions and the tail of the trace to a JSON file testers can attach to a report. Never a
    /// word of a notebook. Returns the file.
    func saveReport(model: AppModel) -> URL? {
        var report: [String: Any] = [:]
        report["written"] = ISO8601DateFormatter().string(from: Date())
        report["app"] = ["version": AppVersion.short, "build": AppVersion.build, "testflight": AppVersion.isTestFlight]
        let os = ProcessInfo.processInfo.operatingSystemVersion
        report["mac"] = ["macOS": "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
                         "memoryGB": Int((Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824).rounded()),
                         "appFootprintMB": Int(MemoryProbe.footprintMB())]
        report["models"] = ["answer": AnswerModels.chosenId, "answerWithVision": AnswerModels.loadedWithVision,
                            "image": AppModel.imageModelChoice, "search": EmbeddingModelStore.repo,
                            "downloaded": AnswerModels.downloaded().map { ["id": $0.id, "GB": Double($0.bytes) / 1_073_741_824] }]
        report["state"] = ["paired": model.paired, "notebooks": model.library.notebooks.count, "passages": model.library.chunkCount,
                           "readiness": model.readiness, "indexing": model.library.indexingLine ?? ""]
        report["checks"] = checks.map { ["id": $0.id, "title": $0.title, "status": "\($0.status)", "detail": $0.detail] }
        if let trace = try? String(contentsOf: SoakTrace.url, encoding: .utf8) {
            report["trace"] = Array(trace.split(separator: "\n").suffix(200)).map(String.init)
        }
        guard let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) else { return nil }
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmm"; f.locale = Locale(identifier: "en_US_POSIX")
        let url = DiagnosticsFiles.folder.appending(path: "health-\(f.string(from: Date())).json")
        do { try data.write(to: url) } catch { repairLine = "The report could not be written: \(error.localizedDescription)"; return nil }
        return url
    }

    // MARK: words

    static func gb(_ bytes: Int64) -> String {
        let gb = Double(bytes) / 1_073_741_824
        return gb >= 1 ? String(format: "%.1f GB", gb) : "\(Int(Double(bytes) / 1_048_576)) MB"
    }

    static func ago(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .full
        return f.localizedString(for: date, relativeTo: Date())
    }
}

/// The running app's version, as Settings › General and the report say it.
enum AppVersion {
    static var short: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "3" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0" }
    /// "3.0.0 (8)".
    static var line: String { "\(short) (\(build))" }
    /// A TestFlight install carries a sandbox receipt; an App Store install a production one; a Debug build none.
    static var isTestFlight: Bool { Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" }
}

/// Opens Settings on a tab, from a repair button or the health light. The tab selection is kept in UserDefaults so the
/// Settings scene, a window of its own, picks it up when it appears.
enum SettingsOpener {
    static let tabKey = "settingsTab"

    @MainActor static func open(_ tab: String) {
        UserDefaults.standard.set(tab, forKey: tabKey)
        NSApp.activate()
        if NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) { return }
        _ = NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
    }
}

/// Settings › General › Check for Updates. Builds come through TestFlight, then the Mac App Store, so the app never
/// downloads or replaces itself (the store's rule); it says where the newest build is and opens it. Manual only, so an
/// offline Mac is never slowed by a check it did not ask for.
@Observable @MainActor
final class UpdateCheck {
    enum State: Equatable { case idle, checking, result(String, URL?) }
    private(set) var state: State = .idle

    func check() async {
        state = .checking
        if AppVersion.isTestFlight {
            let testFlight = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TestFlight")
            state = .result("This build came through TestFlight, which installs new builds by itself. TestFlight lists the newest one.", testFlight)
            return
        }
        var comps = URLComponents(string: "https://itunes.apple.com/lookup")!
        comps.queryItems = [URLQueryItem(name: "bundleId", value: Bundle.main.bundleIdentifier ?? "com.patsteph.localbook.mac"), URLQueryItem(name: "entity", value: "macSoftware")]
        guard let url = comps.url else { state = .idle; return }
        var request = URLRequest(url: url); request.timeoutInterval = 10
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            guard let first = (json?["results"] as? [[String: Any]])?.first, let latest = first["version"] as? String else {
                state = .result("LocalBook is not in the App Store yet; builds come through TestFlight.", nil)
                return
            }
            let page = (first["trackViewUrl"] as? String).flatMap(URL.init(string:))
            if Self.isNewer(latest, than: AppVersion.short) {
                state = .result("Version \(latest) is in the App Store.", page)
            } else {
                state = .result("You have the newest version, \(AppVersion.short).", nil)
            }
        } catch {
            state = .result("The App Store could not be reached: \(error.localizedDescription)", nil)
        }
    }

    /// 3.0.1 is newer than 3.0.0; missing parts count as zero.
    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ s: String) -> [Int] { s.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 } }
        var x = parts(a), y = parts(b)
        while x.count < 3 { x.append(0) }
        while y.count < 3 { y.append(0) }
        return x.lexicographicallyPrecedes(y) == false && x != y
    }
}

// MARK: - views

/// Settings › General, at the top: the version, What's New and Check for Updates.
struct AboutSection: View {
    @State private var updates = UpdateCheck()

    var body: some View {
        Section {
            LabeledContent("Version", value: AppVersion.line + (AppVersion.isTestFlight ? " · TestFlight" : ""))
            HStack {
                Text("What this LocalBook does, what moved and what is on the way.").foregroundStyle(.secondary)
                Spacer()
                Button("What's New…") { NotificationCenter.default.post(name: .showWhatsNew, object: nil) }
            }
            HStack(alignment: .firstTextBaseline) {
                switch updates.state {
                case .idle:
                    Text("Updates arrive through TestFlight and, later, the App Store.").foregroundStyle(.secondary)
                case .checking:
                    ProgressView().controlSize(.small)
                    Text("Checking…").foregroundStyle(.secondary)
                case .result(let line, _):
                    Text(line).foregroundStyle(.secondary)
                }
                Spacer()
                if case .result(_, let url?) = updates.state {
                    Button(AppVersion.isTestFlight ? "Open TestFlight" : "Open App Store") { NSWorkspace.shared.open(url) }
                }
                Button("Check for Updates") { Task { await updates.check() } }.disabled(updates.state == .checking)
            }
        } header: { Text("LocalBook") }
    }
}

/// Settings › Library, at the top: one light, the checks, a repair beside each that needs one, and the report.
struct HealthSection: View {
    @Environment(AppModel.self) private var model
    @State private var savedReport: URL?

    private var health: LibraryHealth { model.libraryHealth }

    var body: some View {
        Section {
            HStack(spacing: 8) {
                Circle().fill(health.overall.color).frame(width: 10, height: 10)
                Text(health.word).fontWeight(.medium)
                Spacer()
                if health.running || health.repairing { ProgressView().controlSize(.small) }
                Button("Check Again") { Task { await health.run(model: model) } }.disabled(health.running)
                Button("Save Report…") {
                    if let url = health.saveReport(model: model) { savedReport = url; NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }
            }
            ForEach(health.checks) { check in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Circle().fill(check.status.color).frame(width: 8, height: 8).padding(.top, 1)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(check.title)
                        Text(check.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    if let repair = check.repair {
                        Button(repair.label) { Task { await health.repair(repair, model: model) } }
                            .controlSize(.small).disabled(health.repairing)
                    }
                }
            }
            if !health.repairLine.isEmpty {
                Text(health.repairLine).font(.callout).foregroundStyle(.secondary)
            }
        } header: { Text("Health") } footer: {
            Text((health.checkedAt.map { "Checked \(LibraryHealth.ago($0)). " } ?? "")
                 + "A report holds these checks, the versions, the models and the last lines of the app's trace, never the text of a notebook; attach it when you report a problem.")
        }
        .task { await health.run(model: model) }
    }
}

/// One line at the foot of the sidebar: a coloured dot and a word. Green "Healthy" when the library opened clean, the
/// models are here and loaded, the phone link listens and nothing is pending; otherwise the first thing that is off.
/// A sync in flight or an indexing pass shows as such. Never a word about pairing: a library on this Mac is home.
struct HealthLight: View {
    @Environment(AppModel.self) private var model
    @State private var showing = false
    private let clock = Timer.publish(every: 120, on: .main, in: .common).autoconnect()

    private var state: (color: Color, word: String, detail: String) {
        let library = model.library
        let health = model.libraryHealth
        if model.paired, case .syncing(let line) = library.syncState { return (.yellow, "Syncing…", line) }
        if let line = library.indexingLine { return (.yellow, "Indexing…", line + "\nNotebooks answer as their passages come in.") }
        if case .failed(let why) = library.syncState {
            if model.paired, why == LibraryModel.problemMacAway { return (.orange, "Mac not reachable", why) }
            return (.red, "Library problem", why)
        }
        switch health.overall {
        case .good, .note: return (.green, health.word, health.summary)
        case .warn: return (.orange, health.word, health.summary)
        case .bad: return (.red, health.word, health.summary)
        }
    }

    var body: some View {
        let s = state
        Button { showing.toggle() } label: {
            HStack(spacing: 6) {
                Circle().fill(s.color).frame(width: 8, height: 8)
                Text(s.word).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(s.detail)
        .popover(isPresented: $showing, arrowEdge: .top) { popover(s) }
        .task { await model.libraryHealth.run(model: model) }
        .onReceive(clock) { _ in Task { await model.libraryHealth.run(model: model) } }
        .onReceive(NotificationCenter.default.publisher(for: .librarySynced)) { _ in Task { await model.libraryHealth.run(model: model) } }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(s.word). \(s.detail)")
    }

    private func popover(_ s: (color: Color, word: String, detail: String)) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) { Circle().fill(s.color).frame(width: 10, height: 10); Text(s.word).font(.headline) }
            ForEach(model.libraryHealth.checks) { check in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Circle().fill(check.status.color).frame(width: 7, height: 7)
                    Text(check.title).font(.callout)
                    Spacer()
                    Text(check.status >= .warn ? check.detail : "").font(.caption).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.trailing)
                }
            }
            HStack {
                Button("Open Health") { showing = false; SettingsOpener.open("library") }.controlSize(.small)
                if model.paired { Button("Sync Now") { showing = false; model.syncNow() }.controlSize(.small) }
                Spacer()
            }
            .padding(.top, 2)
        }
        .padding(12)
        .frame(minWidth: 260, maxWidth: 360, alignment: .leading)
    }
}
