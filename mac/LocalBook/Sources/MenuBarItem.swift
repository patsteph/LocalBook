import AppKit
import Carbon.HIToolbox
import LocalBookCore
import LocalBookEngines
import SwiftUI

// The menu bar item (flight 13, 2026-12-03): the old app's tray was a health dashboard (alive, models, tokens, sync
// state, a kill switch) and flight 8's item was an agent remote (three Now buttons, a count, Lock). Patrick asked for
// both, plus what neither had: a quick Ask and a quick note from any app, and the meeting recorder. So the item is a
// small window, not a menu: a health dot and one activity line, the status rows (models, sync, agents, backup, local
// API), an Ask field, the capture and record buttons, the agents' Now buttons, and the way back into the app.
// The icon is the app icon's quiet fan as a template image; it gives way to a waveform with the clock while a meeting
// records, to the sync arrows while a sync runs, to a lock while the lock is on, and carries the percentage while a
// model downloads.

// MARK: - What the item knows

/// One thing the app is doing right now, or nothing: the first line of the item and the shape of its icon.
struct MenuBarActivity: Equatable {
    var line: String
    /// An SF Symbol to show instead of the LocalBook glyph, or nil for the glyph.
    var symbol: String?
    /// A few characters beside the icon: the recording clock, a download percentage.
    var badge: String?
    var busy: Bool
}

extension AppModel {
    enum Health { case ready, busy, attention, locked, waiting }

    /// m:ss for a recording.
    nonisolated static func clock(_ t: Double) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }

    /// The one activity worth the first line, by how much it matters to the person: a recording first (it is theirs,
    /// and it is running), then the answer being written, files being added, models coming down, a sync, the agents.
    var activity: MenuBarActivity? {
        if meeting.phase == .recording {
            let c = Self.clock(meeting.elapsed)
            return MenuBarActivity(line: "Recording \(c)", symbol: "waveform", badge: c, busy: true)
        }
        if meeting.phase == .working {
            return MenuBarActivity(line: meeting.step.isEmpty ? "Writing up the meeting…" : meeting.step, symbol: nil, badge: nil, busy: true)
        }
        if library.answering {
            let name = selectedNotebook?.title ?? "the notebook"
            return MenuBarActivity(line: "Answering in “\(name)”…", symbol: nil, badge: nil, busy: true)
        }
        if intake.working {
            let line = intake.total > 1 ? "Adding \(intake.done + 1) of \(intake.total)…" : (intake.status.isEmpty ? "Adding to the notebook…" : intake.status)
            return MenuBarActivity(line: line, symbol: nil, badge: nil, busy: true)
        }
        if let imagery, case .downloading(let p, _) = imagery.state {
            let pct = "\(Int(p * 100))%"
            return MenuBarActivity(line: "Downloading \(imagery.name) \(pct)", symbol: nil, badge: pct, busy: true)
        }
        switch library.answerModelState {
        case .downloading(let p):
            let pct = "\(Int(p * 100))%"
            return MenuBarActivity(line: "Downloading the answer model \(pct)", symbol: nil, badge: pct, busy: true)
        case .loading:
            return MenuBarActivity(line: "Loading the answer model…", symbol: nil, badge: nil, busy: true)
        default: break
        }
        if case .preparing = library.searchState {
            return MenuBarActivity(line: "Preparing search…", symbol: nil, badge: nil, busy: true)
        }
        if case .syncing(let line) = library.syncState {
            return MenuBarActivity(line: line, symbol: "arrow.triangle.2.circlepath", badge: nil, busy: true)
        }
        if let s = Agents.correspondent.status { return MenuBarActivity(line: "Mail: \(s)", symbol: nil, badge: nil, busy: true) }
        if let s = Agents.collector.status.values.first { return MenuBarActivity(line: "Collector: \(s)", symbol: nil, badge: nil, busy: true) }
        if let s = Agents.people.status.values.first { return MenuBarActivity(line: "People: \(s)", symbol: nil, badge: nil, busy: true) }
        if Agents.curator.working { return MenuBarActivity(line: Agents.curator.status.isEmpty ? "Curator working…" : "Curator: \(Agents.curator.status)", symbol: nil, badge: nil, busy: true) }
        if let topic = Agents.research.running { return MenuBarActivity(line: "Researching “\(topic)”…", symbol: nil, badge: nil, busy: true) }
        if backup.working { return MenuBarActivity(line: backup.statusLine.isEmpty ? "Backing up…" : backup.statusLine, symbol: nil, badge: nil, busy: true) }
        return nil
    }

    /// The first line when nothing is running: the same judgement as the window subtitle, without insisting on a
    /// pairing (a library moved over from the old app is just as ready).
    var idleLine: String {
        if lock.locked { return "Locked" }
        if case .failed(let why) = library.syncState {
            return why == LibraryModel.problemMacAway ? "Mac not reachable, showing local copy" : "Library problem: \(why)"
        }
        if case .failed = library.searchState { return "Search model needs attention" }
        if case .failed = library.answerModelState { return "Answer model needs attention" }
        if library.notebooks.isEmpty { return paired ? "Waiting for the first notebook" : "Not paired with a Mac" }
        return ready ? "Ready" : "Getting ready"
    }

    var health: Health {
        if lock.locked { return .locked }
        if activity != nil { return .busy }
        if case .failed = library.syncState { return .attention }
        if case .failed = library.searchState { return .attention }
        if case .failed = library.answerModelState { return .attention }
        if let imagery, case .failed = imagery.state { return .attention }
        return ready ? .ready : .waiting
    }

    /// Items waiting for the person: mail the Correspondent is unsure about, pages the Collector queued.
    var approvalsWaiting: Int { Agents.correspondent.state.queue.count + Agents.collector.pendingTotal }

    // MARK: the status rows

    struct StatusRow: Identifiable {
        let symbol: String
        let title: String
        let lines: [String]
        var id: String { title }
    }

    nonisolated static func when(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
        if abs(date.timeIntervalSinceNow) < 6 * 24 * 3_600 { return date.formatted(.dateTime.weekday(.abbreviated).hour().minute()) }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private func modelsRow() -> StatusRow {
        var lines: [String] = []
        let answer: String
        switch library.answerModelState {
        case .ready: answer = "ready"
        case .loading: answer = "loading"
        case .downloading(let p): answer = "downloading \(Int(p * 100))%"
        case .failed: answer = "failed"
        case .idle: answer = "not loaded"
        }
        lines.append("Answer: \(AnswerModels.shortName(AnswerModels.chosenId)) · \(answer)")
        let search: String
        switch library.searchState {
        case .ready: search = "ready"
        case .preparing: search = "preparing"
        case .failed: search = "failed"
        case .notReady: search = "not loaded"
        }
        var second = "Search \(search)"
        if let imagery {
            switch imagery.state {
            case .ready: second += " · Pictures: \(imagery.name)"
            case .downloading(let p, _): second += " · Pictures: \(imagery.name) \(Int(p * 100))%"
            case .failed: second += " · Pictures: \(imagery.name) failed"
            case .absent: second += " · Pictures: \(imagery.name) not yet"
            }
        }
        lines.append(second)
        return StatusRow(symbol: "cpu", title: "Models", lines: lines)
    }

    private func syncRow() -> StatusRow {
        var lines: [String] = []
        if paired {
            lines.append(library.lastSyncLine)
        } else {
            lines.append("This Mac holds the library")
        }
        let n = phoneHost.phones.count
        var devices = n == 0 ? "No paired devices" : "\(n) paired device\(n == 1 ? "" : "s")"
        if case .failed(let why) = phoneHost.status { devices += " · link failed: \(why)" }
        else if !phoneHost.isListening { devices += " · not listening" }
        lines.append(devices)
        return StatusRow(symbol: "arrow.triangle.2.circlepath", title: "Sync", lines: lines)
    }

    private func agentsRow() -> StatusRow {
        var lines: [String] = []
        let collectorNotebooks = CollectorStore.notebooks()
        if !collectorNotebooks.isEmpty {
            let next = collectorNotebooks.compactMap { Agents.collector.state($0).nextRun() }.min()
            let n = collectorNotebooks.count
            var line = "Collector: \(n) notebook\(n == 1 ? "" : "s")"
            if !Agents.collector.running.isEmpty { line += " · running" }
            else if let next { line += next <= Date() ? " · due now" : " · next \(Self.when(next))" }
            else { line += " · manual" }
            lines.append(line)
        }
        let accounts = Agents.correspondent.state.accounts.filter(\.enabled)
        if !accounts.isEmpty {
            var line = "Mail: \(accounts.count) inbox\(accounts.count == 1 ? "" : "es")"
            if let last = accounts.compactMap(\.lastPolledAt).max() { line += " · checked \(Self.when(last))" } else { line += " · not checked yet" }
            lines.append(line)
        }
        let peopleNotebooks = PeopleStore.notebooks()
        if !peopleNotebooks.isEmpty {
            let members = peopleNotebooks.reduce(0) { $0 + Agents.people.config($1).members.count }
            var line = "People: \(members) profile\(members == 1 ? "" : "s")"
            if let last = peopleNotebooks.compactMap({ Agents.people.config($0).lastCollectionRun }).max() { line += " · read \(Self.when(last))" }
            lines.append(line)
        }
        if !Agents.schedulesRunHere { lines.append("Schedules run on the paired Mac") }
        if lines.isEmpty { lines.append("No agents set up yet") }
        return StatusRow(symbol: "person.2", title: "Agents", lines: lines)
    }

    private func keepingRow() -> StatusRow {
        var lines: [String] = []
        if let last = backup.lastBackup {
            lines.append("Backup \(last.formatted(.relative(presentation: .named)))" + (backup.daily ? " · daily" : ""))
        } else {
            lines.append(backup.folder == nil ? "No backup folder yet" : "No backup yet")
        }
        switch localAPI.status {
        case .listening:
            let k = localAPI.keys.count
            lines.append("Local API on \(localAPI.address) · \(k) key\(k == 1 ? "" : "s")")
        case .failed(let why): lines.append("Local API failed: \(why)")
        case .off: lines.append("Local API off")
        }
        return StatusRow(symbol: "externaldrive", title: "Keeping", lines: lines)
    }

    var statusRows: [StatusRow] { [modelsRow(), syncRow(), agentsRow(), keepingRow()] }

    // MARK: ways in

    /// The main window, forward: the one that is open, or a new one through the scene (the menu bar window and the
    /// main window both hand their `openWindow` over), or, with neither, the app's own link, which SwiftUI answers by
    /// opening the first window group.
    func showMainWindow() {
        NSApp.activate()
        if let w = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true && $0.isVisible }) {
            w.makeKeyAndOrderFront(nil); return
        }
        if let openMainWindow { openMainWindow(); return }
        if let url = URL(string: "localbook://open") { NSWorkspace.shared.open(url) }
    }

    /// A question from the menu bar or the quick panel: the notebook it names comes on screen, then the Ask view
    /// sends it (the per-notebook conversation rule holds: the question lands in that notebook's own chat).
    func quickAsk(_ question: String, notebook: String?) {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        if let notebook, library.scopeToNotebook != notebook, !library.answering {
            library.scopeToNotebook = notebook
            UserDefaults.standard.set(notebook, forKey: "lastNotebook")
        }
        syncSelectionToScope()
        pendingQuestion = q
        showAsk()
        showMainWindow()
    }

    /// A note typed into the quick panel, saved without opening the window: the first line is its title.
    func quickNote(_ text: String, notebook: String) async -> String? {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return nil }
        let heading = String(body.split(separator: "\n").first?.prefix(80) ?? "Note")
        do {
            await library.waitForSearch()
            try await library.addNote(notebook: notebook, title: heading, text: body)
            NotificationCenter.default.post(name: .librarySynced, object: nil)
            return nil
        } catch { return error.localizedDescription }
    }

    /// What is on the clipboard, into a notebook, the way a drop goes (files, links, text).
    func pasteToNotebook(_ notebook: String) -> Bool {
        intake.take(pasteboard: .general, notebook: notebook, library: library)
    }
}

// MARK: - The icon

/// The glyph in the menu bar: the quiet fan, or the shape of what is happening.
struct MenuBarLabel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let activity = model.activity
        HStack(spacing: 4) {
            if model.lock.locked {
                Image(systemName: "lock.fill")
            } else if let symbol = activity?.symbol {
                Image(systemName: symbol)
            } else {
                Image("MenuBarIcon")
            }
            if let badge = activity?.badge { Text(badge).monospacedDigit() }
        }
        .accessibilityLabel("LocalBook: \(activity?.line ?? model.idleLine)")
    }
}

// MARK: - The window under the icon

struct MenuBarPanel: View {
    static let keepRunningKey = "LocalBook.keepRunningInMenuBar"
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var question = ""
    @State private var pasted: String?
    @FocusState private var asking: Bool

    private var notebookTitle: String { model.selectedNotebook?.title ?? "a notebook" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if model.lock.locked {
                // The lock covers the item too: nothing of the library shows until Touch ID says so.
                lockedBlock
            } else {
                statusBlock
                MenuBarRule()
                askBlock
                MenuBarRule()
                agentsBlock
            }
            MenuBarRule()
            footer
        }
        .frame(width: 340)
        .onAppear { model.openMainWindow = { [openWindow] in openWindow(id: "main") } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image("MenuBarIcon").font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                Text("LocalBook").font(.headline)
                Text(model.activity?.line ?? model.idleLine).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            HealthDot(health: model.health)
        }
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 8)
    }

    private var lockedBlock: some View {
        HStack {
            Text("The agents keep working behind the lock.").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button { Task { await model.lock.unlock() } } label: { Label("Unlock", systemImage: "touchid") }
                .controlSize(.small).disabled(model.lock.checking)
        }
        .padding(.horizontal, 14).padding(.bottom, 10)
    }

    private var statusBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(model.statusRows) { row in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: row.symbol).font(.caption).foregroundStyle(.secondary).frame(width: 14)
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(row.lines.enumerated()), id: \.offset) { _, line in
                            Text(line).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                    }
                }
            }
            if model.approvalsWaiting > 0 {
                Button {
                    model.selection = Agents.correspondent.state.queue.isEmpty ? .collector : .correspondent
                    model.showMainWindow()
                } label: {
                    Label("\(model.approvalsWaiting) waiting for your approval", systemImage: "tray.full")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.plain).foregroundStyle(Color.accentColor).padding(.top, 2)
            }
        }
        .padding(.horizontal, 14).padding(.bottom, 10)
    }

    private var askBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "text.bubble").foregroundStyle(.secondary)
                TextField("Ask “\(notebookTitle)”…", text: $question)
                    .textFieldStyle(.plain)
                    .focused($asking)
                    .onSubmit { ask() }
                    .disabled(model.lock.locked || model.library.notebooks.isEmpty)
                if !question.isEmpty {
                    Button { ask() } label: { Image(systemName: "arrow.up.circle.fill").font(.title3) }
                        .buttonStyle(.plain).foregroundStyle(Color.accentColor)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            HStack(spacing: 8) {
                MenuBarButton("New Note", symbol: "square.and.pencil") { QuickCapture.shared.show(.note) }
                    .disabled(model.lock.locked || model.library.notebooks.isEmpty)
                MenuBarButton(pasted ?? "Paste", symbol: "doc.on.clipboard") { paste() }
                    .disabled(model.lock.locked || model.currentNotebookId == nil || model.intake.working)
                recordButton
            }
            Text(model.library.notebooks.isEmpty ? "Ask, paste and record need a notebook first." : "Notes and pastes go to “\(notebookTitle)”. ⌃⌥L asks, ⌃⌥N notes, from any app.")
                .font(.caption2).foregroundStyle(.tertiary).lineLimit(2)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    @ViewBuilder private var recordButton: some View {
        let m = model.meeting
        switch m.phase {
        case .recording:
            MenuBarButton("Stop \(AppModel.clock(m.elapsed))", symbol: "stop.circle.fill", tint: .red) {
                Task { await m.stopRecording() }
                model.selection = .meetings
                model.showMainWindow()
            }
        case .idle:
            MenuBarButton("Record", symbol: "record.circle", tint: .red) { Task { await m.start() } }
                .disabled(model.lock.locked || model.library.notebooks.isEmpty)
        default:
            MenuBarButton("Meeting…", symbol: "waveform") { model.selection = .meetings; model.showMainWindow() }
        }
    }

    private var agentsBlock: some View {
        let mail = Agents.correspondent, collector = Agents.collector, people = Agents.people
        return HStack(spacing: 8) {
            MenuBarButton("Check Mail", symbol: "envelope") { Task { await mail.pollAll(library: model.library) } }
                .disabled(mail.state.accounts.isEmpty || model.lock.locked || !mail.running.isEmpty)
            MenuBarButton("Collect", symbol: "binoculars") {
                Task { for id in CollectorStore.notebooks() { if let nb = model.library.notebooks.first(where: { $0.id == id }) { await collector.collect(notebook: nb, library: model.library) } } }
            }
            .disabled(CollectorStore.notebooks().isEmpty || model.lock.locked || !collector.running.isEmpty)
            MenuBarButton("Profiles", symbol: "person.text.rectangle") {
                Task { for id in PeopleStore.notebooks() { if let nb = model.library.notebooks.first(where: { $0.id == id }) { await people.collectAll(notebook: nb, library: model.library) } } }
            }
            .disabled(PeopleStore.notebooks().isEmpty || model.lock.locked || !people.running.isEmpty)
            if model.paired {
                MenuBarButton("Sync", symbol: "arrow.triangle.2.circlepath") { model.syncNow() }
                    .disabled(model.lock.locked || model.activity?.symbol == "arrow.triangle.2.circlepath")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Button { model.showMainWindow() } label: { Label("Open LocalBook", systemImage: "macwindow") }
                .keyboardShortcut("o")
            Spacer()
            Button { NSApp.activate(); openSettings() } label: { Image(systemName: "gearshape") }
                .help("Settings (⌘,)").keyboardShortcut(",")
            if model.lock.enabled, !model.lock.locked {
                Button { model.lock.lockNow() } label: { Image(systemName: "lock") }.help("Lock LocalBook")
            }
            Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                .help("Quit LocalBook (⌘Q)").keyboardShortcut("q")
        }
        .buttonStyle(.plain)
        .font(.callout)
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private func ask() {
        let q = question
        guard !q.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        question = ""
        model.quickAsk(q, notebook: model.currentNotebookId)
    }

    private func paste() {
        guard let id = model.currentNotebookId else { return }
        pasted = model.pasteToNotebook(id) ? "Pasting…" : "Nothing to paste"
        Task { try? await Task.sleep(for: .seconds(2)); pasted = nil }
    }
}

/// The dot at the top right: green ready, blue busy, orange needs attention, grey locked or getting ready.
struct HealthDot: View {
    let health: AppModel.Health
    var body: some View {
        let color: Color = switch health {
        case .ready: .green
        case .busy: .blue
        case .attention: .orange
        case .locked, .waiting: .secondary
        }
        Circle().fill(color).frame(width: 9, height: 9)
            .accessibilityLabel(label)
    }
    private var label: String {
        switch health {
        case .ready: "Ready"; case .busy: "Working"; case .attention: "Needs attention"; case .locked: "Locked"; case .waiting: "Getting ready"
        }
    }
}

private struct MenuBarRule: View {
    var body: some View { Divider().padding(.horizontal, 14) }
}

/// A small pill button for the item's rows: symbol and word, quaternary fill, no border.
private struct MenuBarButton: View {
    let title: String
    let symbol: String
    var tint: Color?
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    init(_ title: String, symbol: String, tint: Color? = nil, action: @escaping () -> Void) {
        self.title = title; self.symbol = symbol; self.tint = tint; self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).foregroundStyle(tint ?? Color.primary)
                Text(title).lineLimit(1)
            }
            .font(.callout)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(.quaternary, in: Capsule())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.45)
    }
}

// MARK: - The quick panel (⌃⌥L to ask, ⌃⌥N for a note, from any app)

/// A small floating panel, like a search bar, that takes a question or a note for a notebook without bringing the
/// app forward: the note is saved from the panel; a question opens the window on that notebook with the answer.
@MainActor
final class QuickCapture {
    static let shared = QuickCapture()
    enum Mode: String, CaseIterable, Identifiable { case ask, note; var id: String { rawValue } }

    let state = QuickDraft()
    weak var model: AppModel?
    private var panel: NSPanel?
    private var observer: NSObjectProtocol?

    func show(_ mode: Mode) {
        guard let model else { return }
        if model.lock.locked { model.showMainWindow(); return }     // the lock screen first
        state.mode = mode
        state.saved = nil; state.problem = nil
        if state.notebook == nil || !model.library.notebooks.contains(where: { $0.id == state.notebook }) { state.notebook = model.currentNotebookId ?? model.library.notebooks.first?.id }
        if panel == nil { panel = makePanel(model: model) }
        guard let panel else { return }
        if let screen = NSScreen.main {
            let f = screen.visibleFrame
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: f.midX - size.width / 2, y: f.maxY - size.height - f.height * 0.22))
        }
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() { panel?.orderOut(nil); state.text = "" }

    private func makePanel(model: AppModel) -> NSPanel {
        let p = QuickCapturePanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 10),
                                  styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView, .closable],
                                  backing: .buffered, defer: false)
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.standardWindowButton(.closeButton)?.isHidden = true
        p.standardWindowButton(.miniaturizeButton)?.isHidden = true
        p.standardWindowButton(.zoomButton)?.isHidden = true
        p.isMovableByWindowBackground = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.onCancel = { [weak self] in self?.hide() }
        let host = NSHostingView(rootView: QuickCaptureView(state: state, close: { [weak self] in self?.hide() }).environment(model))
        host.sizingOptions = [.preferredContentSize]
        p.contentView = host
        p.setContentSize(host.fittingSize)
        observer = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: p, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.hide() }
        }
        return p
    }
}

/// What the quick panel holds between showings: the mode, the text, the notebook it goes to.
@MainActor @Observable
final class QuickDraft {
    var mode: QuickCapture.Mode = .ask
    var text = ""
    var notebook: String?
    var saved: String?
    var problem: String?
}

/// Key without activating the app, so the text field types from wherever the person was; Esc closes.
private final class QuickCapturePanel: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

private struct QuickCaptureView: View {
    @Bindable var state: QuickDraft
    let close: () -> Void
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    private var notebookTitle: String { model.library.notebooks.first { $0.id == state.notebook }?.title ?? "a notebook" }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: state.mode == .ask ? "text.bubble" : "square.and.pencil")
                    .font(.title2).foregroundStyle(.secondary).padding(.top, 2)
                TextField(state.mode == .ask ? "Ask “\(notebookTitle)”…" : "A note for “\(notebookTitle)”…", text: $state.text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .lineLimit(1...8)
                    .focused($focused)
                    .onSubmit { submit() }
            }
            HStack(spacing: 10) {
                Picker("", selection: $state.mode) {
                    Text("Ask").tag(QuickCapture.Mode.ask)
                    Text("Note").tag(QuickCapture.Mode.note)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 120)
                Picker("", selection: $state.notebook) {
                    ForEach(model.library.notebooks, id: \.id) { nb in Text(nb.title).tag(Optional(nb.id)) }
                }
                .labelsHidden().frame(maxWidth: 220)
                Spacer()
                if let saved = state.saved {
                    Label(saved, systemImage: "checkmark.circle.fill").font(.callout).foregroundStyle(Color.green)
                } else if let problem = state.problem {
                    Text(problem).font(.caption).foregroundStyle(Color.red).lineLimit(1)
                } else {
                    Text(state.mode == .ask ? "Return asks · Esc closes" : "Return saves · ⌥Return for a new line").font(.caption).foregroundStyle(.tertiary)
                }
            }
        }
        .padding(16)
        .frame(width: 560)
        .onAppear { focused = true }
        .onExitCommand { close() }
        .task { focused = true }
    }

    private func submit() {
        let text = state.text
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let nb = state.notebook else { return }
        switch state.mode {
        case .ask:
            state.text = ""
            close()
            model.quickAsk(text, notebook: nb)
        case .note:
            Task {
                if let problem = await model.quickNote(text, notebook: nb) { state.problem = problem; return }
                state.saved = "Saved to “\(notebookTitle)”"
                state.text = ""
                try? await Task.sleep(for: .seconds(1))
                close()
            }
        }
    }
}

// MARK: - The two shortcuts that work in any app

/// ⌃⌥L asks, ⌃⌥N starts a note: Carbon hot keys, which need no accessibility grant and work in the sandbox.
/// Settings › Security › "from any app" turns them off.
@MainActor
enum GlobalHotKeys {
    static let key = "LocalBook.globalShortcuts"
    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key); apply() }
    }

    nonisolated(unsafe) private static var refs: [EventHotKeyRef] = []
    nonisolated(unsafe) private static var handler: EventHandlerRef?

    static func apply() {
        if enabled { register() } else { unregister() }
    }

    private static func register() {
        guard refs.isEmpty else { return }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                  numericCast(MemoryLayout<EventHotKeyID>.size), nil, &id)
                let which = id.id
                Task { @MainActor in QuickCapture.shared.show(which == 2 ? .note : .ask) }
                return noErr
            }, 1, &spec, nil, &handler)
        }
        let signature = OSType(0x4C42_4B21)   // 'LBK!'
        for (n, code) in [(UInt32(1), UInt32(kVK_ANSI_L)), (UInt32(2), UInt32(kVK_ANSI_N))] {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: signature, id: n)
            if RegisterEventHotKey(code, UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                refs.append(ref)
            }
        }
    }

    private static func unregister() {
        for r in refs { UnregisterEventHotKey(r) }
        refs = []
    }
}
