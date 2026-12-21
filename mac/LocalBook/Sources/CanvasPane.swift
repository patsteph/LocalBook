import AppKit
import LocalBookCore
import LocalBookEngines
import SwiftUI

/// The Canvas: the notebook's learning journey as a map. Questions, the sources they used, Studio items and insights
/// are chips; threads gather in sub-topic cards (folded by default, each saying what it holds); edges speak the old
/// map's language (made-from aqua arrows, yours violet, curator lavender dashes, researched rose arrows with the
/// insight on them, disagreements orange, suggestions amber dots). Chips open in floating windows that show the real
/// thing: a podcast plays, a quiz runs, a source reads. A time lens hides older threads without removing them; newer
/// things read stronger. Drag a chip's handle onto another to join them. Ask about a selection and the answer lands
/// beside it: the map grows the map.
struct CanvasPane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var colorScheme
    @State private var engine = CanvasEngine()
    @State private var notebookId: String?
    @State private var selection = Set<String>()
    /// The explorer camera over the map, as the Constellation has one over the sky: `zoom` scales the map and `pan`
    /// is where the map's origin sits in the view, so a map point lands at `point * zoom + pan`.
    @State private var zoom = 1.0
    @State private var pan = CGSize.zero
    @State private var panStart: CGSize?
    @State private var viewSize = CGSize.zero
    @State private var needsFit = false
    @State private var showCandidates = true
    @State private var showGaps = false
    @State private var reviewing = false
    @State private var question = ""
    @State private var lastAnswer: String?
    @State private var dragging: (id: String, start: CGPoint)?
    @State private var linking: (from: String, to: CGPoint)?
    @State private var intentFor: CanvasNode?
    @State private var collapsed = Set<String>()
    @State private var window: CanvasPresentation.TimeWindow = CanvasPresentation.timeWindows[0]
    @State private var windows: [FloatingWindow] = []
    @State private var elicited: String?
    @State private var confirmRebuild = false
    @State private var pending = 0
    @State private var viewportSave: Task<Void, Never>?
    @State private var scene = MapScene()

    /// What a frame needs about the map, computed once when the map, the folds, the lens or the suggestions change,
    /// never per chip: with 500 things on the map, per-chip lookups cost the whole map on every scroll step.
    private struct MapScene {
        var nodes: [String: CanvasNode] = [:]
        var hidden: (nodes: Set<String>, edges: Set<String>) = ([], [])
        var ranks: [String: (index: Int, total: Int)] = [:]
        var composition: [String: [(refType: String, count: Int)]] = [:]
        var due: Set<String> = []
        var dots: [String: [CanvasCandidates.Candidate]] = [:]
        var bounds: CGRect = .zero         // everything that can be seen, with a margin
        var cluster: CGRect = .zero        // the cards: where the camera starts and what F frames first
    }
    private struct SceneKey: Hashable { var layout: Int; var collapsed: Set<String>; var window: TimeInterval?; var candidates: Int; var dots: Bool }
    private var sceneKey: SceneKey { SceneKey(layout: layout.hashValue, collapsed: collapsed, window: window.seconds, candidates: engine.candidates.count, dots: showCandidates) }

    private func rebuildScene() {
        var s = MapScene()
        s.nodes = Dictionary(layout.nodes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        s.hidden = CanvasPresentation.hidden(layout, collapsed: collapsed, window: window.seconds)
        s.ranks = CanvasPresentation.ranks(layout)
        s.composition = CanvasPresentation.composition(layout)
        s.due = Set(engine.due.filter { layout.recall[$0.id] != nil }.map(\.id))
        if showCandidates {
            for n in layout.threads where !s.hidden.nodes.contains(n.id) {
                let d = CanvasPresentation.dots(for: n.id, candidates: engine.candidates, edges: layout.edges)
                if !d.isEmpty { s.dots[n.id] = Array(d.prefix(3)) }
            }
        }
        let seen = layout.nodes.filter { $0.isTopic || !s.hidden.nodes.contains($0.id) }.map { rect($0) }
        s.bounds = (seen.reduce(CGRect.null) { $0.union($1) }).insetBy(dx: -pad, dy: -pad)
        let cards = layout.topicCards.map { rect($0) }.reduce(CGRect.null) { $0.union($1) }
        s.cluster = cards.isNull ? s.bounds : cards.insetBy(dx: -pad, dy: -pad)
        scene = s
    }
    @FocusState private var mapFocused: Bool

    private var library: LibraryModel { model.library }
    private var notebook: LibraryNotebookInfo? { library.notebooks.first { $0.id == notebookId } }
    private var layout: CanvasLayout { engine.layout }
    private var picked: CanvasNode? { selection.count == 1 ? layout.node(selection.first!) : nil }
    private var hidden: (nodes: Set<String>, edges: Set<String>) { scene.hidden }
    private var ranks: [String: (index: Int, total: Int)] { scene.ranks }
    /// Below this zoom the map is drawn, not built from views: a card is a titled block, a chip a coloured block,
    /// titles at a readable size whatever the zoom. Above it the real chips and cards appear, only those in view.
    private static let detailZoom = 0.5
    private var detail: Bool { zoom >= Self.detailZoom }
    private var dark: Bool { colorScheme == .dark }
    private let pad = 60.0
    private static let foldedHeight = CanvasPopulate.foldedHeight
    private static let minZoom = 0.15, maxZoom = 3.0

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                toolbar
                Divider()
                if layout.nodes.isEmpty { empty } else { mapWithOverlays }
                Divider()
                askBar
            }
            .frame(minWidth: 560, maxWidth: .infinity, maxHeight: .infinity)
            inspector.frame(minWidth: 260, idealWidth: 300, maxWidth: 380)
        }
        .onAppear {
            if notebookId == nil || notebook == nil { notebookId = library.scopeToNotebook ?? library.notebooks.first?.id }
            else if let notebookId { pending = engine.pendingCount(notebook: notebookId) }     // questions asked since the map was last here
        }
        .onChange(of: library.scopeToNotebook) { _, id in if let id { notebookId = id } }
        .onChange(of: notebookId, initial: true) { _, id in if let id { open(notebook: id) } }
        .onChange(of: sceneKey) { _, _ in rebuildScene() }
        // The away-time pass drew on this map while nobody was looking: show it, without moving the camera.
        .onReceive(NotificationCenter.default.publisher(for: .canvasEnriched)) { note in
            guard let id = note.userInfo?["notebook"] as? String, id == notebookId, !engine.working, dragging == nil, linking == nil else { return }
            engine.reload()
        }
        .sheet(isPresented: $reviewing) { ReviewSheet(engine: engine) }
        .sheet(item: $intentFor) { node in
            IntentSheet(node: node) { intent in
                Task {
                    let r = await engine.elicit(node.id, intent: intent, library: library)
                    var parts: [String] = []
                    if let j = r.joined, let card = layout.node(j) { parts.append("Joined “\(card.title)”."); collapsed.remove(j) } else { parts.append("Started a card of its own.") }
                    if !r.nearest.isEmpty { parts.append("Nearest: " + r.nearest.map { "\($0.title) (\(SafeMath.percent($0.score))%)" }.joined(separator: ", ")) }
                    elicited = parts.joined(separator: " ")
                }
            }
        }
    }

    private func open(notebook id: String) {
        engine.open(notebook: id)
        selection = []; lastAnswer = nil; elicited = nil; windows = []; linking = nil
        collapsed = Set(layout.topicCards.map(\.id))         // folded by default, as the old map was
        rebuildScene()
        zoom = layout.viewport.zoom > 0 ? min(2.5, max(0.3, layout.viewport.zoom)) : 1
        pending = engine.pendingCount(notebook: id)
        // Where the map was left: the top-left map point that was in view, and the zoom. A map never looked at (or
        // one whose saved view shows nothing, such as an old app's) fits itself the first time it is seen.
        let v = layout.viewport
        if v.zoom > 0, v.x != 0 || v.y != 0 || v.zoom != 1 {
            zoom = min(Self.maxZoom, max(Self.minZoom, v.zoom)); pan = CGSize(width: -v.x * zoom, height: -v.y * zoom)
        } else { zoom = 1; pan = .zero }
        needsFit = true
        settleView()
    }

    /// Once the view has a size and the map has nodes: frame the cards when the map was never looked at, or when the
    /// saved view shows nothing that can be seen (a chip inside a folded card does not count).
    private func settleView() {
        guard needsFit, viewSize.width > 0, !layout.nodes.isEmpty else { return }
        needsFit = false
        let seen = visibleMapRect
        if !layout.nodes.contains(where: { ($0.isTopic || !scene.hidden.nodes.contains($0.id)) && rect($0).intersects(seen) }) { frameCards(animated: false) }
    }

    private func populate() {
        guard let notebook else { return }
        Task {
            let before = Set(layout.topicCards.map(\.id))
            await engine.populate(notebook: notebook, library: library)
            // New cards fold like the rest; cards that were open stay open. The map was laid out again, so show it whole.
            for c in layout.topicCards where !before.contains(c.id) { collapsed.insert(c.id) }
            pending = engine.pendingCount(notebook: notebook.id)
            if layout.nodes.isEmpty { return }
            rebuildScene()
            frameCards(animated: !before.isEmpty)
        }
    }

    /// Forgets the map and builds it again from the journey.
    private func rebuild() {
        guard let notebook else { return }
        Task {
            await engine.rebuildFromScratch(notebook: notebook, library: library)
            collapsed = Set(layout.topicCards.map(\.id)); selection = []; windows = []
            pending = engine.pendingCount(notebook: notebook.id)
            rebuildScene()
            frameCards()
        }
    }

    // MARK: toolbar

    private var toolbar: some View {
        HStack(spacing: 8) {
            Menu {
                Button("Rebuild from scratch…") { confirmRebuild = true }.disabled(layout.nodes.isEmpty)
            } label: {
                Label(layout.nodes.isEmpty ? "Build the map" : (pending > 0 ? "Refresh · \(pending) new" : "Refresh"), systemImage: "arrow.triangle.2.circlepath")
            } primaryAction: { populate() }
            .disabled(engine.working || notebook == nil)
            .help(pending > 0 ? "\(pending) thing\(pending == 1 ? "" : "s") on the journey not yet on the map" : "Add what is new on the journey")
            .confirmationDialog("Rebuild the map from scratch?", isPresented: $confirmRebuild) {
                Button("Rebuild", role: .destructive) { rebuild() }
            } message: {
                Text("Cards, places and connections you made go. The journey stays, and the map is built from it again.")
            }
            // Icons with tooltips from here on: the old toolbar's words did not fit beside the lens and the zoom.
            Button { engine.tidy(); fit() } label: { Label("Tidy up", systemImage: "rectangle.3.group") }.disabled(layout.nodes.isEmpty).help("Tidy up: arrange the whole map again")
            Menu {
                Button("Expand all") { collapsed = [] }
                Button("Collapse all") { collapsed = Set(layout.topicCards.map(\.id)) }
            } label: { Image(systemName: "rectangle.on.rectangle") }
            .menuIndicator(.hidden).fixedSize()
            .disabled(layout.topicCards.isEmpty).help("Cards: expand or collapse them all")
            Toggle(isOn: $showCandidates) { Image(systemName: "circle.dotted") }.toggleStyle(.button).help("Suggestions: amber dots on chips suggest partners; click one to join them")
            Button { engine.autoConnect() } label: { Image(systemName: "link") }
                .disabled(engine.candidates.filter { $0.score >= 0.7 }.isEmpty).help("Connect the confident suggestions")
            Button { showGaps.toggle() } label: { HStack(spacing: 3) { Image(systemName: "questionmark.circle"); Text("\(engine.gaps.count)").monospacedDigit() } }
                .popover(isPresented: $showGaps) { gapsList }
                .disabled(engine.gaps.isEmpty).help("Gaps: questions this notebook answered weakly")
            Button { reviewing = true } label: { HStack(spacing: 3) { Image(systemName: "brain"); Text("\(engine.due.count)").monospacedDigit() } }
                .disabled(engine.due.isEmpty).help("Review what is due")
            Spacer(minLength: 4)
            if engine.working { ProgressView().controlSize(.small); Text(engine.status).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            else if let e = engine.error { Text(e).font(.caption).foregroundStyle(.red).lineLimit(1) }
            timeLens
            zoomControls
        }
        .controlSize(.small)
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private var timeLens: some View {
        let outside = CanvasPresentation.outsideWindow(layout, seconds: window.seconds).count
        return HStack(spacing: 4) {
            Picker("", selection: $window) {
                ForEach(CanvasPresentation.timeWindows) { w in Text(w.label).tag(w) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 164)
            .help("Show only the threads from this long ago; older ones hide without being removed")
            if outside > 0 { Text("−\(outside)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).help("\(outside) older thread\(outside == 1 ? "" : "s") hidden by the lens") }
        }
    }

    private var zoomControls: some View {
        HStack(spacing: 2) {
            Button { zoom(to: zoom / 1.25, at: viewCentre, animated: true) } label: { Image(systemName: "minus.magnifyingglass") }.help("Farther (−)")
            Text("\(Int(zoom * 100))%").font(.caption.monospacedDigit()).frame(width: 40)
                .onTapGesture { zoom(to: 1, at: viewCentre, animated: true) }.help("Back to 100 % (0)")
            Button { zoom(to: zoom * 1.25, at: viewCentre, animated: true) } label: { Image(systemName: "plus.magnifyingglass") }.help("Closer (+)")
            Button { fit() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }.help("Overview: the whole map (F)")
        }
    }

    // MARK: the camera

    /// The map's rectangle in view now.
    private var visibleMapRect: CGRect {
        CGRect(x: -pan.width / zoom, y: -pan.height / zoom, width: viewSize.width / zoom, height: viewSize.height / zoom)
    }
    private var viewCentre: CGPoint { CGPoint(x: viewSize.width / 2, y: viewSize.height / 2) }
    private func clampZoom(_ z: Double) -> Double { min(Self.maxZoom, max(Self.minZoom, z)) }

    /// Zooms so the map point under `p` (a point of the view) stays under it: the pointer, or the view's centre.
    private func zoom(to z: Double, at p: CGPoint, animated: Bool = false) {
        let nz = clampZoom(z), k = nz / zoom
        let np = CGSize(width: p.x - (p.x - pan.width) * k, height: p.y - (p.y - pan.height) * k)
        if animated { withAnimation(.easeOut(duration: 0.22)) { zoom = nz; pan = np } } else { zoom = nz; pan = np }
    }

    /// Flies so a map rectangle sits in the middle of the view, at `z` or at the zoom that shows all of it.
    private func fly(to r: CGRect, zoom z: Double? = nil, animated: Bool = true) {
        guard viewSize.width > 0, viewSize.height > 0 else { return }
        let fitting = min(viewSize.width / max(1, r.width + 2 * pad), viewSize.height / max(1, r.height + 2 * pad))
        let nz = clampZoom(z ?? min(1.25, fitting))
        let np = CGSize(width: viewSize.width / 2 - r.midX * nz, height: viewSize.height / 2 - r.midY * nz)
        if animated { withAnimation(.spring(duration: 0.55, bounce: 0.12)) { zoom = nz; pan = np } } else { zoom = nz; pan = np }
    }
    /// Flies to a card or chip and makes sure it can be seen (its card opens).
    private func fly(to n: CanvasNode, animated: Bool = true) {
        if let t = n.topicId { collapsed.remove(t) }
        fly(to: rect(n), zoom: n.isTopic ? nil : max(zoom, 1), animated: animated)
    }
    /// The whole map (F).
    private func fit(animated: Bool = true) {
        guard !layout.nodes.isEmpty, !scene.bounds.isNull else { return }
        fly(to: scene.bounds.insetBy(dx: pad, dy: pad), animated: animated)
    }
    /// The cards, which is where a map is read; the loose chips on the ring around them are a zoom-out away.
    private func frameCards(animated: Bool = true) {
        guard !layout.nodes.isEmpty, !scene.cluster.isNull else { return }
        fly(to: scene.cluster.insetBy(dx: pad, dy: pad), animated: animated)
    }
    private func move(dx: Double, dy: Double) { withAnimation(.easeOut(duration: 0.15)) { pan.width += dx; pan.height += dy } }

    private func scheduleViewportSave() {
        viewportSave?.cancel()
        let r = visibleMapRect, z = zoom
        viewportSave = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            engine.saveViewport(CanvasViewport(x: r.minX, y: r.minY, zoom: z))
        }
    }

    /// Keys over the map, as over the sky: arrows and W A S D slide, + − and 0 zoom, F shows everything.
    private func handle(_ press: KeyPress) -> KeyPress.Result {
        let step = press.modifiers.contains(.shift) ? 240.0 : 80.0
        switch press.key {
        case .upArrow: move(dx: 0, dy: step); return .handled
        case .downArrow: move(dx: 0, dy: -step); return .handled
        case .leftArrow: move(dx: step, dy: 0); return .handled
        case .rightArrow: move(dx: -step, dy: 0); return .handled
        default: break
        }
        switch press.characters.lowercased() {
        case "w": move(dx: 0, dy: step)
        case "s": move(dx: 0, dy: -step)
        case "a": move(dx: step, dy: 0)
        case "d": move(dx: -step, dy: 0)
        case "+", "=": zoom(to: zoom * 1.25, at: viewCentre, animated: true)
        case "-", "_": zoom(to: zoom / 1.25, at: viewCentre, animated: true)
        case "0": zoom(to: 1, at: viewCentre, animated: true)
        case "f": fit()
        default: return .ignored
        }
        return .handled
    }

    private var empty: some View {
        let journey = notebook.map { engine.journeyCount(notebook: $0.id) } ?? 0
        let title = notebook?.title ?? "this notebook"
        return VStack(spacing: 10) {
            Image(systemName: "map").font(.system(size: 36)).foregroundStyle(.secondary)
            Text(journey == 0 ? "No journey yet" : "No map yet").font(.title3)
            if journey == 0 {
                Text("The map is \(title)'s learning journey: every question answered in Ask lands here the moment it finishes, with the sources it used, and gathers into cards with what Studio and Insights made. Ask a question to start it; the questions from the LocalBook you had arrive with the migration.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460)
            } else {
                Text("\(journey) question\(journey == 1 ? "" : "s") on \(title)'s journey. Build the map from them, the sources those answers used, and what Studio and Insights made. New questions join it when you refresh.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 440)
                Button("Build the map") { populate() }.disabled(engine.working || notebook == nil)
            }
            if engine.working { ProgressView().controlSize(.small); Text(engine.status).font(.caption).foregroundStyle(.secondary) }
            else if let e = engine.error { Text(e).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center).frame(maxWidth: 460) }
            if let e = elicited { Text(e).font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: the map

    /// The map's extent in map space, with a margin; the camera is free to look beyond it.
    private var bounds: CGRect { scene.bounds.isNull ? .zero : scene.bounds }
    /// A point of the view in map space.
    private func mapPoint(_ v: CGPoint) -> CGPoint { CGPoint(x: (v.x - pan.width) / zoom, y: (v.y - pan.height) / zoom) }
    /// The thing under a point of the view: a chip first, then a card.
    private func node(at v: CGPoint) -> CanvasNode? {
        let p = mapPoint(v)
        if let n = layout.threads.last(where: { !scene.hidden.nodes.contains($0.id) && rect($0).contains(p) }) { return n }
        return layout.topicCards.last { rect($0).contains(p) }
    }
    private func width(_ n: CanvasNode) -> Double { n.isTopic && collapsed.contains(n.id) ? CanvasPopulate.foldedWidth : (n.width ?? (n.isTopic ? 720 : CanvasPopulate.chipWidth)) }
    private func height(_ n: CanvasNode) -> Double { n.isTopic && collapsed.contains(n.id) ? Self.foldedHeight : (n.height ?? (n.isTopic ? 300 : CanvasPopulate.chipHeight)) }
    private func point(_ n: CanvasNode) -> CGPoint { CGPoint(x: n.x, y: n.y) }
    private func rect(_ n: CanvasNode) -> CGRect { CGRect(origin: point(n), size: CGSize(width: width(n), height: height(n))) }
    private func centre(_ n: CanvasNode) -> CGPoint {
        let p = point(n)
        return CGPoint(x: p.x + width(n) / 2, y: p.y + (n.isTopic ? 18 : height(n) / 2))
    }
    /// What an edge end stands on: the chip itself, or the folded card that holds it.
    private func anchorNode(_ id: String, nodes: [String: CanvasNode]) -> CanvasNode? {
        guard let n = nodes[id] else { return nil }
        if let t = n.topicId, collapsed.contains(t), let card = nodes[t] { return card }
        return n
    }
    /// The point on a node's border where a line toward `toward` leaves it, and the outward direction there, so lines
    /// start at the edge of a chip rather than from under its title.
    private func border(of n: CanvasNode, toward p: CGPoint) -> (point: CGPoint, normal: CGPoint) {
        let r = rect(n)
        let c = CGPoint(x: r.midX, y: r.midY)
        let dx = p.x - c.x, dy = p.y - c.y
        if abs(dx) < 0.001 && abs(dy) < 0.001 { return (c, CGPoint(x: 0, y: -1)) }
        // The side the ray leaves through: compare the slopes.
        if abs(dx) * r.height >= abs(dy) * r.width {
            let x = dx > 0 ? r.maxX : r.minX
            let y = c.y + dy * ((x - c.x) / dx)
            return (CGPoint(x: x, y: min(r.maxY, max(r.minY, y))), CGPoint(x: dx > 0 ? 1 : -1, y: 0))
        } else {
            let y = dy > 0 ? r.maxY : r.minY
            let x = c.x + dx * ((y - c.y) / dy)
            return (CGPoint(x: min(r.maxX, max(r.minX, x)), y: y), CGPoint(x: 0, y: dy > 0 ? 1 : -1))
        }
    }
    /// A soft curve from one node's border to another's, leaving and arriving square to the sides.
    private func curve(from a: CanvasNode, to b: CanvasNode) -> (path: Path, start: CGPoint, end: CGPoint, mid: CGPoint, endTangent: CGPoint)? {
        let ca = centre(a), cb = centre(b)
        guard ca != cb else { return nil }
        let pa = border(of: a, toward: cb), pb = border(of: b, toward: ca)
        let dist = ((pb.point.x - pa.point.x) * (pb.point.x - pa.point.x) + (pb.point.y - pa.point.y) * (pb.point.y - pa.point.y)).squareRoot()
        let reach = min(160, max(24, dist * 0.4))
        let c1 = CGPoint(x: pa.point.x + pa.normal.x * reach, y: pa.point.y + pa.normal.y * reach)
        let c2 = CGPoint(x: pb.point.x + pb.normal.x * reach, y: pb.point.y + pb.normal.y * reach)
        var p = Path(); p.move(to: pa.point); p.addCurve(to: pb.point, control1: c1, control2: c2)
        // The curve at t = 0.5, for a caption.
        func at(_ t: Double, _ p0: Double, _ p1: Double, _ p2: Double, _ p3: Double) -> Double {
            let u = 1 - t
            return u * u * u * p0 + 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t * p3
        }
        let mid = CGPoint(x: at(0.5, pa.point.x, c1.x, c2.x, pb.point.x), y: at(0.5, pa.point.y, c1.y, c2.y, pb.point.y))
        let tangent = CGPoint(x: pb.point.x - c2.x, y: pb.point.y - c2.y)
        return (p, pa.point, pb.point, mid, tangent)
    }

    private var mapWithOverlays: some View {
        ZStack(alignment: .bottomTrailing) {
            map
            minimap.padding(12)
            cameraHint
            ForEach(windows) { w in
                FloatingWindowView(window: w, engine: engine, library: library, notebookId: notebookId ?? "",
                                   onClose: { windows.removeAll { $0.id == w.id } },
                                   onFront: { bringToFront(w.id) },
                                   onMove: { f in if let i = windows.firstIndex(where: { $0.id == w.id }) { windows[i].frame = f } },
                                   onAsk: { q in question = q; ask() })
            }
            if let e = elicited {
                Text(e).font(.caption).padding(8).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8)).padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .onTapGesture { elicited = nil }
                    .task { try? await Task.sleep(for: .seconds(8)); elicited = nil }
            }
        }
        .clipped()
    }

    /// One quiet line, bottom left, until the map has been moved once.
    private var cameraHint: some View {
        Group {
            if layout.viewport.zoom == 1 && layout.viewport.x == 0 && layout.viewport.y == 0 && pan == .zero && elicited == nil {
                Text("Drag the floor to slide · scroll or pinch to fly in and out · double-click a card to fly to it · F for the whole map")
                    .font(.caption).foregroundStyle(.secondary).padding(8).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8)).padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .allowsHitTesting(false)
            }
        }
    }

    private var map: some View {
        ZStack(alignment: .topLeading) {
            floor
                .contentShape(Rectangle())
                .onTapGesture(count: 2, coordinateSpace: .local) { v in
                    // Drawn map: a double-click on a card opens it and flies in; on a chip flies to it (the real chip appears).
                    guard !detail, let n = node(at: v) else { return }
                    if n.isTopic { collapsed.remove(n.id) }
                    fly(to: n)
                }
                .onTapGesture(count: 1, coordinateSpace: .local) { v in
                    mapFocused = true
                    if !detail, let n = node(at: v) { select(n.id) } else { selection = [] }
                }
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { v in
                            // Drawn map: a drag that begins on a block moves that thing (a card takes its chips along);
                            // it used to pan until the real chip was reached by zooming in, so a move took two goes.
                            if panStart == nil, dragging == nil, !detail, let n = node(at: v.startLocation) {
                                dragging = (n.id, CGPoint(x: n.x, y: n.y)); select(n.id)
                            }
                            if let d = dragging, let current = layout.node(d.id) {
                                let nx = d.start.x + v.translation.width / zoom, ny = d.start.y + v.translation.height / zoom
                                let ddx = nx - current.x, ddy = ny - current.y
                                engine.move(d.id, x: nx, y: ny)
                                if current.isTopic { for m in layout.members(of: d.id) { engine.move(m.id, x: m.x + ddx, y: m.y + ddy) } }
                                return
                            }
                            let start = panStart ?? pan
                            if panStart == nil { panStart = pan }
                            pan = CGSize(width: start.width + v.translation.width, height: start.height + v.translation.height)
                        }
                        .onEnded { _ in
                            if dragging != nil { dragging = nil; engine.save() }
                            panStart = nil
                        }
                )
            edgesLayer
            if !detail { overviewLayer }
            content
                .scaleEffect(zoom, anchor: .topLeading)
                .offset(pan)
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in viewSize = size; settleView() }
        .background(CanvasWheelCatcher(
            onPan: { dx, dy in pan.width += dx; pan.height += dy },
            onZoom: { p, factor in zoom(to: zoom * factor, at: p) },
            isBlocked: { p in windows.contains { $0.frame.contains(p) } }))
        .onChange(of: pan) { _, _ in scheduleViewportSave() }
        .onChange(of: zoom) { _, _ in scheduleViewportSave() }
        .focusable()
        .focusEffectDisabled()
        .focused($mapFocused)
        .onKeyPress(.escape) {
            if !windows.isEmpty { windows.removeLast(); return .handled }
            if !selection.isEmpty { selection = []; return .handled }
            return .ignored
        }
        .onKeyPress(.delete) {
            guard !selection.isEmpty, mapFocused else { return .ignored }
            engine.removeNodes(Array(selection)); selection = []
            return .handled
        }
        .onKeyPress(phases: .down) { press in handle(press) }
        .background(Color(nsColor: .textBackgroundColor))
    }

    /// The map in its own space: the real cards and chips at their stored places, only when the map is close enough
    /// to read them and only those in or near the view (a 500-thing map is never 500 views).
    private var content: some View {
        let seen = visibleMapRect.insetBy(dx: -visibleMapRect.width / 2, dy: -visibleMapRect.height / 2)
        let cards = detail ? layout.topicCards.filter { rect($0).intersects(seen) } : []
        let chips = detail ? layout.threads.filter { !scene.hidden.nodes.contains($0.id) && rect($0).intersects(seen) } : []
        return ZStack(alignment: .topLeading) {
            // Open cards sit above their folded neighbours (the map is laid out for the folded state).
            ForEach(cards) { card in topicCard(card).position(x: centre(card).x, y: point(card).y + height(card) / 2).zIndex(collapsed.contains(card.id) ? 0 : 1) }
            ForEach(chips) { n in chip(n).position(x: centre(n).x, y: centre(n).y) }
            if let l = linking, let from = layout.node(l.from) {
                Path { p in p.move(to: CGPoint(x: rect(from).maxX, y: centre(from).y)); p.addLine(to: l.to) }
                    .stroke(Color(canvasHex: "#8b5cf6"), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [6, 4]))
                    .allowsHitTesting(false)
            }
        }
        .coordinateSpace(name: "map")
        .frame(width: 1, height: 1, alignment: .topLeading)
    }

    /// The old map's dotted floor, drawn in the view and slid with the camera, so it has no edge.
    private var floor: some View {
        Canvas { ctx, size in
            var step = 24.0 * zoom
            while step < 14 { step *= 2 }
            let ink = Color.secondary.opacity(dark ? 0.22 : 0.18)
            let ox = pan.width.truncatingRemainder(dividingBy: step), oy = pan.height.truncatingRemainder(dividingBy: step)
            var x = ox - step
            while x < size.width {
                var y = oy - step
                while y < size.height { ctx.fill(Path(ellipseIn: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)), with: .color(ink)); y += step }
                x += step
            }
        }
    }

    /// The lines, drawn in the view's own space with the camera applied inside (a canvas the size of the map would
    /// want a backing store the size of the map: 15,000 points across was the beach ball). Lines with no end near
    /// the view are skipped; captions wait for the detail zoom.
    private var edgesLayer: some View {
        let seen = visibleMapRect.insetBy(dx: -visibleMapRect.width / 2, dy: -visibleMapRect.height / 2)
        let z = zoom, p = pan, nodes = scene.nodes, hiddenNow = scene.hidden, fold = collapsed, captions = detail
        return Canvas { ctx, _ in
            ctx.translateBy(x: p.width, y: p.height)
            ctx.scaleBy(x: z, y: z)
            func near(_ a: CanvasNode, _ b: CanvasNode) -> Bool { rect(a).union(rect(b)).intersects(seen) }
            for e in layout.edges {
                // Edges hidden by the lens vanish. An edge into a folded card lands on the card, except a made-from
                // line: a folded card would fan one out to every source its threads used, so those wait for the fold.
                let aFolded = nodes[e.source]?.topicId.map { fold.contains($0) } ?? false
                let bFolded = nodes[e.target]?.topicId.map { fold.contains($0) } ?? false
                if (hiddenNow.nodes.contains(e.source) && !aFolded) || (hiddenNow.nodes.contains(e.target) && !bFolded) { continue }
                if e.state == "provenance" && (aFolded || bFolded) { continue }
                guard let a = anchorNode(e.source, nodes: nodes), let bn = anchorNode(e.target, nodes: nodes), a.id != bn.id, near(a, bn),
                      let c = curve(from: a, to: bn) else { continue }
                let st = CanvasPresentation.style(for: e.state)
                let alpha = CanvasPresentation.recency(e.createdAt) * (e.state == "provenance" ? 0.7 : 1)
                let color = Color(canvasHex: st.hex).opacity(alpha)
                ctx.stroke(c.path, with: .color(color), style: StrokeStyle(lineWidth: st.width, lineCap: .round, dash: st.dash.map { CGFloat($0) }))
                if st.directed { arrow(ctx, at: c.end, along: c.endTangent, color: color) }
                let caption = captions ? CanvasPresentation.caption(e) : ""
                if !caption.isEmpty {
                    let text = Text(caption).font(.caption2).foregroundStyle(Color(canvasHex: st.hex))
                    let r = ctx.resolve(text)
                    let size = r.measure(in: CGSize(width: 180, height: 40))
                    ctx.fill(Path(roundedRect: CGRect(x: c.mid.x - size.width / 2 - 4, y: c.mid.y - size.height / 2 - 2, width: size.width + 8, height: size.height + 4), cornerRadius: 4), with: .color(Color(nsColor: .textBackgroundColor).opacity(0.9)))
                    ctx.draw(r, at: c.mid)
                }
            }
            if showCandidates {
                let joined = Set(layout.edges.filter { $0.state != "candidate" }.map { [$0.source, $0.target].sorted().joined(separator: "|") })
                let st = CanvasPresentation.style(for: "candidate")
                for cand in engine.candidates where cand.score >= 0.7 && !joined.contains([cand.a, cand.b].sorted().joined(separator: "|")) {
                    guard !hiddenNow.nodes.contains(cand.a), !hiddenNow.nodes.contains(cand.b),
                          let a = anchorNode(cand.a, nodes: nodes), let bn = anchorNode(cand.b, nodes: nodes), a.id != bn.id, near(a, bn),
                          let c = curve(from: a, to: bn) else { continue }
                    ctx.stroke(c.path, with: .color(Color(canvasHex: st.hex).opacity(0.25 + cand.score * 0.3)), style: StrokeStyle(lineWidth: st.width, dash: st.dash.map { CGFloat($0) }))
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// The map as a drawing, for the zooms at which views would be too small to read: every card a titled block
    /// (the title at a readable size whatever the zoom), every chip a block in its kind's colour with its title once
    /// there is room, in the view's own space with the camera applied inside.
    private var overviewLayer: some View {
        let seen = visibleMapRect.insetBy(dx: -200, dy: -200)
        let z = zoom, p = pan, picked = selection, fold = collapsed, hiddenNow = scene.hidden.nodes, isDark = dark
        let cards = layout.topicCards.filter { rect($0).intersects(seen) }
        let chips = layout.threads.filter { !hiddenNow.contains($0.id) && rect($0).intersects(seen) }
        return Canvas { ctx, _ in
            func view(_ r: CGRect) -> CGRect { CGRect(x: r.minX * z + p.width, y: r.minY * z + p.height, width: r.width * z, height: r.height * z) }
            for card in cards.sorted(by: { fold.contains($0.id) && !fold.contains($1.id) }) {
                let r = view(rect(card)), folded = fold.contains(card.id), chosen = picked.contains(card.id)
                let shape = Path(roundedRect: r, cornerRadius: max(3, 14 * z))
                if !folded { ctx.fill(shape, with: .color(Color(nsColor: .windowBackgroundColor))) }
                ctx.fill(shape, with: .color(Color.accentColor.opacity(folded ? 0.14 : 0.06)))
                ctx.stroke(shape, with: .color(chosen ? Color.accentColor : Color.secondary.opacity(0.35)), lineWidth: chosen ? 2 : 1)
                guard r.width >= 60 else { continue }
                var t = ctx
                t.clip(to: Path(r.insetBy(dx: 6, dy: 2)))
                let count = layout.members(of: card.id).count
                let title = t.resolve(Text(card.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.primary))
                t.draw(title, in: CGRect(x: r.minX + 8, y: r.minY + 5, width: r.width - 44, height: 30))
                let n = t.resolve(Text("\(count)").font(.system(size: 10).monospacedDigit()).foregroundStyle(.secondary))
                t.draw(n, at: CGPoint(x: r.maxX - 14, y: r.minY + 12))
            }
            for n in chips {
                let r = view(rect(n)), chosen = picked.contains(n.id)
                let look = CanvasPresentation.look(refType: n.kind == CanvasNode.artifactKind ? n.refType : (n.kind == CanvasNode.chatKind ? (n.refType ?? "chat_turn") : n.kind), studioKind: n.snapshot.metadata?.studioKind, insightKind: n.snapshot.metadata?.insightKind)
                let tint = Color(canvasHex: look.hex), fade = CanvasPresentation.recency(n.createdAt)
                let shape = Path(roundedRect: r, cornerRadius: max(2, 8 * z))
                ctx.fill(shape, with: .color(Color(nsColor: .textBackgroundColor)))
                ctx.fill(shape, with: .color(tint.opacity(0.10 + 0.14 * fade)))
                ctx.stroke(shape, with: .color(chosen ? Color.accentColor : tint.opacity(0.35 + 0.4 * fade)), lineWidth: chosen ? 2 : 1)
                guard r.width >= 64 else { continue }
                var t = ctx
                t.clip(to: Path(r.insetBy(dx: 4, dy: 2)))
                let title = t.resolve(Text(n.title).font(.system(size: 10, weight: .medium)).foregroundStyle(isDark ? Color.white.opacity(0.85) : Color.black.opacity(0.8)))
                t.draw(title, in: CGRect(x: r.minX + 6, y: r.minY + 4, width: r.width - 12, height: min(r.height - 6, 26)))
            }
        }
        .allowsHitTesting(false)
    }

    /// An arrowhead with its tip at `tip`, pointing along `along`.
    private func arrow(_ ctx: GraphicsContext, at tip: CGPoint, along: CGPoint, color: Color) {
        let len = max(1, (along.x * along.x + along.y * along.y).squareRoot())
        let ux = along.x / len, uy = along.y / len
        let size = 8.0
        var head = Path()
        head.move(to: tip)
        head.addLine(to: CGPoint(x: tip.x - ux * size - uy * size * 0.55, y: tip.y - uy * size + ux * size * 0.55))
        head.addLine(to: CGPoint(x: tip.x - ux * size + uy * size * 0.55, y: tip.y - uy * size - ux * size * 0.55))
        head.closeSubpath()
        ctx.fill(head, with: .color(color))
    }

    // MARK: cards

    private func topicCard(_ card: CanvasNode) -> some View {
        let topic = layout.topics.first { $0.id == card.id }
        let folded = collapsed.contains(card.id)
        let members = layout.members(of: card.id)
        let mix = scene.composition[card.id] ?? []
        let chosen = selection.contains(card.id)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Button { toggleFold(card.id) } label: { Image(systemName: folded ? "chevron.right" : "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(width: 16) }
                    .buttonStyle(.plain).help(folded ? "Open the card" : "Fold the card")
                // A folded title grows as the map shrinks, so the cards still read when the whole map is in view.
                Text(card.title).font(folded ? .system(size: max(13, min(24, 13 / zoom)), weight: .semibold) : .headline).lineLimit(folded && zoom < 0.6 ? 2 : 1)
                Spacer()
                if !folded || zoom >= 0.5 { HStack(spacing: 3) {
                    ForEach(Array(mix.prefix(5).enumerated()), id: \.offset) { _, m in
                        let look = CanvasPresentation.look(refType: m.refType, studioKind: nil, insightKind: nil)
                        HStack(spacing: 1) {
                            Image(systemName: Self.symbol(refType: m.refType)).font(.caption2)
                            Text("\(m.count)").font(.caption2.monospacedDigit())
                        }
                        .foregroundStyle(Color(canvasHex: look.hex)).help("\(look.label) · \(m.count)")
                    }
                } }
                Text("\(members.count)").font(.caption).foregroundStyle(.secondary)
                if chosen {
                    Button(role: .destructive) { engine.removeNodes([card.id] + members.map(\.id)); selection.remove(card.id) } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless).controlSize(.mini).help("Remove the card and its threads")
                }
            }
            if folded && zoom < 0.6 { EmptyView() }
            else if let s = topic?.summary, !s.isEmpty { Text(s).font(.caption).foregroundStyle(.secondary).lineLimit(folded ? 2 : 1) }
            else if folded { Text(members.prefix(3).map(\.title).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: width(card), height: height(card), alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14).fill(folded ? Color.accentColor.opacity(0.10) : Color(nsColor: .windowBackgroundColor)))
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.accentColor.opacity(folded ? 0 : 0.06)))
        .shadow(color: .black.opacity(folded ? 0 : (dark ? 0.5 : 0.18)), radius: folded ? 0 : 18, y: folded ? 0 : 6)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(chosen ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: chosen ? 2 : 1))
        .overlay(alignment: .bottomTrailing) { if chosen && !folded { resizeGrip(card) } }
        .onTapGesture(count: 2) { if folded { collapsed.remove(card.id) } else { collapsed.insert(card.id) }; fly(to: card) }
        .onTapGesture { select(card.id) }
        .gesture(dragGesture(card))
        .contextMenu {
            Button("Fly here") { fly(to: card) }
            Button(folded ? "Open the card" : "Fold the card") { toggleFold(card.id) }
            Button("Remove the card and its threads", role: .destructive) { engine.removeNodes([card.id] + members.map(\.id)); selection.remove(card.id) }
        }
        .animation(.easeInOut(duration: 0.18), value: folded)
    }

    private func toggleFold(_ id: String) { if collapsed.contains(id) { collapsed.remove(id) } else { collapsed.insert(id) } }

    // MARK: chips

    private func chip(_ n: CanvasNode) -> some View {
        let gap = n.snapshot.metadata?.gap
        let due = scene.due.contains(n.id)
        let chosen = selection.contains(n.id)
        let look = CanvasPresentation.look(refType: n.kind == CanvasNode.artifactKind ? n.refType : (n.kind == CanvasNode.chatKind ? (n.refType ?? "chat_turn") : n.kind), studioKind: n.snapshot.metadata?.studioKind, insightKind: n.snapshot.metadata?.insightKind)
        let tint = Color(canvasHex: look.hex)
        let rank = ranks[n.id]
        let dots = scene.dots[n.id] ?? []
        let orphan = n.kind == CanvasNode.chatKind && n.topicId == nil
        let depth = n.snapshot.metadata?.sources ?? 0
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: Self.symbol(n)).foregroundStyle(tint)
                Text(look.label).font(.caption2.weight(.semibold)).foregroundStyle(tint)
                if let rank { Text("\(rank.index)/\(rank.total)").font(.caption2.monospacedDigit()).foregroundStyle(.tertiary).help("Thread \(rank.index) of \(rank.total) in this card, by time") }
                Spacer(minLength: 2)
                if gap != nil { Image(systemName: "questionmark.circle.fill").foregroundStyle(.orange).help(gap!) }
                if due { Image(systemName: "brain").foregroundStyle(.purple).help("Due for review") }
                if n.kind == CanvasNode.chatKind, n.snapshot.metadata?.answered == false { Image(systemName: "circle.dashed").foregroundStyle(.orange).help("Still open: the answer did not settle it") }
                Button { openWindow(for: n) } label: { Image(systemName: look.playable ? "play.circle" : "arrow.up.forward.square").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).help(look.playable ? "Play here" : "Open here")
            }
            Text(n.title).font(.callout.weight(.medium)).lineLimit(2)
            if let found = n.snapshot.metadata?.researchInsight, !found.isEmpty {
                Label(found, systemImage: "lightbulb").font(.caption).italic().foregroundStyle(Color(canvasHex: "#f43f5e")).lineLimit(2).help("Looked up while you were away: " + found)
            } else if let p = n.snapshot.metadata?.preview, !p.isEmpty { Text(p).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
            else if n.kind == CanvasNode.noteKind { Text(n.snapshot.payload).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                if depth > 0, n.kind == CanvasNode.chatKind {
                    HStack(spacing: 2) { ForEach(0..<min(depth, 5), id: \.self) { _ in Circle().fill(Color.secondary.opacity(0.5)).frame(width: 4, height: 4) } }
                        .help("\(depth) source\(depth == 1 ? "" : "s") behind the answer")
                }
                if orphan { Text("explore?").font(.caption2).padding(.horizontal, 5).padding(.vertical, 1).background(Color.accentColor.opacity(0.12), in: Capsule()).onTapGesture { intentFor = n }.help("Not in a card yet: say what you were exploring") }
                Spacer(minLength: 0)
                ForEach(Array(dots), id: \.id) { c in
                    let other = c.a == n.id ? c.b : c.a
                    Circle().fill(Color(canvasHex: "#f59e0b").opacity(0.5 + c.score * 0.5)).frame(width: 9, height: 9)
                        .overlay(Circle().stroke(Color(canvasHex: "#f59e0b"), lineWidth: 1))
                        .help("Suggested: “\(layout.node(other)?.title ?? other)” (\(SafeMath.percent(c.score))%). Click to join them.")
                        .onTapGesture { engine.connect(n.id, other); selection = [n.id, other] }
                }
            }
        }
        .padding(10)
        .frame(width: width(n), height: height(n), alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)).shadow(color: .black.opacity(0.12), radius: 3, y: 1))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(chosen ? Color.accentColor : tint.opacity(0.55), style: StrokeStyle(lineWidth: chosen ? 2 : 1, dash: orphan ? [5, 3] : [])))
        .overlay(alignment: .leading) { Rectangle().fill(tint).frame(width: 3).clipShape(RoundedRectangle(cornerRadius: 10)).padding(.vertical, 8) }
        .overlay(alignment: .trailing) { linkHandle(n) }
        .overlay(alignment: .bottomTrailing) { if chosen { resizeGrip(n) } }
        .opacity(CanvasPresentation.recency(n.createdAt))
        .onTapGesture(count: 2) { openWindow(for: n) }
        .onTapGesture { select(n.id) }
        .gesture(dragGesture(n))
        .contextMenu { nodeMenu(n) }
    }

    /// The handle on a chip's right edge: drag it onto another chip to join the two with a line of yours.
    private func linkHandle(_ n: CanvasNode) -> some View {
        Circle().fill(Color(canvasHex: "#8b5cf6").opacity(linking?.from == n.id ? 1 : 0.55)).frame(width: 11, height: 11)
            .overlay(Circle().stroke(Color(nsColor: .controlBackgroundColor), lineWidth: 1.5))
            .offset(x: 5.5)
            .help("Drag onto another chip to connect them")
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .named("map"))
                    .onChanged { v in linking = (n.id, v.location) }
                    .onEnded { v in
                        linking = nil
                        if let target = layout.threads.first(where: { $0.id != n.id && !hidden.nodes.contains($0.id) && rect($0).contains(v.location) }) {
                            engine.connect(n.id, target.id); selection = [n.id, target.id]
                        } else if let card = layout.topicCards.first(where: { collapsed.contains($0.id) && rect($0).contains(v.location) }) {
                            collapsed.remove(card.id)
                        }
                    }
            )
    }

    private func resizeGrip(_ n: CanvasNode) -> some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
            .padding(3).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 3)).padding(3)
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .named("map"))
                    .onChanged { v in
                        let r = rect(n)
                        let minW = n.isTopic ? 300.0 : 160.0, minH = n.isTopic ? 140.0 : 72.0
                        engine.resize(n.id, width: max(minW, v.location.x - r.minX), height: max(minH, v.location.y - r.minY))
                    }
                    .onEnded { _ in engine.save() }
            )
    }

    /// Measured in the map's own space (the "map" coordinate space is the unscaled layout, so no zoom arithmetic),
    /// not the chip's: a chip's local space moves with the chip, which fed each step back into the next.
    private func dragGesture(_ n: CanvasNode) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("map"))
            .onChanged { v in
                if dragging?.id != n.id { dragging = (n.id, CGPoint(x: n.x, y: n.y)) }
                guard let d = dragging, let current = layout.node(n.id) else { return }
                let nx = d.start.x + v.translation.width, ny = d.start.y + v.translation.height
                let ddx = nx - current.x, ddy = ny - current.y
                engine.move(n.id, x: nx, y: ny)
                if n.isTopic {       // the card carries its threads
                    for m in layout.members(of: n.id) { engine.move(m.id, x: m.x + ddx, y: m.y + ddy) }
                }
            }
            .onEnded { _ in dragging = nil; engine.save() }
    }

    private func select(_ id: String) {
        mapFocused = true
        if NSEvent.modifierFlags.contains(.shift) || NSEvent.modifierFlags.contains(.command) { if selection.contains(id) { selection.remove(id) } else { selection.insert(id) } }
        else { selection = [id] }
    }

    @ViewBuilder private func nodeMenu(_ n: CanvasNode) -> some View {
        Button("Open here") { openWindow(for: n) }
        Button("Open in its pane") { open(n) }
        Button("Fly here") { fly(to: n) }
        if selection.count == 2, selection.contains(n.id) {
            let other = selection.first { $0 != n.id }!
            Button("Connect these two") { engine.connect(n.id, other) }
        }
        if n.kind == CanvasNode.chatKind { Button("Perspectives on this…") { openPerspectives(n) } }
        if n.kind == CanvasNode.chatKind, n.topicId == nil { Button("What was I exploring here?…") { intentFor = n } }
        Button("Keep as finding") { keep(n) }
        Divider()
        Button("Remove from the map", role: .destructive) { engine.removeNode(n.id); selection.remove(n.id) }
    }

    // MARK: floating windows

    private func openWindow(for n: CanvasNode) {
        if let i = windows.firstIndex(where: { $0.nodeId == n.id && $0.content == .node }) { bringToFront(windows[i].id); return }
        let origin = CGPoint(x: 40 + Double(windows.count % 4) * 28, y: 40 + Double(windows.count % 4) * 28)
        let size: CGSize = n.kind == CanvasNode.noteKind ? CGSize(width: 380, height: 260) : CGSize(width: 560, height: 420)
        push(FloatingWindow(nodeId: n.id, title: n.title, content: .node, frame: CGRect(origin: origin, size: size)))
    }
    private func openPerspectives(_ n: CanvasNode) {
        if let i = windows.firstIndex(where: { $0.nodeId == n.id && $0.content == .perspectives }) { bringToFront(windows[i].id); return }
        push(FloatingWindow(nodeId: n.id, title: "Perspectives: \(n.title)", content: .perspectives, frame: CGRect(x: 60, y: 60, width: 600, height: 440)))
    }
    private func push(_ w: FloatingWindow) {
        if windows.count >= 4 { windows.removeFirst() }      // the old map kept four
        windows.append(w)
    }
    private func bringToFront(_ id: UUID) {
        guard let i = windows.firstIndex(where: { $0.id == id }), i != windows.count - 1 else { return }
        let w = windows.remove(at: i); windows.append(w)
    }

    // MARK: minimap

    /// The whole map, small, with the view's window on it; click or drag to fly there.
    private var minimap: some View {
        let b = bounds
        let w = 160.0, h = max(48, min(120, 160 * b.height / max(1, b.width)))
        let sx = w / max(1, b.width), sy = h / max(1, b.height)
        let seen = visibleMapRect
        return Canvas { ctx, _ in
            ctx.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerRadius: 6), with: .color(Color(nsColor: .controlBackgroundColor).opacity(0.92)))
            for c in layout.topicCards {
                let r = rect(c)
                ctx.fill(Path(roundedRect: CGRect(x: (r.minX - b.minX) * sx, y: (r.minY - b.minY) * sy, width: max(3, r.width * sx), height: max(3, r.height * sy)), cornerRadius: 2), with: .color(Color.accentColor.opacity(0.3)))
            }
            for n in layout.threads where !hidden.nodes.contains(n.id) {
                let r = rect(n)
                let look = CanvasPresentation.look(refType: n.kind == CanvasNode.artifactKind ? n.refType : n.kind, studioKind: n.snapshot.metadata?.studioKind, insightKind: n.snapshot.metadata?.insightKind)
                ctx.fill(Path(CGRect(x: (r.minX - b.minX) * sx, y: (r.minY - b.minY) * sy, width: max(2, r.width * sx), height: max(2, r.height * sy))), with: .color(Color(canvasHex: look.hex).opacity(0.8)))
            }
            if seen.width > 0 {
                let v = CGRect(x: (seen.minX - b.minX) * sx, y: (seen.minY - b.minY) * sy, width: seen.width * sx, height: seen.height * sy)
                    .intersection(CGRect(x: 0, y: 0, width: w, height: h))
                if !v.isNull, v.width > 0 {
                    ctx.fill(Path(roundedRect: v, cornerRadius: 2), with: .color(Color.primary.opacity(0.08)))
                    ctx.stroke(Path(roundedRect: v, cornerRadius: 2), with: .color(.secondary), lineWidth: 1)
                }
            }
        }
        .frame(width: w, height: h)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    let mx = v.location.x / sx + b.minX, my = v.location.y / sy + b.minY
                    pan = CGSize(width: viewSize.width / 2 - mx * zoom, height: viewSize.height / 2 - my * zoom)
                }
        )
        .help("The whole map, and where you are; click or drag to look there")
    }

    // MARK: inspector

    private var inspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let n = picked { nodeDetail(n) }
                else if selection.count > 1 {
                    Text("\(selection.count) selected").font(.headline)
                    if selection.count == 2 { Button("Connect these two") { let ids = Array(selection); engine.connect(ids[0], ids[1]) } }
                    Text("Ask a question below and the answer will use only the sources behind these.").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(notebook?.title ?? "Canvas").font(.headline)
                    Text("\(layout.threads.count) things on the map · \(layout.topicCards.count) cards · \(layout.edges.filter { $0.state == "user" }.count) connections you drew")
                        .font(.caption).foregroundStyle(.secondary)
                    awayLine
                    if !layout.orphans.isEmpty { Text("\(layout.orphans.count) question\(layout.orphans.count == 1 ? "" : "s") not in a card yet. Click “explore?” on one and say what you were exploring; it joins or starts a card.").font(.caption).foregroundStyle(.secondary) }
                    Text("Double-click a card to fly into it; double-click a chip to open it here. Drag the violet handle on a chip's right edge onto another to connect them. Amber dots are suggestions.").font(.caption).foregroundStyle(.secondary)
                    cardList
                    legend
                }
                if let lastAnswer {
                    Divider()
                    Text("Answer").font(.subheadline.weight(.semibold))
                    MarkdownText(text: lastAnswer).textSelection(.enabled)
                }
            }
            .padding(12)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    /// What the map did on its own while the Mac was quiet: lavender connections, and a web lookup when its owner was away.
    @ViewBuilder private var awayLine: some View {
        let drawn = layout.edges.filter { $0.meta["origin"] == CanvasIdle.origin && $0.state == "curator" }.count
        let looked = layout.nodes.filter { $0.snapshot.metadata?.researchInsight != nil }.count
        let report = notebookId.flatMap { Agents.canvasIdle.reports[$0] }
        if drawn > 0 || looked > 0 {
            let when = report.map { ", last at " + $0.when.formatted(date: .omitted, time: .shortened) } ?? ""
            Text("While you were away\(when): \(drawn) connection\(drawn == 1 ? "" : "s") drawn" + (looked > 0 ? ", \(looked) question\(looked == 1 ? "" : "s") looked up on the web (rose lines)" : "") + ".")
                .font(.caption).foregroundStyle(.secondary)
        } else {
            Text("Left alone for ten minutes, the map draws the connections it is sure of (lavender); away for half an hour with a network, it looks one gap up on the web (rose). Offline it only connects.")
                .font(.caption2).foregroundStyle(.tertiary)
        }
        if let r = report {
            let did = r.note ?? "\(r.connections) connection\(r.connections == 1 ? "" : "s") drawn" + (r.researched.map { ", looked up “\($0.prefix(50))”" } ?? "")
            Text("Last pass at \(r.when.formatted(date: .omitted, time: .shortened)): \(did).").font(.caption2).foregroundStyle(.secondary)
        }
        HStack(spacing: 6) {
            Text(Agents.canvasIdle.standing).font(.caption2).foregroundStyle(.tertiary)
            Spacer()
            Button("Run the away-time pass now") { Task { await Agents.canvasIdle.runNow() } }
                .controlSize(.mini).disabled(Agents.canvasIdle.running || engine.working)
                .help("What the map would do on its own after half an hour away, without the wait")
        }
    }

    /// Every card, newest first, with what it holds; click one to fly there.
    @ViewBuilder private var cardList: some View {
        let cards = layout.topicCards.sorted { ($0.createdAt ?? "") > ($1.createdAt ?? "") }
        if !cards.isEmpty {
            Text("Cards").font(.caption.weight(.semibold)).padding(.top, 6)
            ForEach(cards) { c in
                let n = layout.members(of: c.id).count
                Button { selection = [c.id]; fly(to: c) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: collapsed.contains(c.id) ? "chevron.right" : "chevron.down").font(.caption2).foregroundStyle(.tertiary).frame(width: 10)
                        Text(c.title).font(.caption).lineLimit(1)
                        Spacer()
                        Text("\(n)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Lines").font(.caption.weight(.semibold)).padding(.top, 6)
            ForEach(CanvasPresentation.edgeStyles, id: \.state) { s in
                HStack(spacing: 8) {
                    Path { p in p.move(to: CGPoint(x: 0, y: 6)); p.addLine(to: CGPoint(x: 28, y: 6)) }
                        .stroke(Color(canvasHex: s.hex), style: StrokeStyle(lineWidth: s.width, dash: s.dash.map { CGFloat($0) })).frame(width: 28, height: 12)
                    Text(s.label + (s.directed ? " →" : "")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder private func nodeDetail(_ n: CanvasNode) -> some View {
        let look = CanvasPresentation.look(refType: n.kind == CanvasNode.artifactKind ? n.refType : (n.isTopic ? "topic" : n.kind), studioKind: n.snapshot.metadata?.studioKind, insightKind: n.snapshot.metadata?.insightKind)
        HStack { Image(systemName: Self.symbol(n)).foregroundStyle(Color(canvasHex: look.hex)); Text(n.isTopic ? "Card" : look.label).font(.caption).foregroundStyle(.secondary); Spacer()
            if let s = n.createdAt, let d = CanvasPresentation.date(s) { Text(d.formatted(.relative(presentation: .named))).font(.caption2).foregroundStyle(.tertiary) } }
        Text(n.title).font(.headline)
        if n.isTopic, let t = layout.topics.first(where: { $0.id == n.id }) {
            if !t.summary.isEmpty { Text(t.summary).font(.callout) }
            let mix = CanvasPresentation.composition(layout)[n.id] ?? []
            Text(mix.map { "\(CanvasPresentation.look(refType: $0.refType, studioKind: nil, insightKind: nil).label) · \($0.count)" }.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Fly here") { fly(to: n) }
                Button(collapsed.contains(n.id) ? "Open the card" : "Fold the card") { toggleFold(n.id) }
            }
            .controlSize(.small)
            let members = layout.members(of: n.id).sorted { ($0.createdAt ?? "") < ($1.createdAt ?? "") }
            if !members.isEmpty {
                Text("In this card").font(.subheadline.weight(.semibold))
                ForEach(members) { m in
                    HStack(spacing: 6) {
                        Image(systemName: Self.symbol(m)).foregroundStyle(Self.tint(m)).font(.caption)
                        Text(m.title).font(.caption).lineLimit(1)
                        Spacer()
                        Button { selection = [m.id]; fly(to: m) } label: { Image(systemName: "scope") }.buttonStyle(.borderless).help("Fly to it")
                        Button { openWindow(for: m) } label: { Image(systemName: "arrow.up.forward.square") }.buttonStyle(.borderless).help("Open here")
                    }
                }
            }
        } else {
            Text(n.snapshot.payload.replacingOccurrences(of: "**", with: "")).font(.callout).textSelection(.enabled).lineLimit(14)
        }
        if let gap = n.snapshot.metadata?.gap { Label(gap, systemImage: "questionmark.circle").font(.caption).foregroundStyle(.orange) }
        researchLine(n)
        if let intent = n.intent, !intent.isEmpty { Label(intent, systemImage: "sparkle").font(.caption).foregroundStyle(.secondary) }
        connections(n)
        HStack {
            Button("Open here") { openWindow(for: n) }.disabled(n.isTopic)
            Button("Open in its pane") { open(n) }.disabled(n.isTopic)
            Button("Keep as finding") { keep(n) }.disabled(n.isTopic)
            if n.kind == CanvasNode.chatKind, n.topicId == nil { Button("What was I exploring?") { intentFor = n } }
        }
        .controlSize(.small)
        if n.kind == CanvasNode.chatKind || n.kind == CanvasNode.artifactKind {
            HStack(spacing: 6) {
                Text("Recall").font(.caption).foregroundStyle(.secondary)
                ForEach(CanvasRecall.Grade.allCases, id: \.rawValue) { g in Button(g.rawValue.capitalized) { engine.grade(n.id, g) } }
                if let s = layout.recall[n.id] { Text("next \(s.nextDue.formatted(date: .abbreviated, time: .omitted))").font(.caption2).foregroundStyle(.tertiary) }
            }
            .controlSize(.mini)
        }
    }

    /// What the away-time pass found on the web about this question, with where it came from.
    @ViewBuilder private func researchLine(_ n: CanvasNode) -> some View {
        if let found = n.snapshot.metadata?.researchInsight, !found.isEmpty {
            Label(found, systemImage: "lightbulb").font(.caption).foregroundStyle(Color(canvasHex: "#f43f5e"))
            if let u = n.snapshot.metadata?.researchUrl, let url = URL(string: u) { Link("Read where it came from", destination: url).font(.caption) }
        }
    }

    @ViewBuilder private func connections(_ n: CanvasNode) -> some View {
        let joined = layout.edges.filter { $0.touches(n.id) && $0.state != "provenance" }
        let made = layout.edges.filter { $0.touches(n.id) && $0.state == "provenance" }
        if !joined.isEmpty {
            Text("Connections").font(.subheadline.weight(.semibold))
            ForEach(joined) { e in
                let st = CanvasPresentation.style(for: e.state)
                HStack {
                    Circle().fill(Color(canvasHex: st.hex)).frame(width: 7, height: 7)
                    Text(layout.node(e.other(than: n.id))?.title ?? "—").font(.caption).lineLimit(1)
                    Spacer()
                    Text(e.state == "tension" ? (e.meta["severity"] ?? "disagree") : (CanvasPresentation.caption(e).isEmpty ? st.label : CanvasPresentation.caption(e))).font(.caption2).foregroundStyle(Color(canvasHex: st.hex)).lineLimit(1)
                    if e.state == "user" || e.state == "curator" || e.state == "researched" { Button { engine.removeEdge(e.id) } label: { Image(systemName: "xmark.circle") }.buttonStyle(.borderless) }
                }
                if e.state == "tension", let a = e.meta["claim_a"], let b = e.meta["claim_b"] {
                    Text("“\(a)” vs “\(b)”").font(.caption2).foregroundStyle(.secondary).lineLimit(3)
                }
            }
        }
        if !made.isEmpty {
            Text("Made from").font(.subheadline.weight(.semibold))
            ForEach(made) { e in
                Button { selection = [e.other(than: n.id)] } label: { Label(layout.node(e.other(than: n.id))?.title ?? "—", systemImage: e.source == n.id ? "arrow.right" : "arrow.left").font(.caption).lineLimit(1) }.buttonStyle(.plain)
            }
        }
    }

    private var gapsList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What to explore next").font(.headline)
            Text("Questions this notebook answered weakly.").font(.caption).foregroundStyle(.secondary)
            ForEach(engine.gaps) { g in
                VStack(alignment: .leading, spacing: 2) {
                    Text(g.question).font(.callout).lineLimit(2)
                    Text(g.reason).font(.caption).foregroundStyle(.orange)
                }
                .onTapGesture {
                    let id = CanvasNode.derivedId(refType: "exploration_query", refId: g.refId)
                    selection = [id]; showGaps = false
                    if let n = layout.node(id) { fly(to: n) }
                }
            }
        }
        .padding(14).frame(width: 360)
    }

    // MARK: ask about a selection

    private var askBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "bubble.left.and.text.bubble.right").foregroundStyle(.secondary)
            TextField(selection.isEmpty ? "Ask about this notebook; the answer joins the map" : "Ask about the \(selection.count) selected…", text: $question)
                .textFieldStyle(.plain)
                .onSubmit { ask() }
            Button("Ask") { ask() }.disabled(question.trimmingCharacters(in: .whitespaces).isEmpty || engine.working || notebook == nil)
            Button { addNote() } label: { Label("Add a note", systemImage: "note.text.badge.plus") }
        }
        .controlSize(.small)
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private func ask() {
        guard let notebook else { return }
        let q = question.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        question = ""
        Task {
            lastAnswer = await engine.chat(q, selection: Array(selection), notebook: notebook, library: library)
            if lastAnswer != nil, let made = layout.nodes.last { selection = [made.id]; if let t = made.topicId { collapsed.remove(t) } }
        }
    }

    private func addNote() {
        let anchor = picked.map { ($0.x, $0.y + height($0) + CanvasPopulate.chipGap) } ?? (0.0, (layout.nodes.map { $0.y + height($0) }.max() ?? 0) + CanvasPopulate.chipGap)
        engine.addNote("New note", near: anchor)
        if let made = layout.nodes.last { selection = [made.id]; openWindow(for: made) }
    }

    /// Opens the thing in its own pane (the old "open in Studio / Sources" path).
    private func open(_ n: CanvasNode) {
        guard let notebookId else { return }
        switch n.kind {
        case CanvasNode.sourceKind:
            if let id = n.refId { openWindow(id: "source", value: SourceWindowKey(notebookId: notebookId, sourceId: id, name: n.title)) }
        case CanvasNode.artifactKind:
            if n.refType == "insight" { model.insightOpenRequest = n.refId; model.selection = .insights }
            else { model.studioOpenRequest = n.refId; model.selection = .studio }
        default:
            library.query = n.title
            model.selection = .notebook(notebookId)
        }
    }

    private func keep(_ n: CanvasNode) {
        guard let notebookId else { return }
        let kind: Finding.Kind = n.kind == CanvasNode.sourceKind ? .source : (n.kind == CanvasNode.noteKind ? .note : .answer)
        FindingsStore.save(Finding(notebookId: notebookId, kind: kind, title: n.title, text: n.snapshot.payload.replacingOccurrences(of: "**", with: ""), refs: n.sourceIds))
        NotificationCenter.default.post(name: .findingsChanged, object: nil)
    }

    // MARK: looks

    static func symbol(_ n: CanvasNode) -> String {
        switch n.kind {
        case CanvasNode.sourceKind: return "doc"
        case CanvasNode.noteKind: return "note.text"
        case CanvasNode.topicKind: return "square.stack.3d.up"
        case CanvasNode.artifactKind:
            if let k = n.snapshot.metadata?.studioKind, let kind = StudioItem.Kind(rawValue: k) { return kind.symbol }
            if let k = n.snapshot.metadata?.insightKind, let kind = Insight.Kind(rawValue: k) { return kind.symbol }
            return "sparkles"
        default: return n.refType == "canvas_answer" ? "text.bubble" : "bubble.left.and.bubble.right"
        }
    }
    static func symbol(refType: String) -> String {
        switch refType {
        case "audio": return "waveform"; case "video": return "film"; case "quiz": return "checklist"; case "cards": return "rectangle.stack"
        case "visual", "infographic": return "chart.bar.doc.horizontal"; case "doc", "document": return "doc.text"; case "source": return "doc"; case "note": return "note.text"
        case "insight": return "sparkles"; case "canvas_answer": return "text.bubble"
        default: return "bubble.left.and.bubble.right"
        }
    }
    static func tint(_ n: CanvasNode) -> Color {
        Color(canvasHex: CanvasPresentation.look(refType: n.kind == CanvasNode.artifactKind ? n.refType : n.kind, studioKind: n.snapshot.metadata?.studioKind, insightKind: n.snapshot.metadata?.insightKind).hex)
    }
    static func kindLabel(_ n: CanvasNode) -> String {
        n.isTopic ? "Card" : CanvasPresentation.look(refType: n.kind == CanvasNode.artifactKind ? n.refType : n.kind, studioKind: n.snapshot.metadata?.studioKind, insightKind: n.snapshot.metadata?.insightKind).label
    }
}

extension Color {
    /// "#rrggbb" to a colour; anything else reads grey (the old map's stroke colours).
    init(canvasHex hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { self = .gray; return }
        self.init(red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255, blue: Double(v & 0xff) / 255)
    }
}

// MARK: - the wheel over the map

/// Catches the trackpad and the mouse wheel over the map, which SwiftUI has no event for: two-finger scroll slides
/// the map, a pinch or a mouse wheel (or ⌘-scroll) flies in and out around the pointer. A local event monitor, so
/// chips and cards above still get every click; events over a floating window are left to it.
struct CanvasWheelCatcher: NSViewRepresentable {
    let onPan: @MainActor (CGFloat, CGFloat) -> Void
    let onZoom: @MainActor (CGPoint, CGFloat) -> Void
    let isBlocked: @MainActor (CGPoint) -> Bool

    func makeNSView(context: Context) -> Catcher {
        let v = Catcher()
        v.onPan = onPan; v.onZoom = onZoom; v.isBlocked = isBlocked
        v.install()
        return v
    }
    func updateNSView(_ v: Catcher, context: Context) { v.onPan = onPan; v.onZoom = onZoom; v.isBlocked = isBlocked }
    static func dismantleNSView(_ v: Catcher, coordinator: ()) { v.uninstall() }

    final class Catcher: NSView {
        var onPan: (@MainActor (CGFloat, CGFloat) -> Void)?
        var onZoom: (@MainActor (CGPoint, CGFloat) -> Void)?
        var isBlocked: (@MainActor (CGPoint) -> Bool)?
        private var monitor: Any?

        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }        // never in the way of a click

        func install() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify]) { [weak self] event in
                guard let self else { return event }
                return MainActor.assumeIsolated { self.take(event) } ? nil : event
            }
        }
        func uninstall() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        /// True when the event was over the map and used.
        private func take(_ event: NSEvent) -> Bool {
            guard let window, event.window === window else { return false }
            let p = convert(event.locationInWindow, from: nil)
            guard bounds.contains(p), !(isBlocked?(p) ?? false) else { return false }
            if event.type == .magnify {
                onZoom?(p, 1 + event.magnification)
                return true
            }
            if event.modifierFlags.contains(.command) || !event.hasPreciseScrollingDeltas {
                let d = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 6
                onZoom?(p, exp(d * 0.01))
            } else {
                onPan?(event.scrollingDeltaX, event.scrollingDeltaY)
            }
            return true
        }
    }
}

// MARK: - floating windows

/// A window floating over the map, showing the real thing behind a chip (the old FloatingWindow: at most four,
/// draggable, resizable, Esc closes the top one).
struct FloatingWindow: Identifiable, Hashable {
    enum Content: Hashable { case node, perspectives }
    let id = UUID()
    let nodeId: String
    let title: String
    let content: Content
    var frame: CGRect
}

struct FloatingWindowView: View {
    let window: FloatingWindow
    let engine: CanvasEngine
    let library: LibraryModel
    let notebookId: String
    let onClose: () -> Void
    let onFront: () -> Void
    let onMove: (CGRect) -> Void
    let onAsk: (String) -> Void
    @State private var dragStart: CGRect?

    private var node: CanvasNode? { engine.layout.node(window.nodeId) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { onClose() } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain).help("Close (Esc)")
                Text(window.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer()
                Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(.bar)
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { v in
                        if dragStart == nil { dragStart = window.frame; onFront() }
                        guard let s = dragStart else { return }
                        onMove(CGRect(x: max(0, s.minX + v.translation.width), y: max(0, s.minY + v.translation.height), width: s.width, height: s.height))
                    }
                    .onEnded { _ in dragStart = nil }
            )
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: window.frame.width, height: window.frame.height)
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.3)))
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary).padding(6)
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { v in
                            if dragStart == nil { dragStart = window.frame; onFront() }
                            guard let s = dragStart else { return }
                            onMove(CGRect(x: s.minX, y: s.minY, width: max(300, s.width + v.translation.width), height: max(200, s.height + v.translation.height)))
                        }
                        .onEnded { _ in dragStart = nil }
                )
        }
        .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
        .offset(x: window.frame.minX, y: window.frame.minY)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onTapGesture { onFront() }
    }

    @ViewBuilder private var content: some View {
        if let n = node {
            switch window.content {
            case .perspectives: PerspectivesWindow(question: n.title, notebookId: notebookId, library: library)
            case .node:
                switch n.kind {
                case CanvasNode.artifactKind:
                    if n.refType == "insight" { InsightWindow(id: n.refId ?? "", notebookId: notebookId) }
                    else if let item = StudioStore.all(notebook: notebookId).first(where: { $0.id == n.refId }) { StudioItemDetail(item: item) }
                    else { missing("That Studio item is no longer in the library.") }
                case CanvasNode.sourceKind: CanvasSourceWindow(node: n, notebookId: notebookId, library: library)
                case CanvasNode.noteKind: NoteWindow(node: n, engine: engine)
                default: QuestionWindow(node: n, onAsk: onAsk)
                }
            }
        } else { missing("That chip is no longer on the map.") }
    }

    private func missing(_ s: String) -> some View { Text(s).font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity) }
}

/// A question and its answer, with the sources it read and a way to ask it again.
struct QuestionWindow: View {
    let node: CanvasNode
    let onAsk: (String) -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(node.title).font(.title3.weight(.semibold))
                if let s = node.snapshot.metadata?.sources, s > 0 { Text("\(s) source\(s == 1 ? "" : "s") read").font(.caption).foregroundStyle(.secondary) }
                if let gap = node.snapshot.metadata?.gap { Label(gap, systemImage: "questionmark.circle").font(.caption).foregroundStyle(.orange) }
                if let found = node.snapshot.metadata?.researchInsight, !found.isEmpty {
                    Label(found, systemImage: "lightbulb").font(.caption).foregroundStyle(Color(canvasHex: "#f43f5e"))
                    if let u = node.snapshot.metadata?.researchUrl, let url = URL(string: u) { Link("Read where it came from", destination: url).font(.caption) }
                }
                MarkdownText(text: node.snapshot.payload).textSelection(.enabled)
                if let t = node.snapshot.metadata?.topics, !t.isEmpty { FlowChips(words: t) }
                Button("Ask again on the map") { onAsk(node.title) }.controlSize(.small)
            }
            .padding(14)
        }
    }
}

/// A source's full text.
struct CanvasSourceWindow: View {
    let node: CanvasNode
    let notebookId: String
    let library: LibraryModel
    @State private var text: String?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if let text { Text(text.isEmpty ? node.snapshot.payload : text).font(.body).textSelection(.enabled) }
                else { ProgressView().controlSize(.small) }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        }
        .task { if let id = node.refId { text = await library.sourceText(notebook: notebookId, sourceId: id) } else { text = node.snapshot.payload } }
    }
}

/// A note, edited in place; saves as you type.
struct NoteWindow: View {
    let node: CanvasNode
    let engine: CanvasEngine
    @State private var text = ""
    var body: some View {
        TextEditor(text: $text)
            .font(.body).padding(8).scrollContentBackground(.hidden)
            .onAppear { text = node.snapshot.payload }
            .onChange(of: text) { _, t in engine.setNoteText(node.id, t) }
    }
}

/// An insight item by id, drawn with its own view.
struct InsightWindow: View {
    let id: String
    let notebookId: String
    @State private var tick = 0
    var body: some View {
        if let item = InsightStore.all(notebook: notebookId).first(where: { $0.id == id }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(item.title).font(.title3.weight(.semibold))
                    switch item.kind {
                    case .timeline: if let t = item.decode(TimelineInsight.self) { InsightTimelineView(timeline: t) }
                    case .graph: if let g = item.decode(GraphInsight.self) { InsightGraphView(graph: g).frame(minHeight: 320) }
                    case .contradictions: if let c = item.decode(ContradictionsInsight.self) { ContradictionsView(item: item, report: c, onChange: { tick += 1 }) }
                    case .comparison: if let c = item.decode(ComparisonInsight.self) { InsightComparisonView(comparison: c) }
                    case .perspectives: if let p = item.decode(PerspectivesInsight.self) { InsightPerspectivesView(perspectives: p) }
                    case .topics: if let t = item.decode(TopicsInsight.self) { InsightTopicsView(topics: t) }
                    }
                }
                .padding(14).id(tick)
            }
        } else {
            Text("That insight is no longer in the library.").font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// The old perspectives drawer: what each source says about a question, made on the spot and not kept.
struct PerspectivesWindow: View {
    let question: String
    let notebookId: String
    let library: LibraryModel
    @State private var engine = InsightEngine()
    @State private var made: PerspectivesInsight?
    @State private var failed: String?
    var body: some View {
        Group {
            if let made { ScrollView { InsightPerspectivesView(perspectives: made).padding(14) } }
            else if let failed { Text(failed).font(.callout).foregroundStyle(.secondary).padding(14) }
            else { VStack(spacing: 8) { ProgressView(); Text(engine.status.isEmpty ? "Asking each source…" : engine.status).font(.caption).foregroundStyle(.secondary) } }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            guard let nb = library.notebooks.first(where: { $0.id == notebookId }) else { failed = "The notebook is gone."; return }
            if let item = await engine.makePerspectives(in: nb, topic: question, library: library) {
                made = item.decode(PerspectivesInsight.self)
                InsightStore.delete(item)             // a passing look, not a kept insight
            } else { failed = engine.error ?? "No perspectives came back." }
        }
    }
}

/// Spaced-repetition review: each due chip in turn, its question first, then the answer, graded again / good / easy.
struct ReviewSheet: View {
    let engine: CanvasEngine
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var revealed = false
    private var due: [CanvasNode] { engine.due }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text("Review").font(.title2.weight(.semibold)); Spacer(); Text("\(min(index + 1, due.count)) of \(due.count)").foregroundStyle(.secondary) }
            if index < due.count {
                let n = due[index]
                Text(n.title).font(.headline)
                if revealed { ScrollView { Text(n.snapshot.payload.replacingOccurrences(of: "**", with: "")).font(.callout).textSelection(.enabled) }.frame(maxHeight: 260) }
                else { Button("Show the answer") { revealed = true }.keyboardShortcut(.space, modifiers: []) }
                HStack {
                    ForEach(CanvasRecall.Grade.allCases, id: \.rawValue) { g in
                        Button(g.rawValue.capitalized) { engine.grade(n.id, g); revealed = false; if index >= due.count { index = max(0, due.count - 1) } }
                            .keyboardShortcut(KeyEquivalent(Character(String(g == .again ? "1" : (g == .good ? "2" : "3")))), modifiers: [])
                    }
                    Spacer()
                    Button("Skip") { index = min(index + 1, due.count); revealed = false }
                }
                .disabled(!revealed)
            } else {
                Text("Nothing more is due. Well done.").foregroundStyle(.secondary)
            }
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.cancelAction) }
        }
        .padding(20).frame(width: 520)
    }
}

/// "What were you exploring here?" on an orphan question.
struct IntentSheet: View {
    let node: CanvasNode
    let done: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What were you exploring here?").font(.title3.weight(.semibold))
            Text(node.title).font(.callout).foregroundStyle(.secondary)
            TextField("In a few words, what this question was part of", text: $text).textFieldStyle(.roundedBorder).onSubmit { finish() }
            HStack { Spacer(); Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction); Button("Save") { finish() }.keyboardShortcut(.defaultAction).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty) }
        }
        .padding(20).frame(width: 460)
    }
    private func finish() { let t = text.trimmingCharacters(in: .whitespaces); guard !t.isEmpty else { return }; done(t); dismiss() }
}
