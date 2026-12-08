import AppKit
import LocalBookCore
import LocalBookEngines
import Observation
import SwiftUI

/// Settings › Models: the Locker (models on this Mac, which one answers, what this Mac has to give them) and Browse
/// (answer models from Hugging Face with "will it fit", and the two image models), and with Developer tools on
/// (Settings › General) the Lab: the speed test and the old app's quality evaluator, one model through the course, runs
/// compared. The answer model is loaded by the package's `LibraryModel` and chosen through `AnswerModels`.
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

    var chosenId: String { AnswerModels.chosenId }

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
        do { found = try await AnswerModels.search(query) } catch { searchProblem = AnswerModels.friendly(error); found = [] }
        await checkFound()
    }

    /// Asks Hugging Face what each found model is and the loaders whether they can run it, a few at a time.
    private func checkFound() async {
        let ids = found.map(\.id).filter { compat[$0] == nil }
        await withTaskGroup(of: AnswerModels.Compatibility.self) { group in
            var next = ids.makeIterator()
            for _ in 0..<min(6, ids.count) { if let id = next.next() { group.addTask { await AnswerModels.compatibility(of: id) } } }
            for await c in group {
                compat[c.id] = c
                if let id = next.next() { group.addTask { await AnswerModels.compatibility(of: id) } }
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
    @State private var confirmDelete: String?
    @AppStorage("developerTools") private var developerTools = false
    @State private var lab = ModelLabModel()
    @State private var browseRole = "answer"
    @State private var fitsOnly = false
    @AppStorage(AppModel.imageModelKey) private var imageModel = AppModel.imageModelChoice

    private var library: LibraryModel { model.library }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $section) {
                Text("Locker").tag("locker"); Text("Browse").tag("browse")
                if developerTools { Text("Lab").tag("lab") }
            }
            .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 20).padding(.top, 8)
            Group {
                switch section {
                case "browse": browse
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
            Section("This Mac") {
                LabeledContent("Memory", value: gb(studio.budget.physicalGB))
                LabeledContent("Available to models", value: gb(studio.budget.workingSetGB))
                LabeledContent("LocalBook is using", value: gb(studio.budget.inUseGB))
                LabeledContent("Device", value: "\(DeviceDescription.model) · \(DeviceDescription.system)")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Browse

    private var browse: some View {
        VStack(spacing: 0) {
            Picker("", selection: $browseRole) { Text("Answer models").tag("answer"); Text("Image models").tag("image") }
                .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 20).padding(.top, 8).frame(maxWidth: 320)
            if browseRole == "image" { browseImages } else { browseAnswers }
        }
    }

    /// Image models: only what this build's own FLUX pipelines can load, so exactly these two are listed and nothing else
    /// from Hugging Face is offered (Patrick, 2026-12-03). Each is named by maker and text encoders; "Use" picks it for the
    /// Studio backdrops, and the weights download after the answer model is ready. This is the image model's one home:
    /// its state, a retry and the removal of unused weights are here too (settings cleanup, 2026-12-08).
    private var browseImages: some View {
        Form {
            Section {
                imageRow("FLUX.1 schnell", tag: "schnell", note: SchnellImagery.note, downloaded: SchnellImagery.downloaded)
                imageRow("FLUX.2 Klein 4B", tag: "klein", note: KleinImagery.note, downloaded: KleinImagery.downloaded)
                if imageModel != "none" {
                    Button("Use no image model") { imageModel = "none"; model.applyImageModel() }
                }
            } header: { Text("Image models that run here") } footer: {
                Text("Backdrops are painted by the app's own FLUX pipelines, so these two are the image models this build can load. Other image models on Hugging Face cannot run here and are not listed.")
            }
            Section {
                if let chosen = model.imagery {
                    HStack(spacing: 8) {
                        if case .downloading = chosen.state { ProgressView().controlSize(.small) }
                        Text(imageryLine(chosen)).font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        if case .failed = chosen.state { Button("Try again") { Task { await chosen.prepare() } } }
                    }
                    Text("The backdrop is painted, then painted again from itself for finer detail. The answer model writes the art direction first, and the diagram's colours follow the picture.")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    Text("No image model: these forms draw a coloured band instead. Nothing is downloaded.").font(.callout).foregroundStyle(.secondary)
                }
                if imageModel != "klein", KleinImagery.anythingOnDisk {
                    HStack { Spacer(); Button("Remove Klein weights") { model.klein.deleteWeights() } }
                }
                if imageModel != "schnell", SchnellImagery.anythingOnDisk {
                    HStack { Spacer(); Button("Remove schnell weights") { model.schnell.deleteWeights() } }
                }
            } header: { Text("Studio backdrops") }
        }
        .formStyle(.grouped)
    }

    /// What Settings says about the chosen image model.
    private func imageryLine(_ chosen: any VisualImagery) -> String {
        switch chosen.state {
        case .absent: "The weights (about \(imageModel == "klein" ? 6 : 10) GB) download after the answer model is ready."
        case .downloading(let p, let part): "Downloading, \(Int(p * 100)) % (\(part))."
        case .ready: "Ready. Value propositions and infographics get a painted backdrop under their title, and the Whiteboard, Sketch and Photo themes paint the whole page; the first takes a minute or two while the model loads."
        case .failed(let why): "The download failed (\(why))."
        }
    }

    private func imageRow(_ name: String, tag: String, note: String, downloaded: Bool) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.body)
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if imageModel == tag {
                Label(downloaded ? "In use" : "Chosen · downloading when ready", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout)
            } else {
                if downloaded { Label("Downloaded", systemImage: "checkmark.circle").foregroundStyle(.secondary).font(.callout) }
                Button("Use") { imageModel = tag; model.applyImageModel() }
            }
        }
    }

    /// Browse as the old app had it: a shelf of cards, each saying at a glance what the model is, who made it and where,
    /// how big it is and whether it fits this Mac, which jobs it can take, with one button. The picks come first and are
    /// there with no network; a search adds more from Hugging Face, already filtered to what this build can load.
    private var browseAnswers: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    TextField("Search Hugging Face for more", text: Bindable(studio).query)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { Task { await studio.search() } }
                        .frame(maxWidth: 320)
                    Button("Search") { Task { await studio.search() } }.disabled(studio.searching)
                    if studio.searching { ProgressView().controlSize(.small) }
                    Spacer()
                    Toggle("Only what fits this Mac", isOn: $fitsOnly).toggleStyle(.checkbox)
                }
                if let p = studio.searchProblem { Label(p, systemImage: "wifi.slash").font(.callout).foregroundStyle(.orange) }
                if let p = studio.downloadProblem { Label(p, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange) }
                Text("Picks").font(.headline)
                cardGrid(pickCards)
                if !moreCards.isEmpty || studio.checking > 0 || studio.hidden > 0 {
                    HStack {
                        Text("More from Hugging Face").font(.headline)
                        if studio.checking > 0 { ProgressView().controlSize(.small); Text("checking \(studio.checking) more…").font(.caption).foregroundStyle(.secondary) }
                    }
                    if !moreCards.isEmpty { cardGrid(moreCards) }
                    if studio.hidden > 0 {
                        Text("\(studio.hidden) of the \(studio.found.count) found cannot run in this build and are not shown.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text("Sizes are the weights alone; “fits” allows for the context and the search model. Only models this build can load are offered.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .task { if studio.found.isEmpty, studio.searchProblem == nil { await studio.search() } }
    }

    /// One card's worth of facts, whether it came from the picks or from a search.
    private struct BrowseCard: Identifiable {
        let id: String
        let name: String
        let about: String
        let bytes: Int64?
        let roles: [String]
        let gated: Bool
        let downloads: Int?
    }

    private var pickCards: [BrowseCard] {
        AnswerModels.picks.map { BrowseCard(id: $0.id, name: $0.name, about: $0.about, bytes: $0.bytes, roles: $0.roles, gated: false, downloads: nil) }
            .filter { !fitsOnly || fits($0.bytes) != .tooBig }
    }

    private var moreCards: [BrowseCard] {
        runnable.filter { f in !AnswerModels.picks.contains { $0.id == f.id } }
            .map { f in
                let c = studio.compat[f.id]
                return BrowseCard(id: f.id, name: AnswerModels.shortName(f.id), about: c.map { "Loads as \($0.modelType)." } ?? "", bytes: f.bytes,
                                  roles: ["answer"], gated: f.gated, downloads: f.downloads)
            }
            .filter { !fitsOnly || fits($0.bytes) != .tooBig }
    }

    private func fits(_ bytes: Int64?) -> AnswerModels.Fit? { bytes.map { AnswerModels.fit(bytes: $0, budget: studio.budget) } }

    private func cardGrid(_ cards: [BrowseCard]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 12)], alignment: .leading, spacing: 12) {
            ForEach(cards) { card in modelCard(card) }
        }
    }

    private func modelCard(_ c: BrowseCard) -> some View {
        let have = studio.downloaded.contains { $0.id == c.id }
        let chosen = c.id == studio.chosenId
        let maker = ModelLab.maker(of: c.id)
        let fit = fits(c.bytes)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(c.name).font(.headline).lineLimit(1)
                Spacer()
                if let fit { fitBadge(fit) }
            }
            Text("\(maker.name)\(maker.country.isEmpty ? "" : " · \(maker.country)")").font(.caption).foregroundStyle(.secondary)
            if !c.about.isEmpty { Text(c.about).font(.callout).foregroundStyle(.secondary).lineLimit(3).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 6) {
                ForEach(c.roles, id: \.self) { r in roleChip(r) }
                Spacer()
                if let b = c.bytes { Text(bytes(b)).font(.caption).monospacedDigit().foregroundStyle(.secondary) }
                if let d = c.downloads { Label(d.formatted(.number.notation(.compactName)), systemImage: "arrow.down.circle").font(.caption).foregroundStyle(.secondary) }
            }
            HStack {
                Spacer()
                if chosen {
                    Label("Answering", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout)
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
    }

    private func fitBadge(_ fit: AnswerModels.Fit) -> some View {
        Text(fitLabel(fit))
            .font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill((fit == .tooBig ? Color.red : fit == .tight ? Color.orange : Color.green).opacity(0.15)))
            .foregroundStyle(fit == .tooBig ? Color.red : fit == .tight ? Color.orange : Color.green)
    }

    private func roleChip(_ role: String) -> some View {
        Text(role == "vision" ? "Sees pictures" : role == "fast" ? "Quick jobs" : "Answers")
            .font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(Color.secondary.opacity(0.12)))
    }

    /// Only models this build can load are listed (Patrick, 2026-12-03); the rest are counted, not shown.
    private var runnable: [AnswerModels.Found] { studio.found.filter { studio.compat[$0.id]?.runs == true } }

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
