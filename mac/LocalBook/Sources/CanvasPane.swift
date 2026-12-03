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
    @State private var zoom = 1.0
    @State private var zoomAtPinch: Double?
    @State private var showCandidates = true
    @State private var showGaps = false
    @State private var reviewing = false
    @State private var question = ""
    @State private var lastAnswer: String?
    @State private var dragging: (id: String, start: CGPoint)?
    /// The map's extent held still while a chip is dragged: the extent follows the chips, so without this, dragging the
    /// outermost chip moved the origin under every other chip and the whole map stepped about with the pointer.
    @State private var frozenBounds: CGRect?
    @State private var linking: (from: String, to: CGPoint)?
    @State private var intentFor: CanvasNode?
    @State private var collapsed = Set<String>()
    @State private var window: CanvasPresentation.TimeWindow = CanvasPresentation.timeWindows[0]
    @State private var windows: [FloatingWindow] = []
    @State private var elicited: String?
    @State private var confirmRebuild = false
    @State private var pending = 0
    @State private var visible = CGRect.zero
    @State private var scroll = ScrollPosition(edge: .top)
    @State private var viewportSave: Task<Void, Never>?
    @FocusState private var mapFocused: Bool

    private var library: LibraryModel { model.library }
    private var notebook: LibraryNotebookInfo? { library.notebooks.first { $0.id == notebookId } }
    private var layout: CanvasLayout { engine.layout }
    private var picked: CanvasNode? { selection.count == 1 ? layout.node(selection.first!) : nil }
    private var hidden: (nodes: Set<String>, edges: Set<String>) { CanvasPresentation.hidden(layout, collapsed: collapsed, window: window.seconds) }
    private var ranks: [String: (index: Int, total: Int)] { CanvasPresentation.ranks(layout) }
    private var dark: Bool { colorScheme == .dark }
    private let pad = 160.0
    private static let foldedHeight = 72.0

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
        .sheet(isPresented: $reviewing) { ReviewSheet(engine: engine) }
        .sheet(item: $intentFor) { node in
            IntentSheet(node: node) { intent in
                Task {
                    let r = await engine.elicit(node.id, intent: intent, library: library)
                    var parts: [String] = []
                    if let j = r.joined, let card = layout.node(j) { parts.append("Joined “\(card.title)”."); collapsed.remove(j) } else { parts.append("Started a card of its own.") }
                    if !r.nearest.isEmpty { parts.append("Nearest: " + r.nearest.map { "\($0.title) (\(Int($0.score * 100))%)" }.joined(separator: ", ")) }
                    elicited = parts.joined(separator: " ")
                }
            }
        }
    }

    private func open(notebook id: String) {
        engine.open(notebook: id)
        selection = []; lastAnswer = nil; elicited = nil; windows = []; linking = nil
        collapsed = Set(layout.topicCards.map(\.id))         // folded by default, as the old map was
        zoom = layout.viewport.zoom > 0 ? min(2.5, max(0.3, layout.viewport.zoom)) : 1
        pending = engine.pendingCount(notebook: id)
        let v = layout.viewport
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            scroll.scrollTo(x: v.x, y: v.y)
        }
    }

    private func populate() {
        guard let notebook else { return }
        Task {
            let before = Set(layout.topicCards.map(\.id))
            await engine.populate(notebook: notebook, library: library)
            // New cards fold like the rest; cards that were open stay open.
            for c in layout.topicCards where !before.contains(c.id) { collapsed.insert(c.id) }
            pending = engine.pendingCount(notebook: notebook.id)
        }
    }

    /// Forgets the map and builds it again from the journey.
    private func rebuild() {
        guard let notebook else { return }
        Task {
            await engine.rebuildFromScratch(notebook: notebook, library: library)
            collapsed = Set(layout.topicCards.map(\.id)); selection = []; windows = []
            pending = engine.pendingCount(notebook: notebook.id)
        }
    }

    /// The old app kept every question in its database; this brings this notebook's over (and its map, when there is
    /// none here), then builds. The old folder is read through the entitlement, or chosen once when that is missing.
    private func bringOldJourney() {
        guard let notebook else { return }
        var folder = OldLibrary.find()?.folder
        if folder == nil {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.allowsMultipleSelection = false
            panel.directoryURL = OldLibrary.candidateFolders.first
            panel.prompt = "Use This Folder"
            panel.message = "Choose the folder of the LocalBook you had (Library › Application Support › LocalBook)."
            guard panel.runModal() == .OK, let url = panel.url else { return }
            _ = url.startAccessingSecurityScopedResource()
            folder = url
        }
        guard let folder else { return }
        let b = engine.bringOldJourney(folder: folder, notebook: notebook.id)
        if b.turns == 0 && b.canvases == 0 {
            elicited = "Nothing new there for \(notebook.title): no questions this notebook does not already have."
            return
        }
        elicited = "Brought \(b.turns) question\(b.turns == 1 ? "" : "s")" + (b.canvases > 0 ? " and the old map." : ".")
        open(notebook: notebook.id)
        populate()
    }

    // MARK: toolbar

    private var toolbar: some View {
        HStack(spacing: 8) {
            Menu {
                Button("Rebuild from scratch…") { confirmRebuild = true }.disabled(layout.nodes.isEmpty)
                Button("Bring the journey from the LocalBook you had…") { bringOldJourney() }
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
            Button { engine.tidy() } label: { Label("Tidy up", systemImage: "rectangle.3.group") }.disabled(layout.nodes.isEmpty)
            Menu {
                Button("Expand all") { collapsed = [] }
                Button("Collapse all") { collapsed = Set(layout.topicCards.map(\.id)) }
            } label: { Label("Cards", systemImage: "rectangle.on.rectangle") }
            .disabled(layout.topicCards.isEmpty)
            Group {
                Toggle(isOn: $showCandidates) { Label("Suggestions", systemImage: "circle.dotted") }.toggleStyle(.button).help("Amber dots on chips suggest partners; click one to join them")
                Button { engine.autoConnect() } label: { Label("Connect the confident ones", systemImage: "link") }
                    .disabled(engine.candidates.filter { $0.score >= 0.7 }.isEmpty)
            }
            Button { showGaps.toggle() } label: { Label("Gaps · \(engine.gaps.count)", systemImage: "questionmark.circle") }
                .popover(isPresented: $showGaps) { gapsList }
                .disabled(engine.gaps.isEmpty)
            Button { reviewing = true } label: { Label("Review · \(engine.due.count)", systemImage: "brain") }.disabled(engine.due.isEmpty)
            Spacer()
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
            .pickerStyle(.segmented).labelsHidden().frame(width: 180)
            .help("Show only the threads from this long ago; older ones hide without being removed")
            if outside > 0 { Text("−\(outside)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).help("\(outside) older thread\(outside == 1 ? "" : "s") hidden by the lens") }
        }
    }

    private var zoomControls: some View {
        HStack(spacing: 2) {
            Button { zoom = max(0.3, zoom - 0.15) } label: { Image(systemName: "minus.magnifyingglass") }
            Text("\(Int(zoom * 100))%").font(.caption.monospacedDigit()).frame(width: 40)
            Button { zoom = min(2.5, zoom + 0.15) } label: { Image(systemName: "plus.magnifyingglass") }
            Button { fit() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }.help("Fit the whole map")
        }
    }

    private func fit() {
        guard visible.width > 0, bounds.width > 0 else { zoom = 1; return }
        zoom = min(2.5, max(0.3, min(visible.width / zoom / bounds.width, visible.height / zoom / bounds.height) * zoom * 0.96))
        scroll.scrollTo(x: 0, y: 0)
    }

    private var empty: some View {
        let journey = notebook.map { engine.journeyCount(notebook: $0.id) } ?? 0
        let title = notebook?.title ?? "this notebook"
        return VStack(spacing: 10) {
            Image(systemName: "map").font(.system(size: 36)).foregroundStyle(.secondary)
            Text(journey == 0 ? "No journey yet" : "No map yet").font(.title3)
            if journey == 0 {
                Text("The map is \(title)'s learning journey: every question answered in Ask lands here the moment it finishes, with the sources it used, and gathers into cards with what Studio and Insights made. Ask a question to start it, or bring the questions you asked in the LocalBook you had.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460)
                Button("Bring the journey from the LocalBook you had…") { bringOldJourney() }.disabled(engine.working || notebook == nil)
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

    private var bounds: CGRect {
        if let frozenBounds { return frozenBounds }
        let xs = layout.nodes.map(\.x), ys = layout.nodes.map(\.y)
        let maxX = layout.nodes.map { $0.x + width($0) }.max() ?? 0
        let maxY = layout.nodes.map { $0.y + height($0) }.max() ?? 0
        return CGRect(x: (xs.min() ?? 0) - pad, y: (ys.min() ?? 0) - pad, width: maxX - (xs.min() ?? 0) + 2 * pad, height: maxY - (ys.min() ?? 0) + 2 * pad)
    }
    private func width(_ n: CanvasNode) -> Double { n.width ?? (n.isTopic ? 720 : CanvasPopulate.chipWidth) }
    private func height(_ n: CanvasNode) -> Double { n.isTopic && collapsed.contains(n.id) ? Self.foldedHeight : (n.height ?? (n.isTopic ? 300 : CanvasPopulate.chipHeight)) }
    private func point(_ n: CanvasNode) -> CGPoint { CGPoint(x: n.x - bounds.minX, y: n.y - bounds.minY) }
    private func rect(_ n: CanvasNode) -> CGRect { CGRect(origin: point(n), size: CGSize(width: width(n), height: height(n))) }
    private func centre(_ n: CanvasNode) -> CGPoint {
        let p = point(n)
        return CGPoint(x: p.x + width(n) / 2, y: p.y + (n.isTopic ? 18 : height(n) / 2))
    }
    /// Where an edge ends: the chip itself, or the folded card that holds it.
    private func anchor(_ id: String, nodes: [String: CanvasNode]) -> CGPoint? {
        guard let n = nodes[id] else { return nil }
        if let t = n.topicId, collapsed.contains(t), let card = nodes[t] { return centre(card) }
        return centre(n)
    }

    private var mapWithOverlays: some View {
        ZStack(alignment: .bottomTrailing) {
            map
            minimap.padding(12)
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

    private var map: some View {
        ScrollView([.horizontal, .vertical]) {
            ZStack(alignment: .topLeading) {
                dotted.contentShape(Rectangle()).onTapGesture { selection = []; mapFocused = true }
                edgesLayer
                ForEach(layout.topicCards) { card in topicCard(card).position(x: centre(card).x, y: point(card).y + height(card) / 2) }
                ForEach(layout.threads) { n in
                    if !hidden.nodes.contains(n.id) { chip(n).position(x: centre(n).x, y: centre(n).y) }
                }
                if let l = linking, let from = layout.node(l.from) {
                    Path { p in p.move(to: CGPoint(x: rect(from).maxX, y: centre(from).y)); p.addLine(to: l.to) }
                        .stroke(Color(canvasHex: "#8b5cf6"), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [6, 4]))
                        .allowsHitTesting(false)
                }
            }
            .coordinateSpace(name: "map")
            .frame(width: bounds.width, height: bounds.height)
            .scaleEffect(zoom, anchor: .topLeading)
            .frame(width: bounds.width * zoom, height: bounds.height * zoom)
        }
        .scrollPosition($scroll)
        .onScrollGeometryChange(for: CGRect.self) { g in g.visibleRect } action: { _, r in
            visible = r
            viewportSave?.cancel()
            let z = zoom
            viewportSave = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
                engine.saveViewport(CanvasViewport(x: r.minX, y: r.minY, zoom: z))
            }
        }
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { v in
                    if zoomAtPinch == nil { zoomAtPinch = zoom }
                    zoom = min(2.5, max(0.3, (zoomAtPinch ?? 1) * v.magnification))
                }
                .onEnded { _ in zoomAtPinch = nil }
        )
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
        .background(Color(nsColor: .textBackgroundColor))
    }

    /// The old map's dotted floor.
    private var dotted: some View {
        Canvas { ctx, size in
            let step = 24.0
            let ink = Color.secondary.opacity(dark ? 0.22 : 0.18)
            var x = 0.0
            while x < size.width {
                var y = 0.0
                while y < size.height { ctx.fill(Path(ellipseIn: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)), with: .color(ink)); y += step }
                x += step
            }
        }
    }

    private var edgesLayer: some View {
        Canvas { ctx, _ in
            let nodes = Dictionary(layout.nodes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let hiddenNow = hidden
            let fold = Set(collapsed)
            for e in layout.edges {
                // Edges hidden by the lens vanish; edges into a folded card land on the card.
                let aHidden = hiddenNow.nodes.contains(e.source) && !(nodes[e.source]?.topicId.map { fold.contains($0) } ?? false)
                let bHidden = hiddenNow.nodes.contains(e.target) && !(nodes[e.target]?.topicId.map { fold.contains($0) } ?? false)
                if aHidden || bHidden { continue }
                guard let a = anchor(e.source, nodes: nodes), let b = anchor(e.target, nodes: nodes), a != b else { continue }
                let st = CanvasPresentation.style(for: e.state)
                let alpha = CanvasPresentation.recency(e.createdAt) * (e.state == "provenance" ? 0.7 : 1)
                var p = Path(); p.move(to: a); p.addLine(to: b)
                ctx.stroke(p, with: .color(Color(canvasHex: st.hex).opacity(alpha)), style: StrokeStyle(lineWidth: st.width, lineCap: .round, dash: st.dash.map { CGFloat($0) }))
                if st.directed { arrow(ctx, from: a, to: b, color: Color(canvasHex: st.hex).opacity(alpha)) }
                let caption = CanvasPresentation.caption(e)
                if !caption.isEmpty {
                    let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                    let text = Text(caption).font(.caption2).foregroundStyle(Color(canvasHex: st.hex))
                    let r = ctx.resolve(text)
                    let size = r.measure(in: CGSize(width: 180, height: 40))
                    ctx.fill(Path(roundedRect: CGRect(x: mid.x - size.width / 2 - 4, y: mid.y - size.height / 2 - 2, width: size.width + 8, height: size.height + 4), cornerRadius: 4), with: .color(Color(nsColor: .textBackgroundColor).opacity(0.9)))
                    ctx.draw(r, at: mid)
                }
            }
            if showCandidates {
                let joined = Set(layout.edges.filter { $0.state != "candidate" }.map { [$0.source, $0.target].sorted().joined(separator: "|") })
                let st = CanvasPresentation.style(for: "candidate")
                for c in engine.candidates where c.score >= 0.7 && !joined.contains([c.a, c.b].sorted().joined(separator: "|")) {
                    guard !hiddenNow.nodes.contains(c.a), !hiddenNow.nodes.contains(c.b), let a = anchor(c.a, nodes: nodes), let b = anchor(c.b, nodes: nodes), a != b else { continue }
                    var p = Path(); p.move(to: a); p.addLine(to: b)
                    ctx.stroke(p, with: .color(Color(canvasHex: st.hex).opacity(0.25 + c.score * 0.3)), style: StrokeStyle(lineWidth: st.width, dash: st.dash.map { CGFloat($0) }))
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func arrow(_ ctx: GraphicsContext, from a: CGPoint, to b: CGPoint, color: Color) {
        let dx = b.x - a.x, dy = b.y - a.y
        let len = max(1, (dx * dx + dy * dy).squareRoot())
        let ux = dx / len, uy = dy / len
        // Stop short of the chip's edge so the head shows.
        let tip = CGPoint(x: b.x - ux * 46, y: b.y - uy * 20)
        let size = 7.0
        var head = Path()
        head.move(to: tip)
        head.addLine(to: CGPoint(x: tip.x - ux * size - uy * size * 0.6, y: tip.y - uy * size + ux * size * 0.6))
        head.addLine(to: CGPoint(x: tip.x - ux * size + uy * size * 0.6, y: tip.y - uy * size - ux * size * 0.6))
        head.closeSubpath()
        ctx.fill(head, with: .color(color))
    }

    // MARK: cards

    private func topicCard(_ card: CanvasNode) -> some View {
        let topic = layout.topics.first { $0.id == card.id }
        let folded = collapsed.contains(card.id)
        let members = layout.members(of: card.id)
        let mix = CanvasPresentation.composition(layout)[card.id] ?? []
        let chosen = selection.contains(card.id)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Button { toggleFold(card.id) } label: { Image(systemName: folded ? "chevron.right" : "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(width: 16) }
                    .buttonStyle(.plain).help(folded ? "Open the card" : "Fold the card")
                Text(card.title).font(.headline).lineLimit(1)
                Spacer()
                HStack(spacing: 3) {
                    ForEach(Array(mix.prefix(5).enumerated()), id: \.offset) { _, m in
                        let look = CanvasPresentation.look(refType: m.refType, studioKind: nil, insightKind: nil)
                        HStack(spacing: 1) {
                            Image(systemName: Self.symbol(refType: m.refType)).font(.caption2)
                            Text("\(m.count)").font(.caption2.monospacedDigit())
                        }
                        .foregroundStyle(Color(canvasHex: look.hex)).help("\(look.label) · \(m.count)")
                    }
                }
                Text("\(members.count)").font(.caption).foregroundStyle(.secondary)
                if chosen {
                    Button(role: .destructive) { engine.removeNodes([card.id] + members.map(\.id)); selection.remove(card.id) } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless).controlSize(.mini).help("Remove the card and its threads")
                }
            }
            if let s = topic?.summary, !s.isEmpty { Text(s).font(.caption).foregroundStyle(.secondary).lineLimit(folded ? 2 : 1) }
            else if folded { Text(members.prefix(3).map(\.title).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: width(card), height: height(card), alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.accentColor.opacity(folded ? 0.10 : 0.06)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(chosen ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: chosen ? 2 : 1))
        .overlay(alignment: .bottomTrailing) { if chosen && !folded { resizeGrip(card) } }
        .onTapGesture(count: 2) { toggleFold(card.id) }
        .onTapGesture { select(card.id) }
        .gesture(dragGesture(card))
        .contextMenu {
            Button(folded ? "Open the card" : "Fold the card") { toggleFold(card.id) }
            Button("Remove the card and its threads", role: .destructive) { engine.removeNodes([card.id] + members.map(\.id)); selection.remove(card.id) }
        }
        .animation(.easeInOut(duration: 0.18), value: folded)
    }

    private func toggleFold(_ id: String) { if collapsed.contains(id) { collapsed.remove(id) } else { collapsed.insert(id) } }

    // MARK: chips

    private func chip(_ n: CanvasNode) -> some View {
        let gap = n.snapshot.metadata?.gap
        let due = engine.due.contains { $0.id == n.id } && layout.recall[n.id] != nil
        let chosen = selection.contains(n.id)
        let look = CanvasPresentation.look(refType: n.kind == CanvasNode.artifactKind ? n.refType : (n.kind == CanvasNode.chatKind ? (n.refType ?? "chat_turn") : n.kind), studioKind: n.snapshot.metadata?.studioKind, insightKind: n.snapshot.metadata?.insightKind)
        let tint = Color(canvasHex: look.hex)
        let rank = ranks[n.id]
        let dots = showCandidates ? CanvasPresentation.dots(for: n.id, candidates: engine.candidates, edges: layout.edges).prefix(3) : []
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
            if let p = n.snapshot.metadata?.preview, !p.isEmpty { Text(p).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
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
                        .help("Suggested: “\(layout.node(other)?.title ?? other)” (\(Int(c.score * 100))%). Click to join them.")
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
                if dragging?.id != n.id { dragging = (n.id, CGPoint(x: n.x, y: n.y)); frozenBounds = bounds }
                guard let d = dragging, let current = layout.node(n.id) else { return }
                let nx = d.start.x + v.translation.width, ny = d.start.y + v.translation.height
                let ddx = nx - current.x, ddy = ny - current.y
                engine.move(n.id, x: nx, y: ny)
                if n.isTopic {       // the card carries its threads
                    for m in layout.members(of: n.id) { engine.move(m.id, x: m.x + ddx, y: m.y + ddy) }
                }
            }
            .onEnded { _ in dragging = nil; frozenBounds = nil; engine.save() }
    }

    private func select(_ id: String) {
        mapFocused = true
        if NSEvent.modifierFlags.contains(.shift) || NSEvent.modifierFlags.contains(.command) { if selection.contains(id) { selection.remove(id) } else { selection.insert(id) } }
        else { selection = [id] }
    }

    @ViewBuilder private func nodeMenu(_ n: CanvasNode) -> some View {
        Button("Open here") { openWindow(for: n) }
        Button("Open in its pane") { open(n) }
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

    private var minimap: some View {
        let w = 160.0, h = max(40, min(120, 160 * bounds.height / max(1, bounds.width)))
        let sx = w / max(1, bounds.width), sy = h / max(1, bounds.height)
        return Canvas { ctx, _ in
            ctx.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerRadius: 6), with: .color(Color(nsColor: .controlBackgroundColor).opacity(0.92)))
            for c in layout.topicCards {
                let r = rect(c)
                ctx.fill(Path(roundedRect: CGRect(x: r.minX * sx, y: r.minY * sy, width: max(3, r.width * sx), height: max(3, r.height * sy)), cornerRadius: 2), with: .color(Color.accentColor.opacity(0.25)))
            }
            for n in layout.threads where !hidden.nodes.contains(n.id) {
                let r = rect(n)
                let look = CanvasPresentation.look(refType: n.kind == CanvasNode.artifactKind ? n.refType : n.kind, studioKind: n.snapshot.metadata?.studioKind, insightKind: n.snapshot.metadata?.insightKind)
                ctx.fill(Path(CGRect(x: r.minX * sx, y: r.minY * sy, width: max(2, r.width * sx), height: max(2, r.height * sy))), with: .color(Color(canvasHex: look.hex).opacity(0.8)))
            }
            if visible.width > 0 {
                let v = CGRect(x: visible.minX / zoom * sx, y: visible.minY / zoom * sy, width: visible.width / zoom * sx, height: visible.height / zoom * sy)
                let inter = v.intersection(CGRect(x: 0, y: 0, width: w, height: h))
                if !inter.isNull, inter.width > 0 { ctx.stroke(Path(roundedRect: inter, cornerRadius: 2), with: .color(.secondary), lineWidth: 1) }
            }
        }
        .frame(width: w, height: h)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    let cx = v.location.x / sx * zoom - visible.width / 2, cy = v.location.y / sy * zoom - visible.height / 2
                    scroll.scrollTo(x: max(0, cx), y: max(0, cy))
                }
        )
        .help("The whole map; drag to look around")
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
                    if !layout.orphans.isEmpty { Text("\(layout.orphans.count) question\(layout.orphans.count == 1 ? "" : "s") not in a card yet. Click “explore?” on one and say what you were exploring; it joins or starts a card.").font(.caption).foregroundStyle(.secondary) }
                    Text("Double-click a chip to open it here. Drag the violet handle on a chip's right edge onto another to connect them. Amber dots are suggestions.").font(.caption).foregroundStyle(.secondary)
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
            Button(collapsed.contains(n.id) ? "Open the card" : "Fold the card") { toggleFold(n.id) }.controlSize(.small)
        } else {
            Text(n.snapshot.payload.replacingOccurrences(of: "**", with: "")).font(.callout).textSelection(.enabled).lineLimit(14)
        }
        if let gap = n.snapshot.metadata?.gap { Label(gap, systemImage: "questionmark.circle").font(.caption).foregroundStyle(.orange) }
        if let intent = n.intent, !intent.isEmpty { Label(intent, systemImage: "sparkle").font(.caption).foregroundStyle(.secondary) }
        connections(n)
        HStack {
            Button("Open here") { openWindow(for: n) }.disabled(n.isTopic)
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
                    if let t = layout.node(id)?.topicId { collapsed.remove(t) }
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
