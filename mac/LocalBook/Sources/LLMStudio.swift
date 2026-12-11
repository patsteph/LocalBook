import AppKit
import LocalBookCore
import LocalBookEngines
import Observation
import SwiftUI

/// LLM Studio, as Settings › Models: the Locker (models on this Mac, which one answers), Browse (Hugging Face, with
/// "will it fit"), the Evaluator (a speed test with history for comparing models), Hardware, and with developer tools
/// on (Settings › Diagnostics) the Lab: the old app's quality evaluator, one model through the course, runs compared. The Python app's
/// LLM Studio had the same four ideas; the Mac keeps them in one Settings tab, with the answer model loaded by the
/// package's `LibraryModel` and chosen through `AnswerModels`.
@MainActor @Observable
final class LLMStudioModel {
    private(set) var downloaded: [AnswerModels.Downloaded] = []
    private(set) var found: [AnswerModels.Found] = []
    /// Whether each found model can run here, checked against the loaders; only those that do are listed.
    private(set) var compat: [String: AnswerModels.Compatibility] = [:]
    var checking: Int { found.filter { compat[$0.id] == nil }.count }
    var hidden: Int { found.filter { compat[$0.id]?.runs == false }.count }
    private(set) var searching = false
    private(set) var searchProblem: String?
    /// 0…1 per model id while it downloads.
    private(set) var downloads: [String: Double] = [:]
    private(set) var downloadProblem: String?
    private(set) var history: [AnswerBenchResult] = AnswerBench.history()
    private(set) var benchRunning = false
    private(set) var benchProblem: String?
    private(set) var budget = AnswerModels.budget()
    var query = ""
    /// What Browse is looking for: "answer", "embedding" or "image". Each role has its own Hugging Face listing.
    private(set) var role = "answer"

    var chosenId: String { AnswerModels.chosenId }

    /// Switches the shelf to another kind of model and lists that kind afresh.
    func show(role newRole: String) async {
        guard newRole != role else { return }
        role = newRole; found = []; compat = [:]; searchProblem = nil
        await search()
    }

    func reload() {
        downloaded = AnswerModels.downloaded()
        budget = AnswerModels.budget()
    }

    func choose(_ id: String, library: LibraryModel) async {
        guard id != AnswerModels.chosenId else { return }
        AnswerModels.choose(id)
        await library.reloadAnswerModel()
        reload()
    }

    func delete(_ id: String, library: LibraryModel) async {
        let wasChosen = id == AnswerModels.chosenId
        do { try AnswerModels.delete(id) } catch { downloadProblem = error.localizedDescription }
        if wasChosen { await library.reloadAnswerModel() }
        reload()
    }

    func search() async {
        searching = true; searchProblem = nil
        defer { searching = false }
        let role = self.role
        do { found = try await AnswerModels.search(query, role: role) } catch { searchProblem = AnswerModels.friendly(error); found = [] }
        guard role == self.role else { return }
        await checkFound()
    }

    /// One model's facts from Hugging Face, for a pick's open card.
    func check(_ id: String) async {
        guard compat[id] == nil else { return }
        let c = await AnswerModels.compatibility(of: id, role: role)
        compat[id] = c
    }

    /// Asks Hugging Face what each found model is and the loaders whether they can run it, a few at a time.
    private func checkFound() async {
        let ids = found.map(\.id).filter { compat[$0] == nil }
        let role = self.role
        await withTaskGroup(of: AnswerModels.Compatibility.self) { group in
            var next = ids.makeIterator()
            for _ in 0..<min(6, ids.count) { if let id = next.next() { group.addTask { await AnswerModels.compatibility(of: id, role: role) } } }
            for await c in group {
                if role == self.role { compat[c.id] = c }
                if let id = next.next() { group.addTask { await AnswerModels.compatibility(of: id, role: role) } }
            }
        }
    }

    func download(_ id: String) async {
        guard downloads[id] == nil else { return }
        downloads[id] = 0; downloadProblem = nil
        do {
            try await AnswerModels.download(id) { fraction in Task { @MainActor [weak self] in self?.downloads[id] = fraction } }
        } catch { downloadProblem = "\(AnswerModels.shortName(id)): \(AnswerModels.friendly(error))" }
        downloads[id] = nil
        reload()
    }

    func bench(library: LibraryModel) async {
        guard let gemma = library.gemma, !benchRunning else { return }
        benchRunning = true; benchProblem = nil
        defer { benchRunning = false }
        do {
            let result = try await AnswerBench.run(gemma, model: AnswerModels.shortName(AnswerModels.chosenId))
            AnswerBench.remember(result)
            history = AnswerBench.history()
        } catch { benchProblem = error.localizedDescription }
    }

    func forget(_ ids: Set<UUID>) {
        for id in ids { AnswerBench.forget(id) }
        history = AnswerBench.history()
    }
}

struct LLMStudioView: View {
    @Environment(AppModel.self) private var model
    @State private var studio = LLMStudioModel()
    @State private var section = "locker"
    @AppStorage("searchUnits") private var searchUnits = "ane"
    @State private var confirmDelete: String?
    @State private var benchSelection: Set<UUID> = []
    @AppStorage("developerTools") private var developerTools = false
    @State private var lab = ModelLabModel()
    @State private var browseRole = "answer"
    @State private var fitsOnly = false
    @State private var expanded: Set<String> = []
    @AppStorage(AppModel.imageModelKey) private var imageModel = AppModel.imageModelChoice

    private var library: LibraryModel { model.library }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $section) {
                Text("Locker").tag("locker"); Text("Browse").tag("browse"); Text("Evaluator").tag("evaluator"); Text("Hardware").tag("hardware")
                if developerTools { Text("Lab").tag("lab") }
            }
            .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 20).padding(.top, 8)
            Group {
                switch section {
                case "browse": browse
                case "evaluator": evaluator
                case "hardware": hardware
                case "lab" where developerTools: ModelLabView(lab: lab, studio: studio)
                default: locker
                }
            }
        }
        .task { studio.reload() }
        .confirmationDialog("Remove this model from this Mac?", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }), titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let id = confirmDelete { Task { await studio.delete(id, library: library) } }
                confirmDelete = nil
            }
        } message: { Text("Its files are deleted. You can download it again from Browse.") }
    }

    // MARK: Locker

    private var locker: some View {
        Form {
            Section {
                LabeledContent("Answering with", value: AnswerModels.shortName(studio.chosenId))
                LabeledContent("State", value: answerLine)
                if case .failed = library.answerModelState { Button("Load again") { Task { await library.reloadAnswerModel() } } }
                LabeledContent("Search model", value: searchLine)
                Text(library.rerankerLine).font(.callout).foregroundStyle(.secondary)
                Text(library.recipeLine).font(.callout).foregroundStyle(.secondary)
            } header: { Text("Loaded on this Mac") }
            Section {
                if studio.downloaded.isEmpty {
                    Text("No models downloaded yet. The answer model is fetched the first time it is needed.").foregroundStyle(.secondary)
                }
                ForEach(studio.downloaded) { m in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(AnswerModels.shortName(m.id)).font(.body)
                            Text("\(m.id.split(separator: "/").first.map(String.init) ?? "") · \(bytes(m.bytes)) · \(fitLabel(AnswerModels.fit(bytes: m.bytes, budget: studio.budget)))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if m.id == studio.chosenId {
                            Label("Answering", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout)
                        } else {
                            Button("Use") { Task { await studio.choose(m.id, library: library) } }
                        }
                    }
                    .contextMenu {
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([m.directory]) }
                        Button("Remove from this Mac…", role: .destructive) { confirmDelete = m.id }
                    }
                }
                if let p = studio.downloadProblem { Text(p).font(.footnote).foregroundStyle(.orange) }
            } header: { Text("On this Mac") } footer: {
                Text("“Use” switches the answer model now; it is reloaded while you wait. Right-click a model to remove it.")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Browse

    /// Browse as the old app's model explorer had it: one screen, one search field, a filter for what the model is for
    /// (Answer · Embedding · Image), a shelf of cards that each say at a glance what the model is, who made it and where,
    /// how big it is and whether it fits this Mac, with one button; click a card for its details. Every role searches
    /// Hugging Face the same way (type, press Return or the arrow; Patrick, 2026-12-11). Answer models are listed already
    /// filtered to what this build can load; image and embedding models are listed as the Hub has them, with the ones the
    /// app's own pipelines load first and the rest marked as not loadable here, so the shelf answers the question honestly.
    private var browse: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Picker("", selection: $browseRole) { Text("Answer").tag("answer"); Text("Embedding").tag("embedding"); Text("Image").tag("image") }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                        .onChange(of: browseRole) { Task { await studio.show(role: browseRole) } }
                    searchField
                    Spacer()
                    Toggle("Only what fits this Mac", isOn: $fitsOnly).toggleStyle(.checkbox)
                }
                switch browseRole {
                case "image": browseImages
                case "embedding": browseEmbeddings
                default: browseAnswers
                }
            }
            .padding(20)
        }
        .task { if studio.found.isEmpty, studio.searchProblem == nil { await studio.search() } }
    }

    /// One field for all three roles, shaped like the Ask bar: the arrow sits inside it, and Return searches too.
    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search Hugging Face", text: Bindable(studio).query)
                .textFieldStyle(.plain)
                .onSubmit { Task { await studio.search() } }
            if studio.searching {
                ProgressView().controlSize(.small)
            } else {
                Button { Task { await studio.search() } } label: { Image(systemName: "arrow.up.circle.fill").font(.title3) }
                    .buttonStyle(.plain)
                    .help("Search (Return)")
                    .accessibilityLabel("Search")
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
        .frame(maxWidth: 340)
    }

    /// The two image models this build's own FLUX pipelines load (Patrick, 2026-12-03), then what Hugging Face lists.
    /// "Use" picks one for the Studio backdrops; its weights download after the answer model is ready.
    private var browseImages: some View {
        let cards = [
            BrowseCard(id: AnswerModels.imageIds[0], name: "FLUX.1 schnell", about: SchnellImagery.note, bytes: 9_600_000_000, roles: ["image"], gated: false, downloads: nil, role: "image", tag: "schnell", downloadedHere: SchnellImagery.downloaded),
            BrowseCard(id: AnswerModels.imageIds[1], name: "FLUX.2 Klein 4B", about: KleinImagery.note, bytes: 6_000_000_000, roles: ["image"], gated: false, downloads: nil, role: "image", tag: "klein", downloadedHere: KleinImagery.downloaded),
        ].filter { !fitsOnly || fits($0.bytes) != .tooBig }
        return VStack(alignment: .leading, spacing: 14) {
            problems
            Text("Runs here").font(.headline)
            if cards.isEmpty { Text("Neither image model fits this Mac.").font(.callout).foregroundStyle(.secondary) } else { cardGrid(cards) }
            if imageModel != "none" { Button("Use no image model") { imageModel = "none"; model.applyImageModel() } }
            moreSection
            Text("Backdrops are painted by the app's own FLUX pipelines, so these two are the image models this build loads; the rest of Hugging Face is listed for the record, not for download. Removing weights is in Settings › Library › Studio visuals.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    /// The search model, EmbeddingGemma 2 on Core ML, then what Hugging Face lists. Every notebook's index is built with
    /// its vectors, so a different one would mean re-indexing every notebook on every device; the others are shown, not offered.
    private var browseEmbeddings: some View {
        let cards = [
            BrowseCard(id: AnswerModels.embeddingId, name: "EmbeddingGemma 2", about: "The search model: turns every passage and question into vectors for retrieval, the Canvas and the Constellation. Runs on the Neural Engine or GPU through Core ML.", bytes: 530_000_000, roles: ["embedding"], gated: false, downloads: nil, role: "embedding", tag: "embedding", downloadedHere: library.searchState == .ready),
        ]
        return VStack(alignment: .leading, spacing: 14) {
            problems
            Text("Runs here").font(.headline)
            cardGrid(cards)
            moreSection
            Text("Status: \(searchLine). Every notebook's index is built with this model's vectors on every device, so the search model is not swappable here; the rest of Hugging Face is listed for the record, not for download.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var browseAnswers: some View {
        VStack(alignment: .leading, spacing: 14) {
            problems
            Text("Picks").font(.headline)
            cardGrid(pickCards)
            moreSection
            Text("Sizes are the weights alone; “fits” allows for the context and the search model. Only models this build can load are offered. Click a card for its details.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var problems: some View {
        if let p = studio.searchProblem { Label(p, systemImage: "wifi.slash").font(.callout).foregroundStyle(.orange) }
        if let p = studio.downloadProblem { Label(p, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange) }
    }

    /// What the Hub listed for the current role, beyond the built-in cards; the same shelf for all three roles.
    @ViewBuilder private var moreSection: some View {
        if !moreCards.isEmpty || studio.checking > 0 || studio.hidden > 0 || unsized > 0 || studio.searching {
            HStack {
                Text("More from Hugging Face").font(.headline)
                if studio.searching { ProgressView().controlSize(.small); Text("searching…").font(.caption).foregroundStyle(.secondary) }
                else if studio.checking > 0 { ProgressView().controlSize(.small); Text("checking \(studio.checking) more…").font(.caption).foregroundStyle(.secondary) }
            }
            if !moreCards.isEmpty { cardGrid(moreCards) }
            if studio.role == "answer", studio.hidden > 0 {
                Text("\(studio.hidden) of the \(studio.found.count) found cannot run in this build and are not shown.").font(.caption).foregroundStyle(.secondary)
            }
            if fitsOnly, unsized > 0 {
                Text("\(unsized) more with no size on Hugging Face; untick “Only what fits this Mac” to see them.").font(.caption).foregroundStyle(.secondary)
            }
        } else if !studio.searching, studio.searchProblem == nil, !studio.query.trimmingCharacters(in: .whitespaces).isEmpty {
            Text("Hugging Face lists nothing else for “\(studio.query.trimmingCharacters(in: .whitespaces))”.").font(.caption).foregroundStyle(.secondary)
        }
    }

    /// One card's worth of facts, whether it came from the picks, a search, or the app's own pipelines.
    private struct BrowseCard: Identifiable {
        let id: String
        let name: String
        let about: String
        let bytes: Int64?
        let roles: [String]
        let gated: Bool
        let downloads: Int?
        var role = "answer"
        /// For image models: the setting's tag ("schnell", "klein").
        var tag = ""
        var downloadedHere = false
    }

    private var pickCards: [BrowseCard] {
        AnswerModels.picks.map { p in
            let c = studio.compat[p.id]
            return BrowseCard(id: p.id, name: p.name, about: p.about, bytes: p.bytes, roles: p.roles, gated: c?.gated ?? false, downloads: c?.downloads)
        }
        .filter { !fitsOnly || fits($0.bytes) != .tooBig }
    }

    /// The ids the built-in cards already show for the current role.
    private var builtInIds: Set<String> {
        switch studio.role {
        case "image": Set(AnswerModels.imageIds)
        case "embedding": Set([AnswerModels.embeddingId])
        default: Set(AnswerModels.picks.map(\.id))
        }
    }

    /// Search results, with the size the per-model check found when the listing lacked one; with "only what fits" on, a
    /// model whose size is still unknown is not shown (it cannot be judged) and is counted under the grid.
    private var moreCards: [BrowseCard] {
        let role = studio.role
        return listed.filter { !builtInIds.contains($0.id) }
            .map { f in
                let c = studio.compat[f.id]
                let bytes = f.bytes ?? c?.bytes
                let about = role == "answer" ? (c.map { "Loads as \($0.modelType)." } ?? "") : ""
                return BrowseCard(id: f.id, name: AnswerModels.shortName(f.id), about: about, bytes: bytes,
                                  roles: [role], gated: f.gated || (c?.gated ?? false), downloads: f.downloads > 0 ? Optional(f.downloads) : c?.downloads, role: role)
            }
            .filter { !fitsOnly || ($0.bytes != nil && fits($0.bytes) != .tooBig) }
    }
    private var unsized: Int { listed.filter { ($0.bytes ?? studio.compat[$0.id]?.bytes) == nil }.count }

    private func fits(_ bytes: Int64?) -> AnswerModels.Fit? { bytes.map { AnswerModels.fit(bytes: $0, budget: studio.budget) } }

    private func cardGrid(_ cards: [BrowseCard]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 12)], alignment: .leading, spacing: 12) {
            ForEach(cards) { card in modelCard(card) }
        }
    }

    private func makerLine(_ id: String) -> String {
        let maker = ModelLab.maker(of: id)
        if maker.name == "unknown maker" { return id.split(separator: "/").first.map(String.init) ?? maker.name }
        return "\(maker.name)\(maker.country.isEmpty ? "" : " · \(maker.country)")"
    }

    private func modelCard(_ c: BrowseCard) -> some View {
        let builtIn = c.role == "answer" || !c.tag.isEmpty
        let have = c.role == "answer" ? studio.downloaded.contains { $0.id == c.id } : c.downloadedHere
        let chosen = builtIn && (c.role == "answer" ? c.id == studio.chosenId : c.role == "image" ? imageModel == c.tag : true)
        let fit = fits(c.bytes)
        let open = expanded.contains(c.id)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(c.name).font(.headline).lineLimit(open ? nil : 1)
                Spacer()
                if let fit { fitBadge(fit) } else if !builtIn || c.role == "answer" { Text(studio.compat[c.id] == nil ? "checking…" : "size unknown").font(.caption2).foregroundStyle(.secondary) }
            }
            Text(makerLine(c.id)).font(.caption).foregroundStyle(.secondary)
            if !c.about.isEmpty { Text(c.about).font(.callout).foregroundStyle(.secondary).lineLimit(open ? nil : 3).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 6) {
                ForEach(c.roles, id: \.self) { r in roleChip(r) }
                Spacer()
                if let b = c.bytes { Text(bytes(b)).font(.caption).monospacedDigit().foregroundStyle(.secondary) }
                if let d = c.downloads { Label(d.formatted(.number.notation(.compactName)), systemImage: "arrow.down.circle").font(.caption).foregroundStyle(.secondary) }
            }
            if open { cardDetails(c) }
            HStack {
                Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption2).foregroundStyle(.tertiary)
                Spacer()
                if chosen {
                    Label(c.role == "answer" ? "Answering" : c.role == "image" ? (have ? "In use" : "Chosen · downloading when ready") : (have ? "In use" : "Loading"), systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout)
                } else if !builtIn {
                    Text("not loadable in this build").font(.caption).foregroundStyle(.secondary)
                } else if c.role == "image" {
                    if have { Label("Downloaded", systemImage: "checkmark.circle").foregroundStyle(.secondary).font(.callout) }
                    Button("Use") { imageModel = c.tag; model.applyImageModel() }
                } else if have {
                    Button("Use") { Task { await studio.choose(c.id, library: library) } }
                } else if let p = studio.downloads[c.id] {
                    ProgressView(value: p).frame(width: 120)
                } else if c.gated {
                    Text("needs a Hugging Face licence").font(.caption).foregroundStyle(.orange)
                } else {
                    Button("Download") { Task { await studio.download(c.id) } }.disabled(fit == .tooBig)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(chosen ? Color.accentColor.opacity(0.6) : Color.secondary.opacity(0.15)))
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.15)) { if open { expanded.remove(c.id) } else { expanded.insert(c.id) } }
            if !open, studio.compat[c.id] == nil { Task { await studio.check(c.id) } }
        }
    }

    /// The open card: what the old explorer's expanded chip told, from the picks' facts and the Hub's model page.
    @ViewBuilder private func cardDetails(_ c: BrowseCard) -> some View {
        let comp = studio.compat[c.id]
        let fit = fits(c.bytes ?? comp?.bytes)
        Divider()
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 3) {
            detailRow("Model", c.id)
            if c.role == "answer" {
                detailRow("Family", ModelLab.family(of: c.id))
                if let comp { detailRow("Loads as", comp.modelType.isEmpty ? "–" : comp.modelType + (comp.quantized ? " · quantized" : " · full weights")) }
                if let n = comp?.parameters { detailRow("Parameters", n.formatted(.number.notation(.compactName))) }
                if let l = comp?.license { detailRow("Licence", l) }
                if let u = comp?.updated { detailRow("Updated", u.formatted(date: .abbreviated, time: .omitted)) }
                if let k = comp?.likes { detailRow("Likes", k.formatted(.number.notation(.compactName))) }
                if let fit { detailRow("On this Mac", fitLabel(fit) + " · \(gb(studio.budget.workingSetGB)) available to models") } else { detailRow("On this Mac", "size unknown, so not judged") }
                if c.gated { detailRow("Access", "gated: accept its licence on Hugging Face first") }
                if comp == nil { detailRow("Checking", "asking Hugging Face what it is…") }
            } else if c.tag.isEmpty {
                if let comp, !comp.modelType.isEmpty { detailRow("Kind", comp.modelType) }
                if let n = comp?.parameters { detailRow("Parameters", n.formatted(.number.notation(.compactName))) }
                if let l = comp?.license { detailRow("Licence", l) }
                if let u = comp?.updated { detailRow("Updated", u.formatted(date: .abbreviated, time: .omitted)) }
                if let k = comp?.likes { detailRow("Likes", k.formatted(.number.notation(.compactName))) }
                if let fit { detailRow("Size", fitLabel(fit)) } else { detailRow("Size", "unknown on Hugging Face") }
                detailRow("On this Mac", "won't run here: " + (comp?.problem ?? AnswerModels.roleProblem(id: c.id, role: c.role) ?? ""))
                if comp == nil { detailRow("Checking", "asking Hugging Face what it is…") }
            } else if c.role == "image" {
                detailRow("Runs as", c.tag == "klein" ? "FLUX.2 pipeline, MLX; text encoder Qwen3-4B 4-bit, transformer 8-bit" : "FLUX.1 pipeline, MLX; T5 and CLIP encoders")
                detailRow("On this Mac", c.downloadedHere ? "weights downloaded" : "weights download after the answer model is ready")
                if let fit { detailRow("Fit", fitLabel(fit)) }
            } else {
                detailRow("Runs as", "Core ML, \(searchUnits == "gpu" ? "GPU" : "Neural Engine") (Settings › Models › Hardware)")
                detailRow("Status", searchLine)
                detailRow("Vector size", "768 · 512-token passages")
            }
        }
        .font(.caption)
        if let url = URL(string: "https://huggingface.co/\(c.id)") { Link("Open on Hugging Face", destination: url).font(.caption) }
    }

    private func detailRow(_ key: String, _ value: String) -> some View {
        GridRow { Text(key).foregroundStyle(.secondary).gridColumnAlignment(.trailing); Text(value).textSelection(.enabled) }
    }

    private func fitBadge(_ fit: AnswerModels.Fit) -> some View {
        Text(fitLabel(fit))
            .font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill((fit == .tooBig ? Color.red : fit == .tight ? Color.orange : Color.green).opacity(0.15)))
            .foregroundStyle(fit == .tooBig ? Color.red : fit == .tight ? Color.orange : Color.green)
    }

    private func roleChip(_ role: String) -> some View {
        Text(role == "vision" ? "Sees pictures" : role == "fast" ? "Quick jobs" : role == "image" ? "Backdrops" : role == "embedding" ? "Search" : "Answers")
            .font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(Color.secondary.opacity(0.12)))
    }

    /// Answer models: only what this build can load is listed (Patrick, 2026-12-03); the rest are counted, not shown.
    /// Image and embedding models: everything the Hub lists, since the shelf says which of them run here.
    private var listed: [AnswerModels.Found] { studio.role == "answer" ? studio.found.filter { studio.compat[$0.id]?.runs == true } : studio.found }

    // MARK: Evaluator

    private var evaluator: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Speed test on \(AnswerModels.shortName(studio.chosenId))")
                            Text("A 500-token prompt and a 160-token answer; first word, words per second and memory are kept so models can be compared.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if studio.benchRunning { ProgressView().controlSize(.small) }
                        Button("Run") { Task { await studio.bench(library: library) } }
                            .disabled(studio.benchRunning || library.answerModelState != .ready || library.answering)
                    }
                    if library.answerModelState != .ready { Text("The answer model is not loaded yet.").font(.footnote).foregroundStyle(.secondary) }
                    if let p = studio.benchProblem { Text(p).font(.footnote).foregroundStyle(.orange) }
                }
            }
            .formStyle(.grouped).frame(height: 120)
            Table(studio.history, selection: $benchSelection) {
                TableColumn("Model") { Text($0.model).lineLimit(1) }.width(min: 150)
                TableColumn("When") { Text($0.date.formatted(date: .abbreviated, time: .shortened)) }.width(min: 120)
                TableColumn("First word") { Text(seconds($0.firstWordSeconds)) }.width(70)
                TableColumn("Tokens/s") { Text(number($0.tokensPerSecond, 1)) }.width(70)
                TableColumn("Prompt tok/s") { Text(number($0.promptTokensPerSecond, 0)) }.width(80)
                TableColumn("Peak memory") { Text("\(Int($0.peakFootprintMB)) MB") }.width(90)
            }
            .contextMenu(forSelectionType: UUID.self) { ids in
                Button("Remove", role: .destructive) { studio.forget(ids) }
            }
            if studio.history.isEmpty { Text("No runs yet.").font(.callout).foregroundStyle(.secondary).padding(.bottom, 8) }
        }
    }

    // MARK: Hardware

    private var hardware: some View {
        Form {
            Section("Memory") {
                LabeledContent("In this Mac", value: gb(studio.budget.physicalGB))
                LabeledContent("Available to models (GPU working set)", value: gb(studio.budget.workingSetGB))
                LabeledContent("LocalBook is using", value: gb(studio.budget.inUseGB))
                LabeledContent("Device", value: "\(DeviceDescription.model) · \(DeviceDescription.system)")
            }
            Section {
                Picker("Search runs on", selection: $searchUnits) {
                    Text("Neural Engine").tag("ane")
                    Text("GPU").tag("gpu")
                }
                Text("Takes effect the next time the app opens. Answers always run on the GPU (MLX).").font(.callout).foregroundStyle(.secondary)
            } header: { Text("Compute") }
        }
        .formStyle(.grouped)
        .task { studio.reload() }
    }

    // MARK: words

    private var searchLine: String {
        switch library.searchState {
        case .notReady: "Not loaded"
        case .preparing(let what): "Loading \(what)"
        case .ready: "Ready (EmbeddingGemma 2, Core ML)"
        case .failed(let why): "Failed: \(why)"
        }
    }

    private var answerLine: String {
        switch library.answerModelState {
        case .idle: "Not loaded"
        case .loading: "Loading…"
        case .downloading(let f): "Downloading… \(Int(f * 100))% (the model is not on this Mac yet)"
        case .ready: "Ready (MLX)"
        case .failed(let why): "Failed: \(why)"
        }
    }

    private func fitLabel(_ fit: AnswerModels.Fit) -> String {
        switch fit { case .fits: "fits"; case .tight: "tight fit"; case .tooBig: "too big for this Mac" }
    }
    private func bytes(_ b: Int64) -> String { ByteCountFormatter.string(fromByteCount: b, countStyle: .file) }
    private func gb(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(1))) + " GB" }
    private func seconds(_ v: Double) -> String { v.isNaN ? "–" : v.formatted(.number.precision(.fractionLength(2))) + " s" }
    private func number(_ v: Double, _ digits: Int) -> String { v.isNaN ? "–" : v.formatted(.number.precision(.fractionLength(digits))) }
}
