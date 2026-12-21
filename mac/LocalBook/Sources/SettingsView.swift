import AppKit
import Combine
import LocalBookCore
import LocalBookEngines
import SwiftUI

/// Settings, one tab per subject: six for everyone, and Diagnostics only while Developer tools (General, at the bottom) is
/// on. Nothing a tester sees is a test, a gate or a fixture; those live behind the switch (settings cleanup, 2026-12-08).
struct SettingsView: View {
    @AppStorage("developerTools") private var developerTools = false
    /// Which tab is open; a repair button or the health light sets it before opening the window (`SettingsOpener`).
    @AppStorage(SettingsOpener.tabKey) private var tab = "general"

    var body: some View {
        TabView(selection: $tab) {
            Tab("General", systemImage: "gear", value: "general") { GeneralSettings() }
            Tab("Sync", systemImage: "arrow.triangle.2.circlepath", value: "sync") { SyncSettings() }
            Tab("Models", systemImage: "cpu", value: "models") { LLMStudioView() }
            Tab("Library", systemImage: "books.vertical", value: "library") { LibrarySettings() }
            Tab("Agents", systemImage: "person.2", value: "agents") { AgentsSettings() }
            Tab("Security", systemImage: "lock", value: "security") { SecuritySettings() }
            if developerTools {
                Tab("Diagnostics", systemImage: "stethoscope", value: "diagnostics") { DiagnosticsSettings() }
            }
        }
        .scenePadding()
        .frame(width: 680, height: 560)
    }
}

/// Settings › General: the voices, how LocalBook behaves while its window is closed, and the Developer tools switch.
/// Answer length lives on the Ask bar, where it is used (one home per choice); the tone note in front of every answer
/// is always on, so it is not a setting ("Ask, then adjust", 2026-12-01).
struct GeneralSettings: View {
    var body: some View {
        Form {
            AboutSection()
            ReadAloudSettings()
            StudioVoiceSettings()
            BackgroundSettings()
            DeveloperToolsSection()
        }
        .formStyle(.grouped)
    }
}

/// The one switch that brings the Diagnostics tab and the Models › Lab segment back, the way Safari keeps its developer
/// features under Advanced. Off for everyone by default; runs and reports are kept either way.
struct DeveloperToolsSection: View {
    @AppStorage("developerTools") private var developerTools = false

    var body: some View {
        Section {
            Toggle("Developer tools", isOn: $developerTools)
        } footer: {
            Text("Adds a Diagnostics tab (the research bench, maintenance, compute, logs) and the Lab segment in Models, where any model on this Mac goes through the same course and runs are compared. Off by default.")
        }
    }
}

/// The two podcast hosts and the video narrator, chosen once here and never in a make sheet.
struct StudioVoiceSettings: View {
    @AppStorage("studio.voiceA") private var voiceA = "bf_emma"
    @AppStorage("studio.voiceB") private var voiceB = "bm_george"
    @AppStorage("studio.narrator") private var narrator = "bf_emma"

    var body: some View {
        Section("Studio voices") {
            StudioVoicePicker("Host \(StudioEngine.hostNames[0])", selection: $voiceA)
            StudioVoicePicker("Host \(StudioEngine.hostNames[1])", selection: $voiceB)
            StudioVoicePicker("Video narrator", selection: $narrator)
            Text("Audio overviews are a conversation between the two hosts; video explainers are read by the narrator.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }
}

/// The voice and speed Read Aloud uses, with a line to hear it. Shared with the phone through the same defaults keys.
struct ReadAloudSettings: View {
    @AppStorage("readAloudVoice") private var voice = ReadAloudVoice.standard.id
    @AppStorage("readAloudSpeed") private var speed = 1.0
    @State private var reader = ReadAloud()

    var body: some View {
        Section("Read aloud") {
            Picker("Voice", selection: $voice) {
                ForEach(ReadAloudVoice.Accent.allCases, id: \.self) { accent in
                    Section(accent == .american ? "American" : "British") {
                        ForEach(ReadAloudVoice.all.filter { $0.accent == accent }) { v in
                            Text("\(v.name) · \(v.feminine ? "woman" : "man")").tag(v.id)
                        }
                    }
                }
            }
            .onChange(of: voice) { _, _ in if reader.isActive { reader.start(ReadAloudVoice.sampleLine) } }
            HStack {
                Slider(value: $speed, in: 0.7...1.3, step: 0.05) { Text("Speed") }
                Text(speed.formatted(.number.precision(.fractionLength(2))) + "×").monospacedDigit().foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
            }
            HStack {
                Button(reader.isActive ? "Stop" : "Hear it") { if reader.isActive { reader.stop() } else { reader.start(ReadAloudVoice.sampleLine) } }
                if reader.state == .preparing { ProgressView().controlSize(.small) }
                if case .failed(let why) = reader.state { Text(why).font(.caption).foregroundStyle(.orange) }
            }
            Text("Heart comes with the app; another voice is fetched the first time it speaks, then kept. The iPhone app uses the same voice.")
                .font(.callout).foregroundStyle(.secondary)
        }
        .onDisappear { reader.stop() }
    }
}

/// Settings › Sync. Two directions over one link: this Mac as a copy of another Mac's library (the old app's or a
/// Swift one: `MacLink`, the phone's side of the link), and this Mac as the host other devices copy from
/// (`PhoneHost`: the iPhone and other Macs). Mac-to-Mac sync is the second Mac pairing like a phone; which Mac runs
/// the agents' schedules is `SyncRole`.
struct SyncSettings: View {
    @Environment(AppModel.self) private var model
    @State private var confirmForget = false
    @State private var confirmKeep = false
    @State private var unsent = 0
    @State private var showPairing = false

    private var library: LibraryModel { model.library }
    @State private var pending = 0

    var body: some View {
        Form {
            Section {
                if model.paired, let mac = MacLink.paired {
                    LabeledContent("Paired with", value: mac.name)
                    LabeledContent("Its address", value: "\(mac.host):\(mac.syncPort)")
                    LabeledContent("This Mac", value: PhoneIdentity.deviceName)
                    LabeledContent("Pairing key", value: PhoneIdentity.keyIsHardware ? "Secure Enclave" : "Software")
                } else {
                    Text("Not paired: this Mac holds its own library, and the devices below copy from it. To make this Mac a copy of another Mac's library instead, pair with that Mac.").foregroundStyle(.secondary)
                    Button("Pair with a Mac…") { showPairing = true }
                }
            } header: { Text("The Mac that holds your library") } footer: {
                Text("A second Mac pairs with the first the way the iPhone does (that Mac: Let a device pair with this one), copies the notebooks it is given over your own network, and sends its notes, Studio items and edits back. Only what changed moves, in either direction.")
                    .font(.footnote)
            }
            PhoneHostSections()
            Section {
                if model.paired {
                    Toggle("Run the agents' schedules on this Mac too", isOn: Binding(get: { model.companionRunsSchedules }, set: { model.companionRunsSchedules = $0 }))
                }
                Text(SyncRole.line(role: model.syncRole, companionOptedIn: model.companionRunsSchedules)).font(.callout).foregroundStyle(.secondary)
            } header: { Text("Agent schedules") }
            if model.paired {
                Section("On this Mac") {
                    LabeledContent("Notebooks", value: "\(library.notebooks.count)")
                    LabeledContent("Passages", value: "\(library.chunkCount)")
                    HStack {
                        Text(syncLine).font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        Button("Sync Now") { model.syncNow() }.disabled(isSyncing)
                    }
                    if pending > 0 {
                        Text("\(pending) change\(pending == 1 ? "" : "s") made here \(pending == 1 ? "is" : "are") waiting for your paired Mac; \(pending == 1 ? "it goes" : "they go") over the next time it can be reached.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    if let problem = library.editProblem { Text(problem).font(.callout).foregroundStyle(.orange) }
                }
                Section {
                    Button("Forget the pairing, keep the library here") { confirmKeep = true }
                    Button("Remove this Mac and delete the library from this Mac…", role: .destructive) {
                        Task { unsent = await library.unsentNoteCount(); confirmForget = true }
                    }
                } footer: {
                    Text("Questions are searched and answered on this Mac. Nothing about them is sent to the paired Mac or anywhere else. The library is a copy of what that Mac chose to share.")
                        .font(.footnote)
                }
            }
        }
        .formStyle(.grouped)
        .task(id: library.syncState) { pending = await library.pendingEditCount() }
        .sheet(isPresented: $showPairing) { PairingSheet(model: model) }
        .confirmationDialog("Forget the pairing?", isPresented: $confirmKeep, titleVisibility: .visible) {
            Button("Forget pairing, keep library") { model.forgetPairingKeepingLibrary() }
        } message: {
            Text("The copy of your library stays and keeps answering; this Mac holds its own library from now on and stops syncing with the paired Mac. Pair again any time.")
        }
        .confirmationDialog("Remove this Mac?", isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Remove and delete library", role: .destructive) { Task { await model.forgetMac() } }
        } message: {
            Text("The copy of your library on this Mac is deleted\(unsent > 0 ? ", including \(unsent) note\(unsent == 1 ? "" : "s") made here that haven't reached the paired Mac yet" : ""). You can pair again any time.")
        }
    }

    private var isSyncing: Bool { if case .syncing = library.syncState { return true } else { return false } }

    private var syncLine: String {
        switch library.syncState {
        case .syncing(let line): line
        case .failed(let why): "Sync failed: \(why)"
        case .idle: library.lastSyncLine
        }
    }
}

/// This Mac as the host of the phone link: pair an iPhone, see the devices paired, choose which notebooks they get.
struct PhoneHostSections: View {
    @Environment(AppModel.self) private var model
    @State private var now = Date()
    @State private var forgetting: PairedPhone?
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var host: PhoneHostController { model.phoneHost }

    var body: some View {
        Group {
        Section {
            HStack(spacing: 8) {
                Circle().fill(statusColor).frame(width: 8, height: 8)
                Text(statusLine).font(.callout).foregroundStyle(.secondary)
                Spacer()
                if host.pairingOpen {
                    Button("Close") { Task { await host.closePairing() } }
                } else {
                    Button("Let a device pair with this one") { Task { await host.openPairing() } }
                }
            }
            if host.pairingOpen, let until = host.pairingOpenUntil {
                let left = max(0, Int(until.timeIntervalSince(now)))
                Text("Open for \(left / 60):\(String(format: "%02d", left % 60)). On the iPhone: Find my Mac; on another Mac: Settings › Sync › Pair with a Mac…; then choose “\(PhoneIdentity.deviceName)”."
                     + (host.addresses.isEmpty ? "" : " Its address, if the phone does not find it: \(host.addresses.joined(separator: ", "))."))
                    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(host.requests) { request in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(request.name) shows this code?").font(.callout)
                        Text(request.code).font(.system(size: 28, weight: .bold, design: .monospaced))
                    }
                    Spacer()
                    Button("Not mine") { Task { await host.reject(request) } }
                    Button("Codes match") { Task { await host.confirm(request) } }.buttonStyle(.borderedProminent)
                }
            }
            if let problem = host.problem { Text(problem).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            ForEach(host.phones) { phone in
                HStack {
                    Image(systemName: phone.deviceId.hasPrefix("mac-") ? "laptopcomputer" : "iphone")
                    Text(phone.name)
                    Spacer()
                    Text(lastSeen(phone)).font(.footnote).foregroundStyle(.secondary)
                    Button("Forget") { forgetting = phone }
                }
            }
        } header: { Text("Devices paired with this Mac") } footer: {
            Text("Paired devices (iPhones and other Macs) copy the notebooks below over your own network and send their notes, Studio items and edits back here. Nothing goes to the cloud.")
                .font(.footnote)
        }
        if !model.library.notebooks.isEmpty {
            Section {
                ForEach(model.library.notebooks) { nb in
                    Toggle(nb.title, isOn: Binding(get: { !host.keptLocal.contains(nb.id) },
                                                   set: { on in Task { await host.setSynced(nb.id, on) } }))
                }
            } header: { Text("Synced to paired devices") } footer: {
                Text("Off: kept on this Mac only.").font(.footnote)
            }
        }
        }
        .onReceive(clock) { now = $0 }
        .task { await host.refresh() }
        .alert("Forget \(forgetting?.name ?? "this device")?", isPresented: Binding(get: { forgetting != nil }, set: { if !$0 { forgetting = nil } })) {
            Button("Forget", role: .destructive) { if let p = forgetting { Task { await host.forget(p) } }; forgetting = nil }
            Button("Cancel", role: .cancel) { forgetting = nil }
        } message: { Text("It can no longer sync with this Mac until it pairs again. Its own copy of the library stays on it.") }
    }

    private var statusColor: Color {
        switch host.status { case .listening: .green; case .off: .gray; case .failed: .orange }
    }

    private var statusLine: String {
        switch host.status {
        case .listening: host.phones.isEmpty ? "Ready for your iPhone or another Mac to pair" : "Listening for \(host.phones.count) paired device\(host.phones.count == 1 ? "" : "s")"
        case .off: "Not listening"
        case .failed(let why): "Phone link off: \(why)"
        }
    }

    private func lastSeen(_ phone: PairedPhone) -> String {
        guard let at = phone.lastSeen else { return "Paired \(phone.pairedAt.formatted(date: .abbreviated, time: .omitted))" }
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .short
        return "Seen \(f.localizedString(for: at, relativeTo: Date()))"
    }
}

/// Settings › Library: the app's health with its repairs, what is on this Mac and the folders it watches. The deeper
/// commands (re-index everything made here) are in Diagnostics, behind Developer tools; the image model is chosen in
/// Models › Browse.
struct LibrarySettings: View {
    @Environment(AppModel.self) private var model
    @State private var counts = LibraryStore.Counts()
    @State private var folders: [LibraryStore.WatchedFolder] = []
    @State private var busy = false
    @State private var status = ""

    private var library: LibraryModel { model.library }

    var body: some View {
        Form {
            HealthSection()
            Section("On this Mac") {
                LabeledContent("Notebooks", value: "\(counts.notebooks)")
                LabeledContent("Sources", value: "\(counts.sources)")
                LabeledContent("Passages", value: "\(counts.chunks)")
                HStack {
                    Text("Data folder").foregroundStyle(.secondary)
                    Spacer()
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([AppFolders.base]) }
                }
            }
            PicturesSection()
            Section {
                if folders.isEmpty {
                    Text("No folders yet. A watched folder is read every five minutes; new and changed files become sources of its notebook. Nothing in the folder is ever written.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                ForEach(folders) { f in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(URL(filePath: f.path).lastPathComponent).fontWeight(.medium)
                            Text(f.path).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            Text("→ \(notebookTitle(f.notebookId))\(f.recursive ? ", with subfolders" : "") · \(lastScan(f))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Scan Now") { run { _ = await library.scan(f) { s in status = s } } }.disabled(busy)
                        Button("Stop Watching") { run { await library.unwatchFolder(f.id) } }.disabled(busy)
                    }
                }
                if busy || !status.isEmpty {
                    HStack(spacing: 8) {
                        if busy { ProgressView().controlSize(.small) }
                        Text(status).font(.callout).foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Spacer()
                    Button("Add Folder…") { NotificationCenter.default.post(name: .watchFolder, object: nil) }
                }
            } header: { Text("Watched folders") }
        }
        .formStyle(.grouped)
        .task { await reload() }
        .onReceive(NotificationCenter.default.publisher(for: .librarySynced)) { _ in Task { await reload() } }
    }

    private func reload() async {
        guard let store = library.store else { return }
        counts = await store.counts()
        folders = await store.watchedFolders()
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

    private func notebookTitle(_ id: String) -> String { library.notebooks.first { $0.id == id }?.title ?? "a notebook that is gone" }

    private func lastScan(_ f: LibraryStore.WatchedFolder) -> String {
        guard let at = f.lastScan, let date = ISO8601DateFormatter().date(from: at) else { return "not scanned yet" }
        return "last scan \(date.formatted(.relative(presentation: .named))): \(f.lastReport ?? "")"
    }
}


/// Settings › Library › Pictures in documents: what the background pass is doing, and a way to run it over every
/// PDF, deck and Word file that was never looked at (sources that arrived before this build, or while the answer
/// model could not look).
struct PicturesSection: View {
    @Environment(AppModel.self) private var model
    @State private var queued: Int?

    var body: some View {
        Section {
            Text("Figures, charts and text in pictures inside PDFs, slide decks and Word files become passages of their source. The text in a picture is read here; figures and charts are described by the answer model when it can look at pictures, one at a time, never while an answer is being written.")
                .font(.callout).foregroundStyle(.secondary)
            if !model.library.answerModelSeesImages {
                Label("The answer model cannot look at pictures yet, so only the text in them is read.", systemImage: "eye.slash")
                    .font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                if let line = model.library.pictureWork.values.first {
                    ProgressView().controlSize(.small)
                    Text(line).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                } else if let queued {
                    Text(queued == 0 ? "Every source has been looked at." : "\(queued) source\(queued == 1 ? "" : "s") queued.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Describe Pictures in All Sources") { Task { queued = await model.library.schedulePendingPictures() } }
            }
        } header: { Text("Pictures in documents") }
    }
}
