import AppKit
import LocalBookCore
import LocalBookEngines
import SceneKit
import SwiftUI

/// The Constellation: the notebook's themes and the people, places and things named in it, drawn as one sky. Each
/// theme is a big star with its key words on a tight ring and its named things on wider rings; themes that share key
/// words or sources are linked. Click a star to fly to it and read about it: a theme shows its passages, sources,
/// connected themes, named things and four questions to explore; pick a source to see only its stars. The sky drifts
/// slowly until something is picked. Drag to orbit, scroll to fly in and through, keys to move. The two insights it is built from (Themes,
/// Knowledge graph) live here and nowhere else.
struct ConstellationPane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var colorScheme
    @State private var engine = ConstellationEngine()
    @State private var notebookId: String?
    @State private var picked: String?
    @State private var focusCluster: Int?
    @State private var sources: [LibraryStore.SourceInfo] = []
    @State private var showLabels = true
    @State private var drift = true
    @State private var side: Side = .sky
    @State private var chosenWords: Set<String> = []
    @State private var questions: [String] = []
    @State private var questionsFor: String?
    @State private var loadingQuestions = false
    @State private var turns: [JourneyTurn] = []

    private enum Side: String, CaseIterable { case sky = "Sky", journey = "Journey" }

    private var library: LibraryModel { model.library }
    private var notebook: LibraryNotebookInfo? { library.notebooks.first { $0.id == notebookId } }
    private var scene: Constellation.Scene { engine.scene }
    private var dark: Bool { colorScheme == .dark }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                toolbar
                Divider()
                if scene.stars.isEmpty { empty }
                else {
                    ConstellationSceneView(scene: scene, picked: $picked, focusCluster: focusCluster, showLabels: showLabels, drift: drift && picked == nil && focusCluster == nil, dark: dark)
                }
            }
            .frame(minWidth: 520, maxWidth: .infinity, maxHeight: .infinity)
            inspector.frame(minWidth: 280, idealWidth: 320, maxWidth: 400)
        }
        .onAppear { if notebookId == nil || notebook == nil { notebookId = library.scopeToNotebook ?? library.notebooks.first?.id } }
        .onChange(of: library.scopeToNotebook) { _, id in if let id { notebookId = id } }
        .onChange(of: notebookId, initial: true) { _, _ in reload() }
        .onChange(of: picked) { _, id in
            chosenWords = []
            if let id, let star = scene.star(id), star.kind == .topic, let tid = star.topicId { loadQuestions(tid) } else { questions = []; questionsFor = nil }
        }
        .onChange(of: side) { _, s in if s == .journey, let notebookId { turns = JourneyStore.turns(notebook: notebookId) } }
    }

    private func reload() {
        guard let notebookId else { return }
        picked = nil; focusCluster = nil; chosenWords = []; questions = []; questionsFor = nil
        turns = JourneyStore.turns(notebook: notebookId)
        Task {
            if let store = library.store { sources = await store.sources(notebook: notebookId) }
            await engine.open(notebook: notebookId, library: library)
            if let nb = notebook { await engine.autoBuildIfNeeded(notebook: nb, sourceCount: sources.count, library: library) }
        }
    }
    private func build(_ what: ConstellationEngine.Build) {
        guard let notebook else { return }
        picked = nil; focusCluster = nil
        Task { await engine.build(notebook: notebook, library: library, what: what) }
    }
    private func loadQuestions(_ topicId: String) {
        guard let notebook, questionsFor != topicId || questions.isEmpty else { return }
        questionsFor = topicId; questions = engine.topic(topicId)?.questions ?? []
        guard questions.isEmpty else { return }
        loadingQuestions = true
        Task {
            let made = await engine.questions(for: topicId, in: notebook, library: library)
            if questionsFor == topicId { questions = made }
            loadingQuestions = false
        }
    }
    /// Sends a question to Ask: the strip switches to the Ask view (it stays on whatever view was last used
    /// otherwise, so setting the query alone showed nothing) and the question is asked on arrival.
    private func ask(_ q: String) {
        guard let notebookId else { return }
        model.selection = .notebook(notebookId)
        model.show(.ask)
        model.pendingQuestion = q
    }
    private func openSource(named name: String, or ids: [String]) {
        guard let notebookId else { return }
        guard let s = sources.first(where: { $0.name == name }) ?? sources.first(where: { ids.contains($0.id) }) else { return }
        openWindow(id: "source", value: SourceWindowKey(notebookId: notebookId, sourceId: s.id, name: s.name))
    }
    private var clusterHues: [Int: Double] { Dictionary(scene.clusters.map { ($0.id, $0.hue) }, uniquingKeysWith: { a, _ in a }) }
    private func tint(_ cluster: Int) -> Color { Color(hue: clusterHues[cluster] ?? 0, saturation: 0.65, brightness: dark ? 0.95 : 0.7) }

    // MARK: toolbar

    private var status: String { engine.insights.status.isEmpty ? engine.status : engine.insights.status }

    /// The build's progress as a bar with the step beside it, not a spinner (Patrick, 2026-12-01).
    private func buildBar(width: CGFloat) -> some View {
        HStack(spacing: 8) {
            ProgressView(value: engine.progress).progressViewStyle(.linear).frame(width: width)
            Text("\(Int((engine.progress * 100).rounded()))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 34, alignment: .trailing)
            Text(status).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Menu {
                Button("Build what's missing") { build(.missing) }
                Divider()
                Button("Rebuild the themes") { build(.topics) }
                Button("Rebuild the people, places and things") { build(.graph) }
                Button("Rebuild everything") { build(.all) }
            } label: {
                Label(engine.isEmpty ? "Build the constellation" : "Rebuild", systemImage: "sparkles")
            } primaryAction: { build(engine.isEmpty ? .missing : .all) }
            .disabled(engine.working || notebook == nil)
            if !engine.isEmpty {
                Text("\(scene.topics.count) themes · \(scene.entities.count) things · \(scene.keywords.count) key words · \(scene.links.count) links")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if engine.working { buildBar(width: 150) }
            else if let e = engine.error { Text(e).font(.caption).foregroundStyle(.red).lineLimit(1).help(e) }
            if picked != nil || focusCluster != nil {
                Button { picked = nil; focusCluster = nil } label: { Label("Full view", systemImage: "arrow.counterclockwise") }
            }
            Toggle(isOn: $showLabels) { Label("Names", systemImage: "textformat") }.toggleStyle(.button)
            Toggle(isOn: $drift) { Label("Drift", systemImage: "rotate.3d") }.toggleStyle(.button).help("Turn the sky slowly while nothing is picked")
            Picker("Source", selection: Binding(get: { engine.sourceFilter }, set: { engine.sourceFilter = $0; picked = nil; focusCluster = nil })) {
                Text("All sources").tag(String?.none)
                ForEach(sources) { s in Text(s.name).tag(String?.some(s.id)) }
            }
            .frame(maxWidth: 220)
        }
        .controlSize(.small)
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: "sparkles").font(.system(size: 36)).foregroundStyle(.secondary)
            Text(engine.isEmpty ? (engine.working ? "Building the constellation" : "No constellation yet") : "Nothing to show").font(.title3)
            if engine.working { buildBar(width: 320) }
            else {
                Text(engine.isEmpty ? "It finds the themes in \(notebook?.title ?? "this notebook") and the people, places and things they name, and draws them as a sky. It builds itself once a notebook has three sources."
                                    : "No star comes from that source.").font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 440)
                if engine.isEmpty { Button("Build the constellation") { build(.missing) }.disabled(notebook == nil) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(dark ? Color(red: 0.04, green: 0.04, blue: 0.08) : Color(nsColor: .windowBackgroundColor))
    }

    // MARK: inspector

    private var inspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let id = picked, let star = scene.star(id) {
                    switch star.kind {
                    case .topic: topicDetail(star)
                    case .entity: entityDetail(star)
                    case .keyword: keywordDetail(star)
                    }
                } else {
                    Picker("", selection: $side) { ForEach(Side.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden()
                    if side == .sky { skySide } else { journeySide }
                }
            }
            .padding(12)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var skySide: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(notebook?.title ?? "Constellation").font(.headline)
            if let t = engine.topics { Text("Themes made \(t.created.formatted(date: .abbreviated, time: .shortened))").font(.caption2).foregroundStyle(.secondary) }
            if let g = engine.graph { Text("People, places and things made \(g.created.formatted(date: .abbreviated, time: .shortened))").font(.caption2).foregroundStyle(.secondary) }
            if scene.clusters.isEmpty {
                Text("Build the constellation to see the notebook's themes here.").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Click a star to fly to it. Click a theme below to light up its patch of sky.").font(.caption).foregroundStyle(.secondary)
                Text("Drag to orbit · scroll or pinch to fly in, through and out · ⌥-drag or right-drag to slide · arrow keys or W A S D to move, Q and E to rise and sink · Full view brings you home.").font(.caption2).foregroundStyle(.tertiary)
                ForEach(scene.clusters) { c in clusterRow(c) }
            }
        }
    }

    private func clusterRow(_ c: Constellation.Cluster) -> some View {
        Button {
            if let tid = c.topicId { picked = Constellation.topicStarId(tid); focusCluster = nil }
            else { focusCluster = focusCluster == c.id ? nil : c.id; picked = nil }
        } label: {
            HStack(spacing: 8) {
                Circle().fill(tint(c.id)).frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 1) {
                    Text(c.name).font(.callout).lineLimit(1)
                    if let tid = c.topicId, let t = engine.topic(tid) {
                        Text("\(t.chunkCount) passages · \(t.sources.count) source\(t.sources.count == 1 ? "" : "s") · \(scene.members(of: tid).filter { $0.kind == .entity }.count) named").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                Text("\(c.members.count)").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4).padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(focusCluster == c.id ? Color.accentColor.opacity(0.15) : .clear))
        }
        .buttonStyle(.plain)
    }

    private var recent: [JourneyTurn] { turns.filter { CanvasPopulate.isLearning($0.question) }.sorted { $0.timestamp > $1.timestamp } }
    private var exploredMost: [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        for t in recent { for f in t.filenames { counts[f, default: 0] += 1 } }
        return counts.map { (name: $0.key, count: $0.value) }.sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name }.prefix(6).map { $0 }
    }

    private var journeySide: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your journey").font(.headline)
            if recent.isEmpty {
                Text("Questions you ask in this notebook appear here, with how sure the answer was and what it read.").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("\(recent.count) question\(recent.count == 1 ? "" : "s") asked · \(Set(recent.flatMap(\.filenames)).count) source\(Set(recent.flatMap(\.filenames)).count == 1 ? "" : "s") read").font(.caption).foregroundStyle(.secondary)
                if !exploredMost.isEmpty {
                    Text("Explored most").font(.subheadline.weight(.semibold))
                    WrapLayout(spacing: 4) {
                        ForEach(exploredMost, id: \.name) { e in
                            Button { openSource(named: e.name, or: []) } label: {
                                Text("\(e.name) · \(e.count)").font(.caption2).lineLimit(1).padding(.horizontal, 6).padding(.vertical, 2).background(Color.accentColor.opacity(0.12), in: Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                Text("Recent questions").font(.subheadline.weight(.semibold))
                ForEach(recent.prefix(20)) { t in journeyRow(t) }
            }
        }
    }

    private func journeyRow(_ t: JourneyTurn) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Button { ask(t.question) } label: { Text(t.question).font(.callout).multilineTextAlignment(.leading).lineLimit(3) }.buttonStyle(.plain).help("Ask again")
            HStack(spacing: 6) {
                Text(t.timestamp.formatted(.relative(presentation: .named))).font(.caption2).foregroundStyle(.secondary)
                Text("·").font(.caption2).foregroundStyle(.secondary)
                if t.scored {
                    Text("\(SafeMath.percent(t.confidence))% sure").font(.caption2).foregroundStyle(t.confidence < 0.5 ? .orange : .secondary)
                        .help("Measured from how well the passages the answer cited matched the question")
                } else {
                    // Turns from before confidence was measured (and every turn brought over from the old app) only
                    // know whether the answer was found; showing them all as "70% sure" said nothing.
                    Text(t.confidence < 0.5 ? "not found" : "answered").font(.caption2).foregroundStyle(t.confidence < 0.5 ? .orange : .secondary)
                }
                Text("·").font(.caption2).foregroundStyle(.secondary)
                Text("\(t.sourcesUsed.count) source\(t.sourcesUsed.count == 1 ? "" : "s")").font(.caption2).foregroundStyle(.secondary)
            }
            if !t.filenames.isEmpty {
                WrapLayout(spacing: 4) {
                    ForEach(t.filenames.prefix(4), id: \.self) { f in
                        Text(f).font(.caption2).lineLimit(1).padding(.horizontal, 5).padding(.vertical, 1).background(Color.secondary.opacity(0.12), in: Capsule())
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: a theme

    @ViewBuilder private func topicDetail(_ s: Constellation.Star) -> some View {
        detailHeader(s, kind: "Theme")
        if let tid = s.topicId, let t = engine.topic(tid) {
            let themes = scene.links.filter { $0.kind == .topic && ($0.a == s.id || $0.b == s.id) }
            Text("\(t.chunkCount) passages · \(t.sources.count) source\(t.sources.count == 1 ? "" : "s") · \(themes.count) connected theme\(themes.count == 1 ? "" : "s")").font(.caption).foregroundStyle(.secondary)
            if !t.sample.isEmpty { Text(t.sample).font(.callout).foregroundStyle(.secondary).lineLimit(6) }
            topicKeywords(t)
            topicSources(t)
            topicThemes(s, links: themes)
            topicEntities(tid)
            topicQuestions(tid)
            HStack {
                Button("Ask about this theme") { ask("What do my sources say about \(t.name)?") }
                Button("Keep as finding") {
                    guard let notebookId else { return }
                    FindingsStore.save(Finding(notebookId: notebookId, kind: .highlight, title: t.name, text: t.sample.isEmpty ? t.keywords.joined(separator: ", ") : t.sample, refs: t.sourceIds ?? []))
                    NotificationCenter.default.post(name: .findingsChanged, object: nil)
                }
            }
            .controlSize(.small)
        }
    }

    @ViewBuilder private func detailHeader(_ s: Constellation.Star, kind: String) -> some View {
        HStack {
            Circle().fill(tint(s.cluster)).frame(width: 12, height: 12)
            Text(kind).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button { picked = nil } label: { Image(systemName: "xmark.circle") }.buttonStyle(.borderless).help("Back to the full sky")
        }
        Text(s.name).font(.title3.weight(.semibold))
    }

    @ViewBuilder private func topicKeywords(_ t: TopicsInsight.Topic) -> some View {
        HStack {
            Text("Key words").font(.subheadline.weight(.semibold))
            Spacer()
            if !chosenWords.isEmpty {
                Button("Ask about \(chosenWords.count)") {
                    let words = t.keywords.filter { chosenWords.contains($0) }
                    ask(words.count == 1 ? "Tell me about \(words[0])" : "Tell me about \(words[0]) and how it relates to \(words.dropFirst().joined(separator: ", "))")
                }.controlSize(.mini)
            }
        }
        Text("Click words to pick them, then ask how they relate.").font(.caption2).foregroundStyle(.secondary)
        WrapLayout(spacing: 4) {
            ForEach(t.keywords.prefix(20), id: \.self) { w in
                Button { if chosenWords.contains(w) { chosenWords.remove(w) } else { chosenWords.insert(w) } } label: {
                    Text(w).font(.caption).padding(.horizontal, 7).padding(.vertical, 3)
                        .background(chosenWords.contains(w) ? Color.accentColor.opacity(0.35) : Color.accentColor.opacity(0.12), in: Capsule())
                }.buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private func topicSources(_ t: TopicsInsight.Topic) -> some View {
        let counts = (t.sourceCounts ?? Dictionary(t.sources.map { ($0, 0) }, uniquingKeysWith: { a, _ in a })).sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
        if !counts.isEmpty {
            Text("Sources").font(.subheadline.weight(.semibold))
            ForEach(counts.prefix(8), id: \.key) { name, n in
                Button { openSource(named: name, or: t.sourceIds ?? []) } label: {
                    HStack {
                        Label(name, systemImage: "doc").font(.callout).lineLimit(1)
                        Spacer()
                        if n > 0 { Text("\(n) passage\(n == 1 ? "" : "s")").font(.caption).foregroundStyle(.secondary) }
                    }
                }.buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private func topicThemes(_ s: Constellation.Star, links: [Constellation.Link]) -> some View {
        if !links.isEmpty {
            Text("Connected themes").font(.subheadline.weight(.semibold))
            ForEach(links.sorted { $0.weight > $1.weight }) { l in
                let other = l.a == s.id ? l.b : l.a
                Button { picked = other } label: {
                    HStack {
                        Text(scene.star(other)?.name ?? other).font(.callout).lineLimit(1)
                        Spacer()
                        Text(l.relation).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }.buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private func topicEntities(_ tid: String) -> some View {
        let named = scene.members(of: tid).filter { $0.kind == .entity }.sorted { $0.connections != $1.connections ? $0.connections > $1.connections : $0.mentions > $1.mentions }
        if !named.isEmpty {
            Text("Named here").font(.subheadline.weight(.semibold))
            WrapLayout(spacing: 4) {
                ForEach(named.prefix(24)) { e in
                    Button { picked = e.id } label: {
                        Text(e.name).font(.caption).padding(.horizontal, 7).padding(.vertical, 3).background(Color.secondary.opacity(0.12), in: Capsule())
                    }.buttonStyle(.plain).help(e.type.capitalized + (e.context.isEmpty ? "" : " · " + e.context))
                }
            }
        }
    }

    @ViewBuilder private func topicQuestions(_ tid: String) -> some View {
        HStack {
            Text("Questions to explore").font(.subheadline.weight(.semibold))
            Spacer()
            if loadingQuestions { ProgressView().controlSize(.mini) }
            else {
                Button { engine.forgetQuestions(for: tid); questions = []; questionsFor = nil; loadQuestions(tid) } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless).help("Write new questions").disabled(notebook == nil || library.gemma == nil)
            }
        }
        if questions.isEmpty && !loadingQuestions {
            Text(library.gemma == nil ? "Questions arrive once the answer model has loaded." : "No questions yet.").font(.caption).foregroundStyle(.secondary)
        }
        ForEach(questions, id: \.self) { q in
            Button { ask(q) } label: {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "questionmark.circle").foregroundStyle(.secondary)
                    Text(q).font(.callout).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .padding(6).background(RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(0.08)))
            }.buttonStyle(.plain).help("Ask this")
        }
    }

    // MARK: a named thing

    @ViewBuilder private func entityDetail(_ s: Constellation.Star) -> some View {
        detailHeader(s, kind: s.type.capitalized)
        if !s.context.isEmpty { Text(s.context).font(.callout) }
        Text("\(s.mentions) mention\(s.mentions == 1 ? "" : "s") · \(s.connections) connection\(s.connections == 1 ? "" : "s")").font(.caption).foregroundStyle(.secondary)
        if let tid = s.topicId, let t = engine.topic(tid) {
            Button { picked = Constellation.topicStarId(tid) } label: { Label("In theme “\(t.name)”", systemImage: "circle.hexagongrid") }.buttonStyle(.link).controlSize(.small)
        } else if let c = scene.clusters.first(where: { $0.id == s.cluster }) {
            Text("In cluster “\(c.name)”").font(.caption).foregroundStyle(.secondary)
        }
        let links = scene.links.filter { $0.kind == .entity && ($0.a == s.id || $0.b == s.id) }.sorted { $0.weight > $1.weight }
        if !links.isEmpty {
            Text("Connected to").font(.subheadline.weight(.semibold))
            ForEach(links) { l in
                let other = l.a == s.id ? l.b : l.a
                Button { picked = other } label: {
                    HStack {
                        Text(scene.star(other)?.name ?? other).font(.callout).lineLimit(1)
                        Spacer()
                        Text(l.relation.isEmpty ? "×\(l.weight)" : l.relation).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }.buttonStyle(.plain)
            }
        }
        let named = sources.filter { s.sourceIds.contains($0.id) }
        if !named.isEmpty {
            Text("Named in").font(.subheadline.weight(.semibold))
            ForEach(named) { src in
                Button { if let notebookId { openWindow(id: "source", value: SourceWindowKey(notebookId: notebookId, sourceId: src.id, name: src.name)) } } label: {
                    Label(src.name, systemImage: "doc").font(.callout).lineLimit(1)
                }.buttonStyle(.plain)
            }
        }
        HStack {
            Button("Ask about this") { ask("What do my sources say about \(s.name)?") }
            Button("Keep as finding") {
                guard let notebookId else { return }
                FindingsStore.save(Finding(notebookId: notebookId, kind: .highlight, title: s.name, text: s.context.isEmpty ? "\(s.name) (\(s.type))" : s.context, refs: s.sourceIds))
                NotificationCenter.default.post(name: .findingsChanged, object: nil)
            }
        }
        .controlSize(.small)
    }

    // MARK: a key word

    @ViewBuilder private func keywordDetail(_ s: Constellation.Star) -> some View {
        detailHeader(s, kind: "Key word")
        if let tid = s.topicId, let t = engine.topic(tid) {
            Button { picked = Constellation.topicStarId(tid) } label: { Label("In theme “\(t.name)”", systemImage: "circle.hexagongrid") }.buttonStyle(.link).controlSize(.small)
            let elsewhere = (engine.topicsInsight?.topics ?? []).filter { $0.id != tid && $0.keywords.contains(s.name) }
            if !elsewhere.isEmpty {
                Text("Also a key word of").font(.subheadline.weight(.semibold))
                ForEach(elsewhere) { o in
                    Button { picked = Constellation.topicStarId(o.id) } label: { Text(o.name).font(.callout).lineLimit(1) }.buttonStyle(.plain)
                }
            }
            HStack {
                Button("Ask about this") { ask("Tell me about \(s.name) in the context of \(t.name)") }
                Button("Relate to the theme's other words") {
                    let others = t.keywords.filter { $0 != s.name }.prefix(3)
                    ask("Tell me about \(s.name) and how it relates to \(others.joined(separator: ", "))")
                }
            }
            .controlSize(.small)
        }
    }
}

/// Lays children out in rows, wrapping like words in a paragraph.
struct WrapLayout: Layout {
    var spacing: CGFloat = 4
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 300
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing; rowH = max(rowH, s.height)
        }
        return CGSize(width: width, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > bounds.width { x = 0; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), proposal: .unspecified)
            x += s.width + spacing; rowH = max(rowH, s.height)
        }
    }
}

/// The SceneKit view: themes as big stars, their key words on a tight ring, named things on wider rings, links as
/// lines, names as billboarded text, a field of faint stars behind. Clicking a star flies the camera to it, with its
/// neighbours lit; clearing the pick flies home. The sky drifts slowly while nothing is picked and follows light or dark.
struct ConstellationSceneView: NSViewRepresentable {
    let scene: Constellation.Scene
    @Binding var picked: String?
    let focusCluster: Int?
    let showLabels: Bool
    let drift: Bool
    let dark: Bool

    func makeCoordinator() -> Coordinator { Coordinator(picked: $picked) }

    func makeNSView(context: Context) -> SCNView {
        let view = StarView()
        view.allowsCameraControl = false              // the explorer camera below: orbit, fly through, pan, keys
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling4X
        view.scene = SCNScene()
        let click = NSClickGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.click(_:)))
        view.addGestureRecognizer(click)
        view.hover = { [weak coordinator = context.coordinator] p in coordinator?.isStar(at: p) ?? false }
        view.orbit = { [weak coordinator = context.coordinator] dx, dy in coordinator?.orbit(dx: dx, dy: dy) }
        view.pan = { [weak coordinator = context.coordinator] dx, dy in coordinator?.pan(dx: dx, dy: dy) }
        view.dolly = { [weak coordinator = context.coordinator] a in coordinator?.dolly(a) }
        view.move = { [weak coordinator = context.coordinator] f, r, u in coordinator?.move(forward: f, right: r, up: u) }
        context.coordinator.view = view
        context.coordinator.rebuild(scene, labels: showLabels, dark: dark)
        context.coordinator.style(picked: picked, focus: focusCluster, in: scene)
        context.coordinator.drift(drift)
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {
        let c = context.coordinator
        if c.built != scene || c.labels != showLabels || c.dark != dark { c.rebuild(scene, labels: showLabels, dark: dark) }
        c.style(picked: picked, focus: focusCluster, in: scene)
        c.drift(drift)
    }

    /// An SCNView that shows a pointing hand over a star and turns the mouse, trackpad and keys into camera moves:
    /// drag orbits, right- or ⌥-drag pans, scroll and pinch fly in and out (through the sky and beyond), arrow keys
    /// and W A S D fly, Q and E rise and sink.
    final class StarView: SCNView {
        var hover: (@MainActor (CGPoint) -> Bool)?
        var orbit: (@MainActor (CGFloat, CGFloat) -> Void)?
        var pan: (@MainActor (CGFloat, CGFloat) -> Void)?
        var dolly: (@MainActor (CGFloat) -> Void)?
        var move: (@MainActor (CGFloat, CGFloat, CGFloat) -> Void)?
        private var tracking: NSTrackingArea?
        override var acceptsFirstResponder: Bool { true }
        override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(self); super.mouseDown(with: event) }
        override func mouseDragged(with event: NSEvent) {
            if event.modifierFlags.contains(.option) { pan?(event.deltaX, event.deltaY) } else { orbit?(event.deltaX, event.deltaY) }
        }
        override func rightMouseDragged(with event: NSEvent) { pan?(event.deltaX, event.deltaY) }
        override func otherMouseDragged(with event: NSEvent) { pan?(event.deltaX, event.deltaY) }
        override func scrollWheel(with event: NSEvent) {
            if event.modifierFlags.contains(.shift) { pan?(event.scrollingDeltaX, event.scrollingDeltaY); return }
            let k: CGFloat = event.hasPreciseScrollingDeltas ? 0.006 : 0.08
            dolly?(event.scrollingDeltaY * k)
        }
        override func magnify(with event: NSEvent) { dolly?(event.magnification * 1.6) }
        override func keyDown(with event: NSEvent) {
            let fast: CGFloat = event.modifierFlags.contains(.shift) ? 3 : 1
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "w": move?(fast, 0, 0)
            case "s": move?(-fast, 0, 0)
            case "a": move?(0, -fast, 0)
            case "d": move?(0, fast, 0)
            case "q": move?(0, 0, fast)
            case "e": move?(0, 0, -fast)
            default:
                switch event.keyCode {
                case 126: move?(fast, 0, 0)          // ↑
                case 125: move?(-fast, 0, 0)         // ↓
                case 123: move?(0, -fast, 0)         // ←
                case 124: move?(0, fast, 0)          // →
                default: super.keyDown(with: event)
                }
            }
        }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let tracking { removeTrackingArea(tracking) }
            let t = NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: nil)
            addTrackingArea(t); tracking = t
        }
        override func mouseMoved(with event: NSEvent) {
            super.mouseMoved(with: event)
            if hover?(convert(event.locationInWindow, from: nil)) == true { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
        override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); NSCursor.arrow.set() }
    }

    @MainActor final class Coordinator: NSObject {
        var picked: Binding<String?>
        weak var view: SCNView?
        var built: Constellation.Scene?
        var labels = true
        var dark = true
        private var starNodes: [String: SCNNode] = [:]
        private var labelNodes: [String: SCNNode] = [:]
        private var linkNodes: [(a: String, b: String, node: SCNNode)] = []
        private var world = SCNNode()
        private var camera = SCNNode()
        private var skyNodeRef: SCNNode?
        private var lightNodes: [SCNNode] = []
        private var flownTo: String?
        private var drifting = false
        private var home = SCNVector3(0, 20, 230)
        /// The explorer camera: it orbits `target` at `distance`, turned by `yaw` and `pitch`; flying moves the target.
        private var target = SCNVector3Zero
        private var yaw: CGFloat = 0
        private var pitch: CGFloat = 0.1
        private var distance: CGFloat = 230
        private var farthest: CGFloat = 1_400
        private static let nearest: CGFloat = 4

        init(picked: Binding<String?>) { self.picked = picked }

        func rebuild(_ scene: Constellation.Scene, labels: Bool, dark: Bool) {
            guard let view, let scn = view.scene else { return }
            built = scene; self.labels = labels; self.dark = dark
            view.backgroundColor = dark ? NSColor(calibratedRed: 0.04, green: 0.04, blue: 0.08, alpha: 1) : NSColor(calibratedRed: 0.96, green: 0.97, blue: 0.99, alpha: 1)
            world.removeFromParentNode(); camera.removeFromParentNode(); skyNodeRef?.removeFromParentNode(); skyNodeRef = nil
            for l in lightNodes { l.removeFromParentNode() }
            lightNodes = []
            world = SCNNode(); camera = SCNNode()
            starNodes = [:]; labelNodes = [:]; linkNodes = []; flownTo = nil; drifting = false
            scn.rootNode.addChildNode(world)

            // Sky: faint points on a shell far beyond the stars (dark only; a light sky is plain). The shell is much
            // larger than the camera's distance, so the scatter reads evenly across the whole view instead of
            // crowding one corner, and it sits on the root, not the drifting world.
            let reach = CGFloat(scene.radius)
            let skyShell = Float(max(1_600, reach * 4))
            if dark {
                var pts: [SCNVector3] = []
                var seed: UInt64 = 7
                func next() -> Float { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Float(seed >> 33) / Float(UInt32.max) }
                for _ in 0..<1_800 {
                    let u = next() * 2 - 1, t = next() * 2 * .pi, r: Float = skyShell + next() * 120
                    let s = (1 - u * u).squareRoot()
                    pts.append(SCNVector3(r * s * cos(t), r * u, r * s * sin(t)))
                }
                let src = SCNGeometrySource(vertices: pts)
                let idx = (0..<pts.count).map { UInt32($0) }
                let el = SCNGeometryElement(indices: idx, primitiveType: .point)
                el.pointSize = 1.2; el.minimumPointScreenSpaceRadius = 0.5; el.maximumPointScreenSpaceRadius = 1.2
                let sky = SCNGeometry(sources: [src], elements: [el])
                sky.firstMaterial?.diffuse.contents = NSColor(white: 0.85, alpha: 0.45)
                sky.firstMaterial?.lightingModel = .constant
                let skyNode = SCNNode(geometry: sky)
                skyNode.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 900)))
                scn.rootNode.addChildNode(skyNode)
                skyNodeRef = skyNode
            }

            let ambient = SCNNode(); ambient.light = SCNLight(); ambient.light?.type = .ambient; ambient.light?.intensity = dark ? 350 : 650; ambient.light?.color = NSColor.white
            scn.rootNode.addChildNode(ambient); lightNodes.append(ambient)
            let omni = SCNNode(); omni.light = SCNLight(); omni.light?.type = .omni; omni.light?.intensity = dark ? 900 : 700; omni.light?.color = dark ? NSColor(calibratedRed: 0.75, green: 0.65, blue: 1, alpha: 1) : NSColor.white
            omni.position = SCNVector3(60, 80, 120)
            scn.rootNode.addChildNode(omni); lightNodes.append(omni)

            let hues = Dictionary(scene.clusters.map { ($0.id, $0.hue) }, uniquingKeysWith: { a, _ in a })
            let ink = dark ? NSColor(white: 0.95, alpha: 1) : NSColor(white: 0.12, alpha: 1)
            for s in scene.stars {
                let sphere = SCNSphere(radius: CGFloat(s.size))
                sphere.segmentCount = s.kind == .topic ? 40 : (s.isHub ? 32 : 14)
                let color = NSColor(hue: hues[s.cluster] ?? 0, saturation: s.kind == .keyword ? 0.35 : 0.6, brightness: dark ? 0.95 : 0.72, alpha: 1)
                sphere.firstMaterial?.diffuse.contents = color
                sphere.firstMaterial?.emission.contents = color.withAlphaComponent(s.kind == .topic ? 0.55 : 0.35)
                let node = SCNNode(geometry: sphere)
                node.position = SCNVector3(s.x, s.y, s.z)
                node.name = s.id
                world.addChildNode(node)
                starNodes[s.id] = node
                if s.kind == .topic {
                    // A soft halo so a theme reads as the big thing it is.
                    let halo = SCNSphere(radius: CGFloat(s.size) * 1.9)
                    halo.firstMaterial?.diffuse.contents = color.withAlphaComponent(dark ? 0.10 : 0.14)
                    halo.firstMaterial?.lightingModel = .constant
                    halo.firstMaterial?.isDoubleSided = true
                    halo.firstMaterial?.writesToDepthBuffer = false
                    node.addChildNode(SCNNode(geometry: halo))
                }

                let text = SCNText(string: s.name, extrusionDepth: 0)
                let crowded = scene.topics.count > 16
                let size: CGFloat = s.kind == .topic ? (crowded ? 5.2 : 6.5) : (s.kind == .keyword ? 2.6 : 3.6)
                text.font = NSFont.systemFont(ofSize: size, weight: s.kind == .topic ? .bold : (s.isHub ? .semibold : .regular))
                text.flatness = 0.3
                text.firstMaterial?.diffuse.contents = ink.withAlphaComponent(s.kind == .topic ? 1 : (s.kind == .keyword ? 0.7 : 0.85))
                text.firstMaterial?.lightingModel = .constant
                let label = SCNNode(geometry: text)
                let (minB, maxB) = text.boundingBox
                label.pivot = SCNMatrix4MakeTranslation((maxB.x - minB.x) / 2, 0, 0)
                label.position = SCNVector3(s.x, s.y - s.size - (s.kind == .topic ? 7 : 4), s.z)
                label.constraints = [SCNBillboardConstraint()]
                label.isHidden = !labels
                world.addChildNode(label)
                labelNodes[s.id] = label
            }
            let stars = Dictionary(scene.stars.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            for l in scene.links {
                guard let a = stars[l.a], let b = stars[l.b] else { continue }
                let v = [SCNVector3(a.x, a.y, a.z), SCNVector3(b.x, b.y, b.z)]
                let g = SCNGeometry(sources: [SCNGeometrySource(vertices: v)], elements: [SCNGeometryElement(indices: [UInt32(0), UInt32(1)], primitiveType: .line)])
                let alpha: CGFloat
                switch l.kind {
                case .topic: alpha = 0.85
                case .keyword: alpha = 0.3
                case .member: alpha = 0.22
                case .entity: alpha = min(0.75, 0.25 + 0.1 * Double(l.weight))
                }
                let base: CGFloat = dark ? 0.7 : 0.3
                g.firstMaterial?.diffuse.contents = l.kind == .topic
                    ? NSColor(hue: hues[a.cluster] ?? 0, saturation: 0.5, brightness: dark ? 0.95 : 0.6, alpha: alpha)
                    : NSColor(white: base, alpha: alpha)
                g.firstMaterial?.lightingModel = .constant
                let node = SCNNode(geometry: g)
                world.addChildNode(node)
                linkNodes.append((l.a, l.b, node))
            }
            home = SCNVector3(0, max(20, reach * 0.15), max(230, reach * 2.3))
            farthest = CGFloat(skyShell) * 0.9
            camera.camera = SCNCamera(); camera.camera?.zFar = Double(skyShell) * 2; camera.camera?.zNear = 0.5; camera.camera?.fieldOfView = 60
            place(at: SCNVector3Zero, from: home)
            applyCamera()
            scn.rootNode.addChildNode(camera)
            view.pointOfView = camera
        }

        /// Dims what is not the picked star and its neighbours (or not the focused cluster), and flies the camera.
        func style(picked: String?, focus: Int?, in scene: Constellation.Scene) {
            let neighbours = picked.map { scene.neighbours(of: $0) } ?? []
            let members = focus.flatMap { f in scene.clusters.first { $0.id == f } }.map { Set($0.members) }
            for s in scene.stars {
                let lit: Bool = {
                    if let picked { return s.id == picked || neighbours.contains(s.id) }
                    if let members { return members.contains(s.id) }
                    return true
                }()
                starNodes[s.id]?.opacity = lit ? 1 : 0.18
                labelNodes[s.id]?.opacity = lit ? 1 : 0.12
                labelNodes[s.id]?.isHidden = !labels && !(picked == s.id || neighbours.contains(s.id))
                if s.id == picked { starNodes[s.id]?.scale = SCNVector3(1.4, 1.4, 1.4) } else { starNodes[s.id]?.scale = SCNVector3(1, 1, 1) }
            }
            for l in linkNodes {
                let lit: Bool = {
                    if let picked { return l.a == picked || l.b == picked }
                    if let members { return members.contains(l.a) && members.contains(l.b) }
                    return true
                }()
                l.node.opacity = lit ? 1 : 0.1
            }
            let target: String? = picked ?? focus.flatMap { f in scene.clusters.first { $0.id == f }?.members.first }
            if target != flownTo { fly(to: target, in: scene) }
        }

        /// Flies toward a star so it and its neighbours fill the view, or home when there is none.
        private func fly(to id: String?, in scene: Constellation.Scene) {
            guard let view else { return }
            flownTo = id
            let (at, from) = flightTarget(id, in: scene)
            place(at: at, from: from)
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.9
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            applyCamera()
            SCNTransaction.commit()
        }

        // MARK: the explorer camera

        /// Sets the orbit so the camera stands at `from` looking at `at`.
        private func place(at: SCNVector3, from: SCNVector3) {
            target = at
            let dx = CGFloat(from.x - at.x), dy = CGFloat(from.y - at.y), dz = CGFloat(from.z - at.z)
            distance = max(Self.nearest, (dx * dx + dy * dy + dz * dz).squareRoot())
            pitch = asin(max(-1, min(1, dy / distance)))
            yaw = atan2(dx, dz)
        }

        private var forward: SCNVector3 { SCNVector3(-cos(pitch) * sin(yaw), -sin(pitch), -cos(pitch) * cos(yaw)) }
        private var right: SCNVector3 { SCNVector3(cos(yaw), 0, -sin(yaw)) }

        private func applyCamera() {
            let px = CGFloat(target.x) + distance * cos(pitch) * sin(yaw)
            let py = CGFloat(target.y) + distance * sin(pitch)
            let pz = CGFloat(target.z) + distance * cos(pitch) * cos(yaw)
            camera.position = SCNVector3(px, py, pz)
            camera.look(at: target, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        }

        func orbit(dx: CGFloat, dy: CGFloat) {
            yaw -= dx * 0.008
            pitch = max(-1.5, min(1.5, pitch + dy * 0.008))
            applyCamera()
        }

        /// Slides the view sideways and up or down, the whole sky with it.
        func pan(dx: CGFloat, dy: CGFloat) {
            let k = distance * 0.0022
            let r = right
            target = SCNVector3(CGFloat(target.x) - CGFloat(r.x) * dx * k, CGFloat(target.y) + dy * k, CGFloat(target.z) - CGFloat(r.z) * dx * k)
            applyCamera()
        }

        /// Closer (positive) or farther: the orbit tightens until it is almost on the target, then the target itself
        /// moves ahead, so you fly through the sky and out the other side; farther stops short of the backdrop.
        func dolly(_ amount: CGFloat) {
            guard amount != 0 else { return }
            if amount > 0 {
                let want = distance * exp(-amount)
                if want >= Self.nearest { distance = want }
                else {
                    let step = (distance - Self.nearest) + Self.nearest * amount * 4
                    distance = Self.nearest
                    let f = forward
                    target = SCNVector3(CGFloat(target.x) + CGFloat(f.x) * step, CGFloat(target.y) + CGFloat(f.y) * step, CGFloat(target.z) + CGFloat(f.z) * step)
                }
            } else {
                distance = min(farthest, distance * exp(-amount))
            }
            applyCamera()
        }

        /// Flies: the target and camera move together along the view (forward), sideways (right) and up.
        func move(forward f: CGFloat, right r: CGFloat, up u: CGFloat) {
            let step = max(2, distance * 0.08)
            let fw = forward, rt = right
            target = SCNVector3(CGFloat(target.x) + (CGFloat(fw.x) * f + CGFloat(rt.x) * r) * step,
                                CGFloat(target.y) + (CGFloat(fw.y) * f + u) * step,
                                CGFloat(target.z) + (CGFloat(fw.z) * f + CGFloat(rt.z) * r) * step)
            applyCamera()
        }

        /// Where the camera looks and stands for a star (or home when there is none), split into small steps for the type checker.
        private func flightTarget(_ id: String?, in scene: Constellation.Scene) -> (SCNVector3, SCNVector3) {
            guard let id, let s = scene.star(id) else { return (SCNVector3Zero, home) }
            // Where the star is now, after any drift of the world.
            let p = world.convertPosition(SCNVector3(CGFloat(s.x), CGFloat(s.y), CGFloat(s.z)), to: nil)
            var spread: Float = 20
            for nid in scene.neighbours(of: id) {
                guard let n = scene.star(nid) else { continue }
                let dx: Float = n.x - s.x, dy: Float = n.y - s.y, dz: Float = n.z - s.z
                let d: Float = (dx * dx + dy * dy + dz * dz).squareRoot()
                if d > spread { spread = d }
            }
            let distF: Float = max(28, min(140, spread * 1.6 + s.size * 6))
            let dist = CGFloat(distF)
            let px = CGFloat(p.x), py = CGFloat(p.y), pz = CGFloat(p.z)
            let len: CGFloat = max(1, (px * px + py * py + pz * pz).squareRoot())
            // Pull back along the star's own direction from the centre, so the sky stays behind it.
            let dir: SCNVector3 = len < 5 ? SCNVector3(0, 0.15, 1) : SCNVector3(px / len, py / len, pz / len)
            let fx: CGFloat = px + CGFloat(dir.x) * dist
            let fy: CGFloat = py + CGFloat(dir.y) * dist + 4
            let fz: CGFloat = pz + CGFloat(dir.z) * dist
            return (p, SCNVector3(fx, fy, fz))
        }

        /// Turns the world slowly while nothing is picked.
        func drift(_ on: Bool) {
            guard on != drifting else { return }
            drifting = on
            if on { world.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 240)), forKey: "drift") }
            else { world.removeAction(forKey: "drift") }
        }

        func isStar(at p: CGPoint) -> Bool {
            guard let view else { return false }
            let hits = view.hitTest(p, options: [.searchMode: SCNHitTestSearchMode.all.rawValue as NSNumber, .ignoreHiddenNodes: true])
            return hits.contains { $0.node.name != nil && starNodes[$0.node.name!] != nil }
        }

        @objc func click(_ g: NSClickGestureRecognizer) {
            guard let view else { return }
            let p = g.location(in: view)
            let hits = view.hitTest(p, options: [.searchMode: SCNHitTestSearchMode.all.rawValue as NSNumber, .ignoreHiddenNodes: true])
            if let hit = hits.first(where: { $0.node.name != nil && starNodes[$0.node.name!] != nil }) { picked.wrappedValue = hit.node.name }
            else { picked.wrappedValue = nil }
        }
    }
}
