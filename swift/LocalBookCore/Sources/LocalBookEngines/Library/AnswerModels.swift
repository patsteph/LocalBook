import Foundation
import HuggingFace
import LocalBookCore
import MLXLLM
import MLXLMCommon
import MLXVLM
import Tokenizers
#if canImport(Metal)
import Metal
#endif

/// The answer models on this device: which one answers, which are downloaded, what is on Hugging Face, and whether a
/// model fits in memory. The Mac's LLM Studio (Settings › Models) is built on this; the iPhone keeps the default.
///
/// Models live in the Hub cache the MLX loader uses (`Library/Caches/huggingface/hub` inside the sandbox), so a model
/// downloaded here is the model the loader finds, and the loader's own download lands in the same place.
public enum AnswerModels {
    public static let defaultId = "mlx-community/gemma-4-e4b-it-4bit"
    private static let key = "answerModelId"

    /// The model that answers questions. Changing it takes effect on the next load (`LibraryModel.reloadAnswerModel`).
    public static var chosenId: String {
        UserDefaults.standard.string(forKey: key) ?? defaultId
    }

    public static func choose(_ id: String) {
        if id == defaultId { UserDefaults.standard.removeObject(forKey: key) } else { UserDefaults.standard.set(id, forKey: key) }
    }

    /// What the loader is given: the registry's entry when it has one (it knows the model's extra end-of-turn tokens),
    /// otherwise a configuration built from the id with the Gemma family's end-of-turn token where the name says Gemma.
    public static var configuration: ModelConfiguration { configuration(for: chosenId) }

    public static func configuration(for id: String) -> ModelConfiguration {
        if LLMModelFactory.shared.contains(id: id) { return LLMModelFactory.shared.configuration(id: id) }
        let lower = id.lowercased()
        let eos: Set<String> = lower.contains("gemma-4") ? ["<turn|>"] : lower.contains("gemma") ? ["<end_of_turn>"] : []
        return ModelConfiguration(id: id, extraEOSTokens: eos)
    }

    /// Whether the model last loaded can look at a picture (it was loaded with its vision tower).
    nonisolated(unsafe) public private(set) static var loadedWithVision = false
    /// Why the last load went without the vision tower, for the settings line; nil when it loaded with vision.
    nonisolated(unsafe) public private(set) static var visionProblem: String?

    /// Loads the chosen answer model. On the Mac the checkpoint is loaded with its vision tower when it has one, so the
    /// visuals critic can look at a picture with the same model and nothing more is downloaded; a text-only
    /// checkpoint falls back to the text loader. The phone loads the text model only, as it always has: the vision
    /// tower would sit in the memory the answer model and search already fill.
    /// `downloading` hears the fetch's fraction (0…1) when the model has to come from Hugging Face; nothing when it is on the device.
    public static func loadContainer(downloading: (@Sendable (Double) -> Void)? = nil) async throws -> ModelContainer {
        try await loadContainer(id: chosenId, downloading: downloading)
    }

    /// The same load for any model on this device, chosen or not: the model lab puts a candidate through the course
    /// this way without changing which model answers.
    public static func loadContainer(id: String, downloading: (@Sendable (Double) -> Void)? = nil) async throws -> ModelContainer {
        let configuration = configuration(for: id)
        #if os(macOS)
        do {
            let c = try await VLMModelFactory.shared.loadContainer(from: HubDownloads.Downloader(), using: HubDownloads.TokenizerLoader(), configuration: configuration, progress: loadTrace(downloading: downloading))
            loadedWithVision = true
            visionProblem = nil
            SoakTrace.log("answer model: loaded with its vision tower")
            return c
        } catch {
            visionProblem = error.localizedDescription
            SoakTrace.log("answer model: no vision tower (\(error.localizedDescription)); loading the text model")
        }
        #endif
        let c = try await LLMModelFactory.shared.loadContainer(from: HubDownloads.Downloader(), using: HubDownloads.TokenizerLoader(), configuration: configuration, progress: loadTrace(downloading: downloading))
        loadedWithVision = false
        return c
    }

    /// Trace lines for the two phases of a load (fetching files, reading weights) at the quarter marks, so a stalled
    /// launch says where it stopped.
    static func loadTrace(downloading: (@Sendable (Double) -> Void)?) -> LoadProgressHandlers {
        final class Marks: @unchecked Sendable {
            private let lock = NSLock()
            private var next: [String: Int] = [:]
            func log(_ phase: String, _ p: Progress) {
                let quarter = Int(min(max(p.fractionCompleted, 0), 1) * 4)
                lock.lock(); defer { lock.unlock() }
                guard quarter >= next[phase, default: 0] else { return }
                next[phase] = quarter + 1
                SoakTrace.log("answer model \(phase): \(quarter * 25)%")
            }
        }
        let marks = Marks()
        return LoadProgressHandlers(download: { p in
            marks.log("files", p)
            if p.totalUnitCount > 1 { downloading?(p.fractionCompleted) }   // a real fetch, not the one-step "already here"
        }, weights: { marks.log("weights", $0) })
    }

    /// "mlx-community/gemma-4-e4b-it-4bit" → "gemma-4-e4b-it-4bit".
    public static func shortName(_ id: String) -> String { id.split(separator: "/").last.map(String.init) ?? id }

    // MARK: on this device

    public struct Downloaded: Identifiable, Sendable, Hashable {
        public let id: String
        public let bytes: Int64
        public let modified: Date
        public let directory: URL
    }

    /// Where the loader keeps models.
    public static var cacheDirectory: URL { HubCache.default.cacheDirectory }

    /// Every model repository in the cache that has weights.
    public static func downloaded() -> [Downloaded] {
        let fm = FileManager.default
        guard let repos = try? fm.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: nil) else { return [] }
        var out: [Downloaded] = []
        for repo in repos where repo.lastPathComponent.hasPrefix("models--") {
            let parts = repo.lastPathComponent.dropFirst("models--".count).components(separatedBy: "--")
            guard parts.count >= 2 else { continue }
            let id = parts[0] + "/" + parts.dropFirst().joined(separator: "--")
            let snapshots = repo.appending(path: "snapshots", directoryHint: .isDirectory)
            guard let revisions = try? fm.contentsOfDirectory(at: snapshots, includingPropertiesForKeys: nil) else { continue }
            let snapshot = revisions.first { fm.fileExists(atPath: $0.appending(path: "config.json").path) } ?? revisions.first
            guard let snapshot,
                  let files = try? fm.contentsOfDirectory(at: snapshot, includingPropertiesForKeys: nil),
                  files.contains(where: { $0.pathExtension == "safetensors" }) else { continue }
            let blobs = repo.appending(path: "blobs", directoryHint: .isDirectory)
            let bytes = folderBytes(blobs)
            let modified = (try? repo.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            out.append(Downloaded(id: id, bytes: bytes, modified: modified, directory: repo))
        }
        return out.sorted { $0.id < $1.id }
    }

    public static func isDownloaded(_ id: String) -> Bool { downloaded().contains { $0.id == id } }

    /// Removes a model's files. The chosen model falls back to the default if it is the one removed.
    public static func delete(_ id: String) throws {
        guard let model = downloaded().first(where: { $0.id == id }) else { return }
        try FileManager.default.removeItem(at: model.directory)
        if chosenId == id { choose(defaultId) }
    }

    private static func folderBytes(_ url: URL) -> Int64 {
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { return 0 }
        var total: Int64 = 0
        for case let f as URL in e {
            guard let v = try? f.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]), v.isRegularFile == true else { continue }
            total += Int64(v.fileSize ?? 0)
        }
        return total
    }

    // MARK: the picks

    /// A short, curated shelf of answer models known to run in this build, so Browse has something to show with no
    /// search and no network: what each is for, its weights' size, and which jobs it can take. Sizes are the 4-bit
    /// weights, rounded; "fits" is judged against this Mac like any other model. The chosen default comes first.
    public struct Pick: Identifiable, Sendable, Hashable {
        public let id: String
        public let name: String
        public let about: String
        public let bytes: Int64
        /// "answer", "vision", "fast"
        public let roles: [String]
    }

    public static let picks: [Pick] = [
        Pick(id: defaultId, name: "Gemma 4 E4B", about: "The default. Answers, Studio, agents, and it can look at pictures. The model every part of the app is tuned for.", bytes: 4_800_000_000, roles: ["answer", "vision"]),
        Pick(id: "mlx-community/gemma-4-e2b-it-4bit", name: "Gemma 4 E2B", about: "Gemma 4's small sibling: quicker and lighter, for a Mac with less memory.", bytes: 2_900_000_000, roles: ["answer", "vision"]),
        Pick(id: "mlx-community/Phi-4-mini-instruct-4bit", name: "Phi-4 mini", about: "The old app's fast model: short jobs, quick answers, a second opinion from another family.", bytes: 2_100_000_000, roles: ["answer", "fast"]),
        Pick(id: "mlx-community/Llama-3.2-3B-Instruct-4bit", name: "Llama 3.2 3B", about: "A small, well-known all-rounder for quick answers.", bytes: 1_900_000_000, roles: ["answer", "fast"]),
        Pick(id: "mlx-community/SmolLM3-3B-4bit", name: "SmolLM3 3B", about: "A compact model that follows instructions well and runs anywhere.", bytes: 1_800_000_000, roles: ["answer", "fast"]),
        Pick(id: "mlx-community/Mistral-7B-Instruct-v0.3-4bit", name: "Mistral 7B", about: "A stronger writer for a Mac with room; slower than the Gemmas.", bytes: 4_100_000_000, roles: ["answer"]),
    ]

    /// What to tell a person when Hugging Face cannot be reached, instead of the client's error code.
    public static func friendly(_ error: Error) -> String {
        let text = error.localizedDescription
        SoakTrace.log("hugging face: \(type(of: error)) \(text)")
        if error is URLError || text.contains("offline") || text.contains("Internet") || text.contains("network connection") {
            return "Hugging Face can't be reached. Check the connection and try again; the picks are always here."
        }
        // Hugging Face answered, but not with a result (a 4xx on a parameter, a 429 when busy): say what it said, so the
        // cause is on screen rather than hidden behind "can't be reached".
        return "Hugging Face answered with a problem: \(text). The picks are always here."
    }

    // MARK: will it run here?

    /// Whether a Hugging Face model can run in this app, decided before a byte of weights is fetched: its architecture
    /// (`model_type`) must be one the MLX loaders in this build know, and the repository must hold safetensors weights
    /// and a tokenizer. Nothing else may be downloaded (Patrick, 2026-12-03): a model that cannot load is refused with
    /// the reason, never offered. The family and maker are named for every model, Qwen included.
    public struct Compatibility: Sendable, Hashable {
        public let id: String
        public let modelType: String
        public let family: String
        public let quantized: Bool
        /// nil when the model runs here; otherwise why it does not.
        public let problem: String?
        /// What the repository says about itself, for the card's details; the listing may lack these when the Hub
        /// refuses the detailed query, so the per-model check fills them in.
        public var bytes: Int64? = nil
        public var parameters: Int64? = nil
        public var license: String? = nil
        public var updated: Date? = nil
        public var downloads: Int? = nil
        public var likes: Int? = nil
        public var gated: Bool = false
        public var runs: Bool { problem == nil }
        public var line: String {
            if let problem { return "won't run here: \(problem)" }
            return "runs here · \(modelType)\(quantized ? "" : " · full weights, not quantized")"
        }
    }

    private static let compatibilityLock = NSLock()
    nonisolated(unsafe) private static var compatibilityCache: [String: Compatibility] = [:]

    /// What Browse offers besides answer models. Image and embedding models are listed from Hugging Face too (Patrick,
    /// 2026-12-11), but only the ones the app's own pipelines load can run: the two FLUX image models, and EmbeddingGemma 2,
    /// whose vectors every notebook's index is built with.
    public static let imageIds = ["black-forest-labs/FLUX.1-schnell", "black-forest-labs/FLUX.2-klein-4B"]
    public static let embeddingId = "google/embeddinggemma-300m"

    /// Why a model of this role cannot run here, or nil when it can. Answer models are judged by the loaders instead.
    public static func roleProblem(id: String, role: String) -> String? {
        switch role {
        case "image": return imageIds.contains(id) ? nil : "backdrops are painted by the app's own FLUX pipelines, so only FLUX.1 schnell and FLUX.2 Klein load in this build"
        case "embedding": return id == embeddingId ? nil : "every notebook's index is built with EmbeddingGemma 2's vectors; a different search model would mean re-indexing every notebook on every device"
        default: return nil
        }
    }

    public static func compatibility(of id: String, role: String = "answer") async -> Compatibility {
        let key = role == "answer" ? id : "\(role):\(id)"
        if let cached = compatibilityLock.withLock({ compatibilityCache[key] }) { return cached }
        let c = await readCompatibility(of: id, role: role)
        compatibilityLock.withLock { compatibilityCache[key] = c }
        return c
    }

    static func readCompatibility(of id: String, role: String = "answer") async -> Compatibility {
        let family = ModelLab.family(of: id)
        func no(_ why: String, type: String = "") -> Compatibility { Compatibility(id: id, modelType: type, family: family, quantized: false, problem: why) }
        guard let url = URL(string: "https://huggingface.co/api/models/\(id)") else { return no("not a model id") }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let answer = try? await URLSession.shared.data(for: request),
              let http = answer.1 as? HTTPURLResponse else { return no("Hugging Face could not be reached, so it cannot be checked") }
        let data = answer.0
        guard http.statusCode == 200 else { return no(http.statusCode == 401 || http.statusCode == 403 ? "its licence must be accepted on Hugging Face first" : "Hugging Face answered \(http.statusCode)") }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return no("its description could not be read") }
        let siblings = (json["siblings"] as? [[String: Any]])?.compactMap { $0["rfilename"] as? String } ?? []
        let tags = json["tags"] as? [String] ?? []
        let config = json["config"] as? [String: Any]
        let type = (config?["model_type"] as? String) ?? ""
        var c: Compatibility
        if role == "answer" {
            c = await judge(id: id, family: family, type: type, files: siblings, tags: tags)
        } else {
            // Not loaded by MLX's language loaders: the pipelines decide, and the page only supplies the card's facts.
            c = Compatibility(id: id, modelType: (json["pipeline_tag"] as? String) ?? type, family: family, quantized: false, problem: roleProblem(id: id, role: role))
        }
        c.bytes = weightBytes(safetensorsValue(json["safetensors"]))
        if let st = json["safetensors"] as? [String: Any], let total = st["total"] as? Double { c.parameters = Int64(total) }
        c.license = (json["cardData"] as? [String: Any])?["license"] as? String ?? tags.first { $0.hasPrefix("license:") }.map { String($0.dropFirst("license:".count)) }
        c.downloads = json["downloads"] as? Int
        c.likes = json["likes"] as? Int
        if let g = json["gated"] { c.gated = (g as? Bool) ?? ((g as? String).map { $0 != "false" } ?? false) }
        if let iso = json["lastModified"] as? String { c.updated = (try? Date(iso, strategy: .iso8601)) ?? (try? Date(iso, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) }
        return c
    }

    /// The JSON `safetensors` object as the Hub client's value type, so one `weightBytes` serves both paths.
    static func safetensorsValue(_ any: Any?) -> [String: Value]? {
        guard let st = any as? [String: Any], let params = st["parameters"] as? [String: Any] else { return nil }
        var out: [String: Value] = [:]
        for (k, v) in params { if let i = v as? Int { out[k] = .int(i) } else if let d = v as? Double { out[k] = .double(d) } }
        return ["parameters": .object(out)]
    }

    /// The decision itself, given what the repository says; pure apart from the loaders' registries.
    static func judge(id: String, family: String, type: String, files: [String], tags: [String]) async -> Compatibility {
        func no(_ why: String) -> Compatibility { Compatibility(id: id, modelType: type, family: family, quantized: false, problem: why) }
        guard !type.isEmpty else { return no("its configuration names no architecture") }
        var known = await LLMModelFactory.shared.typeRegistry.contains(type)
        #if os(macOS)
        if !known { known = await VLMModelFactory.shared.typeRegistry.contains(type) }
        #endif
        guard known else { return no("the \(type) architecture is not one this build of LocalBook can load") }
        guard files.contains(where: { $0.hasSuffix(".safetensors") }) else { return no("it has no safetensors weights (MLX needs them)") }
        guard files.contains(where: { $0 == "tokenizer.json" || $0 == "tokenizer.model" || $0 == "tokenizer_config.json" }) else { return no("it has no tokenizer files") }
        guard files.contains("config.json") else { return no("it has no config.json") }
        let quantized = tags.contains { $0.hasSuffix("-bit") } || id.lowercased().contains("bit") || id.lowercased().contains("q4") || id.lowercased().contains("q8")
        return Compatibility(id: id, modelType: type, family: family, quantized: quantized, problem: nil)
    }

    // MARK: downloading

    /// Fetches the files the loader needs (weights, configs, chat template) into the cache. `progress` is 0…1.
    /// Refused, with the reason, for a model that cannot run here: this is the one door every download goes through.
    public static func download(_ id: String, progress: @escaping @Sendable (Double) -> Void) async throws {
        guard let repo = Repo.ID(rawValue: id) else { throw LabError.model("'\(id)' is not a model id (owner/name)") }
        let c = await compatibility(of: id)
        guard c.runs else { throw LabError.model("\(shortName(id)) \(c.line)") }
        _ = try await HubClient().downloadSnapshot(of: repo, matching: ["*.safetensors", "*.json", "*.jinja", "*.txt", "*.model"]) { p in
            progress(p.fractionCompleted)
        }
    }

    // MARK: finding models

    public struct Found: Identifiable, Sendable, Hashable {
        public let id: String
        public let author: String
        public let downloads: Int
        public let likes: Int
        /// Weight bytes worked out from the safetensors manifest; nil when the Hub does not report one.
        public let bytes: Int64?
        public let updated: Date?
        public let isMLX: Bool
        public let gated: Bool
    }

    /// The Hub's pipeline tag that lists models of a Browse role; answer models are found by the `mlx` tag instead.
    static func pipelineTag(for role: String) -> String? {
        switch role { case "image": "text-to-image"; case "embedding": "sentence-similarity"; default: nil }
    }

    /// Models on Hugging Face matching `text` (empty: the trending ones), most downloaded first. Answer models are the
    /// MLX ones; image and embedding models are listed by their pipeline tag, whatever format they come in.
    public static func search(_ text: String, role: String = "answer", limit: Int = 40) async throws -> [Found] {
        let q = text.trimmingCharacters(in: .whitespaces)
        let sort = q.isEmpty ? "trendingScore" : "downloads"
        let filter: String? = role == "answer" ? "mlx" : nil
        let pipeline = pipelineTag(for: role)
        let page: PaginatedResponse<Model>
        do {
            page = try await HubClient().listModels(
                search: q.isEmpty ? nil : q, filter: filter, sort: sort, direction: .descending, limit: limit, pipelineTag: pipeline,
                expand: CommaSeparatedList([.known(.downloads), .known(.likes), .known(.lastModified), .known(.safetensors),
                                            .known(.tags), .known(.gated), .known(.author)]))
        } catch let error where !(error is URLError) {
            // The Hub answered but refused the detailed query (a parameter it no longer takes, a busy moment): the plain
            // listing still names the models; sizes and dates are then filled in by the compatibility check.
            SoakTrace.log("hugging face: detailed listing refused (\(error.localizedDescription)); plain listing")
            page = try await HubClient().listModels(search: q.isEmpty ? nil : q, filter: filter, sort: sort, direction: .descending, limit: limit, pipelineTag: pipeline)
        }
        return page.items.map { m in
            Found(id: m.id.rawValue, author: m.author ?? m.id.namespace, downloads: m.downloads ?? 0, likes: m.likes ?? 0,
                  bytes: weightBytes(m.safetensors), updated: m.lastModified, isMLX: m.tags?.contains("mlx") ?? true,
                  gated: m.gated.map { $0 != .notGated } ?? false)
        }
    }

    /// safetensors: { "parameters": { "U32": n, "BF16": m, … }, "total": t } → bytes on disk.
    static func weightBytes(_ safetensors: [String: Value]?) -> Int64? {
        guard let safetensors, case .object(let params)? = safetensors["parameters"] else { return nil }
        var bytes = 0.0
        for (dtype, count) in params {
            let n: Double
            switch count { case .int(let i): n = Double(i); case .double(let d): n = d; default: continue }
            let per: Double
            switch dtype.uppercased() {
            case "F64", "I64", "U64": per = 8
            case "F32", "I32", "U32": per = 4
            case "F16", "BF16", "I16", "U16": per = 2
            default: per = 1
            }
            bytes += n * per
        }
        return bytes > 0 ? Int64(bytes) : nil
    }

    // MARK: will it fit?

    public struct Budget: Sendable {
        /// Memory in the machine.
        public let physicalGB: Double
        /// What the GPU may hold at once (Metal's recommended working set); the unified memory a model competes for.
        public let workingSetGB: Double
        /// This app's footprint right now.
        public let inUseGB: Double
    }

    public static func budget() -> Budget {
        let physical = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        var working = physical * 0.75
        #if canImport(Metal)
        if let device = MTLCreateSystemDefaultDevice() { working = Double(device.recommendedMaxWorkingSetSize) / 1_073_741_824 }
        #endif
        return Budget(physicalGB: physical, workingSetGB: working, inUseGB: MemoryProbe.footprintMB() / 1024)
    }

    public enum Fit: Sendable { case fits, tight, tooBig }

    /// Weights plus room for the context (about a fifth again, 2 GB at least) against the working set, with the search
    /// model and the app's own use already in it.
    public static func fit(bytes: Int64, budget: Budget = budget()) -> Fit {
        let weightsGB = Double(bytes) / 1_073_741_824
        let need = weightsGB + max(2, weightsGB * 0.2)
        let room = budget.workingSetGB - 1.5                   // search model, reranker and the app itself
        if need <= room * 0.8 { return .fits }
        if need <= room { return .tight }
        return .tooBig
    }
}
