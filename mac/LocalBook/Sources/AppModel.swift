import Foundation
import Observation
import LocalBookCore
import LocalBookEngines

/// What the window shows, built around the package's `LibraryModel`: the same engine the iPhone runs, answering on
/// this Mac from the notebooks synced over the phone-class link. Phase 2 of `docs/swift-migration/`.
@Observable @MainActor
final class AppModel {
    let library: LibraryModel
    /// Paints the backdrops of visuals, fetched after launch like the other models. Two to choose from by
    /// machine: FLUX.1 schnell (nothing from outside the FLUX checkpoint; the default) and FLUX.2 Klein 4B (its
    /// Qwen3 text encoder, from Alibaba, is named in its note).
    /// Settings key: "schnell", "klein" or "none".
    nonisolated static let imageModelKey = "studio.imageModel"
    let klein = KleinImagery()
    let schnell = SchnellImagery()
    /// The setting as it stands: a Mac that already carries Klein from before the choice existed keeps it.
    nonisolated static var imageModelChoice: String {
        UserDefaults.standard.string(forKey: imageModelKey) ?? (KleinImagery.downloaded ? "klein" : "schnell")
    }
    /// The image model the setting names, or nil for none.
    var imagery: (any VisualImagery)? {
        switch Self.imageModelChoice {
        case "klein": klein
        case "schnell": schnell
        default: nil
        }
    }
    /// Drops and intents that add to a notebook.
    let intake = IntakeModel()
    /// This Mac as the host of the phone link: the iPhone pairs with it and syncs from it (Phase 4, first slice).
    let phoneHost: PhoneHostController
    /// The loopback API for agents, OpenAI-style companions and the browser extension (Settings › Agents).
    let localAPI: LocalAPIController
    let backup = BackupController()
    /// The health checks behind the light at the foot of the sidebar and Settings › Library › Health.
    let libraryHealth = LibraryHealth()
    /// Touch ID lock (Settings › Security).
    let lock = AppLock()
    /// The meeting recorder, one for the app: the Meetings pane shows it, and the menu bar item starts and stops it
    /// with the window closed (flight 13).
    let meeting = MeetingSession()
    /// Opens the main window through the scene; the menu bar window and the main window each hand theirs over
    /// (`showMainWindow`, in `MenuBarItem.swift`).
    var openMainWindow: (@MainActor () -> Void)?

    enum Destination: Hashable {
        case notebook(String)
        /// One source, chosen under its notebook in the sidebar.
        case source(SourceWindowKey)
        /// The selected notebook's sources, in a pane (View › Show Sources, ⌥⌘1). Not a sidebar row.
        case sources
        case studio
        case meetings
        case notes
        case insights
        /// The Canvas (View › Show Canvas, ⌥⌘5) and the Constellation (⌥⌘6).
        case canvas
        case constellation
        /// The Curator (⌥⌘7) and the Collector (⌥⌘8).
        case curator
        case collector
        /// The Correspondent (⌥⌘9) and the People profiler (⌥⌘0).
        case correspondent
        case people

        /// The view this destination names, when it is one of the notebook's views rather than a sidebar row.
        var notebookView: NotebookView? {
            switch self {
            case .sources: .sources; case .studio: .studio; case .notes: .notes; case .insights: .insights
            case .canvas: .canvas; case .constellation: .constellation
            // Meetings, the Collector and the People profiler are sidebar rows under Agents (Patrick, 2026-12-01), not
            // views in the strip: they keep the notebook selected but are destinations of their own.
            case .notebook, .source, .curator, .correspondent, .meetings, .collector, .people: nil
            }
        }
    }

    /// The views of the selected notebook: the strip at the top of the content pane (flight 11, 2026-11-29). Every
    /// one is about the notebook on screen; switching notebooks keeps the view.
    enum NotebookView: String, CaseIterable, Identifiable {
        case ask, sources, studio, notes, meetings, insights, canvas, constellation, collector, people
        var id: String { rawValue }
        var label: String {
            switch self {
            case .ask: "Ask"; case .sources: "Sources"; case .studio: "Studio"; case .notes: "Notes"; case .meetings: "Meetings"
            case .insights: "Insights"; case .canvas: "Canvas"; case .constellation: "Constellation"; case .collector: "Collector"; case .people: "People"
            }
        }
        var symbol: String {
            switch self {
            case .ask: "bubble.left.and.text.bubble.right"; case .sources: "doc.text.magnifyingglass"; case .studio: "sparkles"; case .notes: "note.text"
            case .meetings: "waveform"; case .insights: "lightbulb"; case .canvas: "map"; case .constellation: "sparkle"; case .collector: "binoculars"; case .people: "person.2"
            }
        }
        /// The views in the strip, in order. Meetings, Collector and People are not views of the strip: they are
        /// rows under Agents in the sidebar (`sidebarDestination`).
        static let pinned: [NotebookView] = [.ask, .sources, .studio, .notes, .insights, .canvas, .constellation]
        /// The sidebar row this view opens as, for the three that left the strip (2026-12-01).
        var sidebarDestination: Destination? {
            switch self { case .meetings: .meetings; case .collector: .collector; case .people: .people; default: nil }
        }
        var shortcut: KeyShortcut? {
            switch self {
            case .ask: nil; case .sources: Shortcuts.showSources; case .studio: Shortcuts.showStudio; case .notes: nil; case .meetings: Shortcuts.showMeetings
            case .insights: Shortcuts.showInsights; case .canvas: Shortcuts.showCanvas; case .constellation: Shortcuts.showConstellation
            case .collector: Shortcuts.showCollector; case .people: Shortcuts.showPeople
            }
        }
    }

    /// Which view of the selected notebook the content pane shows.
    var view: NotebookView = .ask

    var selection: Destination? {
        didSet {
            // The old place-destinations (Studio, Insights, …) are views of the notebook now: setting one changes the
            // view and keeps the notebook selected, so every "Show Studio"-style caller still works.
            if let v = selection?.notebookView {
                view = v
                selection = currentNotebookId.map { .notebook($0) }
                return
            }
            let id: String
            switch selection {
            case .notebook(let n)?: id = n
            case .source(let key)?: id = key.notebookId
            default: return
            }
            guard library.scopeToNotebook != id else { return }
            library.scopeToNotebook = id
            UserDefaults.standard.set(id, forKey: "lastNotebook")
        }
    }

    /// Show a view of the notebook on screen (the strip, the View menu, the shortcuts).
    func show(_ v: NotebookView) {
        if let row = v.sidebarDestination { selection = row; return }
        view = v
        if case .notebook = selection { return }
        if let id = currentNotebookId { selection = .notebook(id) }
    }

    /// The Mac's sections with their ids (the synced list carries names only), for "Move to Section".
    var macSections: [LibraryModel.Section] = []
    /// The rename, new and delete prompts the sidebar's menus open; one host at the window root shows them.
    let prompts = EditPrompts()

    /// The section names in use on this Mac (nothing is asked of the paired Mac).
    func loadSections() async { macSections = await library.sections() }

    /// Runs one change (made here at once, queued for the paired Mac), shows its problem if any, then tells open lists to reload.
    func edit(_ work: @escaping @MainActor () async -> String?) {
        prompts.busy = true
        Task { @MainActor in
            let problem = await work()
            prompts.busy = false
            if let problem { prompts.problem = problem }
            NotificationCenter.default.post(name: .librarySynced, object: nil)
            await loadSections()
            if !library.notebooks.isEmpty { await startModels() }      // the first notebook made on an unpaired Mac: warm the models now
        }
    }

    /// Paired with the Mac that holds the library (the old app's, or another Swift Mac) and the code confirmed there.
    /// Mirrors `MacLink.paired` so views can observe it.
    var paired = MacLink.paired?.verified == true

    /// Library Mac or companion (see `SyncRole`): a companion runs the agents' schedules only when asked.
    var syncRole: SyncRole { SyncRole.role(pairedWithAnotherMac: paired) }
    var companionRunsSchedules = UserDefaults.standard.bool(forKey: SyncRole.companionRunsSchedulesKey) {
        didSet { UserDefaults.standard.set(companionRunsSchedules, forKey: SyncRole.companionRunsSchedulesKey); applyScheduleRole() }
    }
    /// Tells the engines whether their clocks run on this Mac. Called at launch and whenever the pairing changes.
    func applyScheduleRole() {
        Agents.schedulesRunHere = SyncRole.runsSchedules(role: syncRole, companionOptedIn: companionRunsSchedules)
    }
    /// The pairing sheet (menu: Notebook › Pair with a Mac…, or the empty states).
    var showPairing = false
    /// The migration sheet: move the library of the LocalBook already on this Mac into this app (offered by itself
    /// at the first launch when that library is here; see Migration.swift).
    var showImport = false
    /// Help › What's New in LocalBook.
    var showWhatsNew = false
    var showFindSources = false
    /// Help › Keyboard Shortcuts (⌘/): the guide to every shortcut.
    var showShortcuts = false
    /// The inspector on the right edge (View › Show Inspector, ⌥⌘I): the notebook's sources.
    var showInspector = false
    /// A Studio kind the menu asked for (Studio › Briefing…): the Studio pane opens its make sheet.
    var makeRequest: StudioItem.Kind?
    /// An Insights menu choice: the Insights pane opens its sheet for this kind.
    var insightRequest: Insight.Kind?
    var writingRequest = false
    /// A Studio item or an insight the Canvas asked to open, by id; the pane selects it when it appears.
    var studioOpenRequest: String?
    /// An Agents menu or slash choice for the Curator or the Collector pane to act on when it is on screen.
    var curatorRequest: CuratorPiece.Kind?
    enum CollectorRequest: Equatable { case collect, research(String), show }
    var collectorRequest: CollectorRequest?
    enum CorrespondentRequest: Equatable { case checkMail, show }
    var correspondentRequest: CorrespondentRequest?
    enum PeopleRequest: Equatable { case collect, add(String), show }
    var peopleRequest: PeopleRequest?
    var insightOpenRequest: String?
    /// The subject typed after a `/briefing`-style command in the Ask field; the make sheet opens with it filled in.
    var makeSubject = ""
    /// The phrase typed after `/web` in the Ask field; the Find Sources sheet opens with it filled in.
    var findSourcesQuery = ""
    /// A question from an intent or a `localbook://ask` link, asked by the Ask view once it is on screen.
    var pendingQuestion: String?
    /// Record › Voice Note (⇧⌘V): the note editor with dictation already listening.
    var showVoiceNote = false
    /// Files that arrived without a notebook to land in (opened from the Finder or the Dock, or added with no
    /// notebook selected): a small sheet asks which notebook, then they go the drop's way.
    var filesToPlace: [URL] = []
    /// File › Add Web Page… (⇧⌘L), or links pasted with no notebook on screen: the sheet's text, shown when non-nil.
    var linkDraft: String?
    /// File › Watch Folder…: the folder picked in the open panel, waiting for its notebook in a small sheet.
    var folderToWatch: URL?
    /// The last line the folder scan wrote, for Settings › Library.
    var watchStatus = ""

    /// Starts watching `url` for `notebook` and scans it at once.
    func addWatchedFolder(_ url: URL, notebook: String, recursive: Bool) async -> String? {
        do {
            let folder = try await library.watchFolder(url, notebook: notebook, recursive: recursive)
            intake.status = "Reading \(url.lastPathComponent)…"
            let report = await library.scan(folder) { [weak self] s in self?.intake.status = s }
            intake.status = ""
            watchStatus = "\(url.lastPathComponent): \(report.line)"
            NotificationCenter.default.post(name: .librarySynced, object: nil)
            return nil
        } catch { return error.localizedDescription }
    }

    /// Every watched folder, now, then every five minutes while the app runs (the old app's cadence).
    func startWatching() {
        guard watchLoop == nil else { return }
        watchLoop = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let lines = await self.library.scanWatchedFolders()
                if !lines.isEmpty {
                    self.watchStatus = lines.joined(separator: " · ")
                    NotificationCenter.default.post(name: .librarySynced, object: nil)
                }
                try? await Task.sleep(for: .seconds(300))
            }
        }
    }
    private var watchLoop: Task<Void, Never>?

    /// Add web addresses to the current notebook, or open the Add Web Page sheet with them when there is none.
    func addLinks(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        if let id = currentNotebookId { intake.take(links: urls, notebook: id, library: library) }
        else { linkDraft = urls.map(\.absoluteString).joined(separator: "\n") }
    }

    /// Add `urls` to the current notebook, or ask which notebook when there is none (or when `ask` says to).
    func addFiles(_ urls: [URL], ask: Bool = false) {
        guard !urls.isEmpty else { return }
        if !ask, let id = currentNotebookId { intake.take(files: urls, notebook: id, library: library) }
        else { filesToPlace.append(contentsOf: urls) }
    }
    /// What the Sources pane and the inspector list, and what Ask returns to: the scoped notebook.
    var currentNotebookId: String? { library.scopeToNotebook }
    private var modelsStarted = false

    init() {
        _ = try? AppFolders.ensure(AppFolders.base)
        let lib = LibraryModel()
        library = lib
        phoneHost = PhoneHostController(library: lib)
        localAPI = LocalAPIController(library: lib)
        lib.askMode = .phone                     // this Mac searches and answers itself, as the phone does
    }

    struct NotebookSection: Identifiable {
        var name: String
        var notebooks: [LibraryNotebookInfo]
        var id: String { name }
    }

    /// Notebooks grouped by the desktop app's sections, in its order (the rule the phone follows too).
    var sections: [NotebookSection] {
        var order: [String] = []
        var grouped: [String: [LibraryNotebookInfo]] = [:]
        for n in library.notebooks {
            let name = n.section?.isEmpty == false ? n.section! : "Notebooks"
            if grouped[name] == nil { order.append(name) }
            grouped[name, default: []].append(n)
        }
        return order.map { NotebookSection(name: $0, notebooks: grouped[$0] ?? []) }
    }

    var selectedNotebook: LibraryNotebookInfo? {
        library.notebooks.first { $0.id == library.scopeToNotebook }
    }

    /// The window title: the notebook, or the app when there is none yet.
    var title: String { selectedNotebook?.title ?? "LocalBook" }

    /// Whether the notebook on screen has a conversation yet. Until it does, the Ask view is one box in the middle of
    /// the window with no strip above it, like a fresh chat; the first question brings the full layout in
    /// ("Ask, then adjust", Patrick, 2026-12-01).
    var conversationStarted: Bool {
        guard let id = currentNotebookId else { return true }
        return library.answering || !library.shownQuestion.isEmpty || !library.answerText.isEmpty || library.history.contains { $0.notebookId == id }
    }

    /// The window subtitle: one calm line while something is still getting ready, and nothing at all when the app is
    /// ready. Never a word about pairing: a library on this Mac is home, and the pairing of other devices lives behind
    /// the toolbar's pairing button and Settings › Sync (Patrick, 2026-12-21).
    var readiness: String {
        if paired, case .syncing(let line) = library.syncState { return line }
        if let line = library.indexingLine { return line + " — answers may miss passages until it finishes" }
        if case .failed(let why) = library.syncState {
            // The library failing to open lands here too (LibraryModel.open); it is not the Mac being away.
            if why == LibraryModel.problemMacAway { return paired ? "Mac not reachable, showing local copy" : "" }
            return "Library problem: \(why)"
        }
        if case .failed = library.searchState { return "Search model needs attention (Settings › Models)" }
        if case .failed = library.answerModelState { return "Answer model needs attention (Settings › Models)" }
        if library.notebooks.isEmpty || ready { return "" }
        return loadingLine
    }

    /// What is still loading, for the subtitle and the menu bar: the search model first, then the answer model.
    var loadingLine: String {
        if let d = library.searchDownload, library.searchState != .ready { return "Downloading the search model \(Int(d * 100))%" }
        if case .preparing(let line) = library.searchState, !line.isEmpty { return line }
        if library.searchState != .ready { return "Loading the search model" }
        switch library.answerModelState {
        case .downloading(let p): return "Downloading the answer model \(Int(p * 100))%"
        case .loading, .idle: return "Loading the answer model"
        default: return "Getting ready"
        }
    }

    /// Search and the answer model are both loaded: a question is answered at once.
    var ready: Bool { library.searchState == .ready && library.answerModelState == .ready }

    /// Launch: open the library (no models), and when paired, sync and warm the models in the background so the
    /// composer is live in under a second and the first question never waits for a model to load.
    func start() async {
        lock.start()                          // locked from the first frame when the setting is on
        QuickCapture.shared.model = self
        GlobalHotKeys.apply()                 // ⌃⌥L and ⌃⌥N from any app, unless Settings says not
        applyImageModel()
        backup.applyPendingRestore()          // a staged restore goes in before anything opens the library
        await library.open()
        syncSelectionToScope()
        Task { await phoneHost.start() }         // the iPhone can find this Mac from the first second
        Task { await localAPI.start() }          // and so can the agents and the browser extension on it
        applyScheduleRole()                       // a companion Mac leaves the clocks to the library Mac
        Agents.collector.startSchedule(library: library)   // due Collectors run while the app is open
        Agents.correspondent.mailFolder = MailFolderAccess.restore()
        Agents.correspondent.startSchedule(library: library)
        Agents.people.startSchedule(library: library)   // due People profilers read while the app is open
        Agents.canvasIdle.startSchedule(library: library)   // the Canvas connects and looks one gap up while the Mac is quiet
        if paired { Task { await runSync(); await loadSections() } }
        // The models come down and warm on every launch, paired or not, library or not (Patrick: nothing is optional,
        // needed models download by themselves after the app loads). Gating this on a pairing or a notebook left a
        // first launch with no search model at all, and the migration waiting for one (work laptop, 2026-12-18).
        await startModels()
        // The speech and speaker models a meeting needs come down now, quietly, never at write-up time.
        Task.detached(priority: .utility) { await MeetingModels.prepare() }
        await offerMigrationIfNeeded()           // first launch next to the old app: one Migrate offer
        showWhatsNewAfterUpdate()
    }

    /// The first launch of a new version on a Mac that already had LocalBook shows What's New once (the old app's
    /// `is_upgrade`); a first launch, and a launch that opens the migration (which ends on What's New), do not.
    private func showWhatsNewAfterUpdate() {
        let key = "whatsNewSeen"
        let now = AppVersion.line
        let seen = UserDefaults.standard.string(forKey: key)
        UserDefaults.standard.set(now, forKey: key)
        guard seen != now, seen != nil || !library.notebooks.isEmpty, !showImport else { return }
        showWhatsNew = true
    }

    /// A notebook made here was created on the paired Mac under its own id: the selection follows it.
    func notebookRenumbered(from old: String, to new: String) {
        if case .notebook(let id) = selection, id == old { selection = .notebook(new) }
        NotificationCenter.default.post(name: .librarySynced, object: nil)
    }

    /// The import finished: the sidebar reloads and the models warm if they have not.
    func importDone() {
        syncSelectionToScope()
        NotificationCenter.default.post(name: .librarySynced, object: nil)
        Task { await startModels() }
    }

    /// Search (Neural Engine) and the answer model (GPU) load at the same time, as on the phone.
    func startModels() async {
        guard !modelsStarted else { return }
        modelsStarted = true
        async let search: Void = {
            await self.library.prepareSearch()
            await self.library.loadVisionIfInstalled()
        }()
        async let answers: Void = self.library.prepareAnswerModel()
        _ = await (search, answers)
        startWatching()
        // The chosen image model's weights come down once the models that answer are warm, so they never slow those.
        if let imagery { Task { await imagery.prepare() } }
    }

    /// The setting changed, or the app started: the engine paints with the chosen model, and its weights come
    /// down if the other models are already warm (else `startModels` fetches them after).
    func applyImageModel() {
        StudioEngine.imagery = imagery
        if modelsStarted, let imagery { Task { await imagery.prepare() } }
    }

    /// The pairing sheet finished: the first notebook is here, the rest keeps copying.
    func pairingDone() {
        paired = MacLink.paired?.verified == true
        applyScheduleRole()
        showPairing = false
        syncSelectionToScope()
        Task { await startModels() }
    }

    /// `@curator …` or the Curator slash command: one answer across every notebook, shown in the live area.
    func askCurator(_ text: String) {
        Task { await library.askCurator(text) }
    }

    /// `/deep …` or "Go deeper": the five-step research pipeline inside the notebook on screen, in the live area.
    func askDeep(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        Task { await library.askDeep(q) }
    }

    func syncNow() {
        guard paired else { return }
        if case .syncing = library.syncState { return }
        Task { await runSync() }
    }

    /// A sync, then the lists that show sources reload.
    func runSync() async {
        await library.sync()
        NotificationCenter.default.post(name: .librarySynced, object: nil)
    }

    /// Remove the pairing and the copy of the library on this Mac.
    func forgetMac() async {
        await library.wipeLibrary()
        forgetPairingKeepingLibrary()
        selection = nil
    }

    /// Drop the pairing but keep the copy of the library: this Mac answers from what it has and holds its own library
    /// from now on (the migration does this for a pairing with the old app on the same Mac).
    func forgetPairingKeepingLibrary() {
        MacLink.paired = nil
        paired = false
        applyScheduleRole()
    }

    /// Keep the sidebar on the notebook the engine is scoped to (set by `refresh()` to the last one, or the first).
    func syncSelectionToScope() {
        guard let id = library.scopeToNotebook else { return }
        switch selection {
        case .notebook(let current) where current == id: return
        case .notebook, nil: selection = .notebook(id)
        default: return
        }
    }

    /// Back to the conversation with the current notebook (Notebook › Ask, ⌘L).
    func showAsk() {
        if let id = library.scopeToNotebook { selection = .notebook(id) } else { selection = nil }
    }

    /// Studio › Briefing, Quiz, …: show the Studio pane and open that kind's make sheet.
    /// How much a requested visual should hold, and whether the sheet should start at once (a finished picture's
    /// "More detail" asks for the same subject again, deeper, without a second click).
    var makeDetail: VisualSpec.Detail = .standard
    var makeNow = false

    func make(_ kind: StudioItem.Kind, subject: String = "", detail: VisualSpec.Detail = .standard, now: Bool = false) {
        makeDetail = detail; makeNow = now
        selection = .studio
        makeSubject = subject
        makeRequest = kind
    }
}
