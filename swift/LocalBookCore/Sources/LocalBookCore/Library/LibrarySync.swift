import Foundation

/// One POST to whoever holds the library: a path and a JSON body, the reply's bytes. The phone link signs its
/// calls; the import from the old app on the same Mac sends a token over loopback. The sync is the same.
public typealias LibraryCall = @Sendable (_ path: String, _ body: Data) async throws -> Data

/// Pulls the Mac's library onto the phone over the signed phone link: a manifest, then — for each
/// notebook whose digest differs — the source hashes, then only the changed sources' chunks.
public enum LibrarySync {
    /// Where the library comes from: the paired Mac over the phone link (`/phone/library/…`, visible notebooks),
    /// or the old LocalBook on this same Mac being moved over (`/migrate/…`, every notebook).
    public enum Origin: Sendable { case pairedMac, oldAppOnThisMac }

    static let importedPrefix = "imported:"

    /// What this phone's embedder is. Vectors from any other embedder are refused.
    public static let expectedModel = "mlx-community/embeddinggemma-2-bf16"
    public static let expectedDims = 768
    public static let expectedMaxTokens = 512

    public struct Manifest: Decodable, Sendable {
        public struct Embedder: Decodable, Sendable {
            public let modelId: String; let dims: Int; let maxTokens: Int
            public let queryTemplate: String; let documentTemplate: String
        }
        public struct Notebook: Decodable, Sendable { public let id: String; public let title: String; public let section: String?; public let color: String?; public let collapsed: Bool?; public let sources: Int; public let chunks: Int; public let digest: String }
        public let embedder: Embedder
        public let notebooks: [Notebook]
    }
    public struct Sources: Decodable, Sendable { public struct Source: Decodable, Sendable { public let sourceId: String; public let hash: String; public let created: String? }; public let sources: [Source] }
    public struct ChunkPage: Decodable, Sendable {
        public struct Row: Decodable, Sendable {
            public let sourceId: String; let chunkIndex: Int; let text: String; let summary: Bool
            public let filename: String; let sourceType: String; let vector: String
        }
        public let chunks: [Row]; let more: Bool; let after: After?
        public struct After: Codable, Sendable { public let sourceId: String; public let chunkIndex: Int }
    }

    public struct Summary: Sendable {
        public var notebooks = 0, notebooksChanged = 0, sourcesFetched = 0, chunksFetched = 0, sourcesRemoved = 0
        public var seconds = 0.0, bytes = 0
        public var recipeVersion: String?
        public var recipeProblems: [String] = []
        /// What the last sync moved, in one plain line.
        public var changeLine: String {
            if sourcesFetched == 0 && sourcesRemoved == 0 { return "nothing changed" }
            var parts: [String] = []
            if sourcesFetched > 0 { parts.append("\(sourcesFetched) sources copied") }
            if sourcesRemoved > 0 { parts.append("\(sourcesRemoved) removed") }
            return parts.joined(separator: ", ")
        }
    }

    private static var decoder: JSONDecoder {
        let d = JSONDecoder(); d.keyDecodingStrategy = .convertFromSnakeCase; return d
    }

    private static func call<T: Decodable>(_ call: LibraryCall, _ path: String, _ json: [String: Any] = [:],
                                           as: T.Type, bytes: inout Int) async throws -> T {
        let data = try await call(path, try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]))
        bytes += data.count
        do { return try decoder.decode(T.self, from: data) }
        catch { throw LibraryError.badResponse("\(path): \(error.localizedDescription)") }
    }

    /// The phone link's call: signed, to the paired Mac. The Mac can take a while to total a big notebook.
    public static func pairedMacCall() throws -> LibraryCall {
        guard let mac = MacLink.paired else { throw LibraryError.notPaired }
        return { path, body in try await MacLink.signedCall(mac, path: path, body: body, timeout: 180) }
    }

    /// Bring the phone's copy in line with the paired Mac. `progress` gets short human-readable lines.
    public static func run(store: LibraryStore, onNotebook: @escaping @Sendable () -> Void = {},
                    progress: @escaping @Sendable (String) -> Void) async throws -> Summary {
        try await run(store: store, call: try pairedMacCall(), origin: .pairedMac, onNotebook: onNotebook, progress: progress)
    }

    /// The sync itself, from either origin.
    public static func run(store: LibraryStore, call mac: @escaping LibraryCall, origin: Origin,
                           onNotebook: @escaping @Sendable () -> Void = {},
                           progress: @escaping @Sendable (String) -> Void) async throws -> Summary {
        let root = origin == .pairedMac ? "/phone/library" : "/migrate"
        let started = Date()
        var sum = Summary()
        progress("Asking the Mac what it has…")
        let manifest = try await call(mac, "\(root)/manifest", as: Manifest.self, bytes: &sum.bytes)
        let key = manifest.embedder
        guard key.modelId == expectedModel, key.dims == expectedDims, key.maxTokens == expectedMaxTokens else {
            throw LibraryError.embedderMismatch("The Mac searches with \(key.modelId) (\(key.dims) numbers, \(key.maxTokens)-token limit); "
                + "this phone uses \(expectedModel) (\(expectedDims), \(expectedMaxTokens)). Its vectors would not match, so nothing was copied.")
        }
        // A different embedder than the last sync means every stored vector is stale.
        let keyString = "\(key.modelId)|\(key.dims)|\(key.maxTokens)|\(key.documentTemplate)"
        if let old = await store.meta("embedder"), old != keyString { try await store.wipe() }
        try await store.setMeta("embedder", keyString)
        try await store.setMeta("query_template", key.queryTemplate)

        // The Mac's answer recipe (prompts, classifier, decode settings, cleaning): kept as published, then
        // checked against the Mac's own sample outputs so a mismatch is reported rather than trusted.
        let recipeData = try await mac("\(root)/recipe", Data("{}".utf8))
        sum.bytes += recipeData.count
        if let recipe = try? decoder.decode(AnswerRecipe.self, from: recipeData) {
            try await store.setMeta("recipe", String(decoding: recipeData, as: UTF8.self))
            sum.recipeVersion = recipe.recipeVersion
            sum.recipeProblems = recipe.check()
        } else {
            sum.recipeProblems = ["The Mac sent an answer recipe this phone cannot read (version mismatch?)"]
        }

        let listed = Set(manifest.notebooks.map(\.id))
        switch origin {
        case .pairedMac:
            // Notebooks the old app moved over but keeps on that Mac only are not in the link's manifest; they stay.
            // One the link does list is the link's to manage from now on.
            // Notebooks made on this device that the Mac has not created yet (it was out of reach) are not its to remove either.
            let imported = Set(await store.metaKeys(prefix: importedPrefix).map { String($0.dropFirst(importedPrefix.count)) })
            let madeHere = await store.localNotebookIds()
            try await store.removeNotebooks(except: listed.union(imported).union(madeHere))
            for id in listed where imported.contains(id) { try await store.deleteMeta(importedPrefix + id) }
        case .oldAppOnThisMac:
            for id in listed { try await store.setMeta(importedPrefix + id, "1") }
        }
        sum.notebooks = manifest.notebooks.count
        // The Mac's profile, core memory, entities and relationships (they shape its answers). Best effort: an
        // older Mac without this endpoint just leaves the phone without them.
        for nb in manifest.notebooks {
            if let p = try? await call(mac, "\(root)/personal", ["notebook_id": nb.id], as: PersonalContext.self, bytes: &sum.bytes),
               let data = try? JSONEncoder().encode(p) {
                try await store.setMeta("personal:" + nb.id, String(decoding: data, as: UTF8.self))
            }
        }
        let local = Dictionary(await store.notebooks().map { ($0.id, $0.digest) }, uniquingKeysWith: { a, _ in a })
        for (i, nb) in manifest.notebooks.enumerated() {
            let datesKnown = await store.meta("created:\(nb.id)") == "1"                      // older copies learn their dates once, from the (small) source list
            if local[nb.id] == nb.digest && datesKnown { progress("\(nb.title): up to date"); continue }
            sum.notebooksChanged += 1
            progress("\(nb.title): comparing (\(i + 1) of \(manifest.notebooks.count))…")
            let remote = try await call(mac, "\(root)/sources", ["notebook_id": nb.id], as: Sources.self, bytes: &sum.bytes)
            let have = await store.sourceHashes(notebook: nb.id)
            let remoteHashes = Dictionary(remote.sources.map { ($0.sourceId, $0.hash) }, uniquingKeysWith: { a, _ in a })
            let removed = have.keys.filter { remoteHashes[$0] == nil && !$0.hasPrefix(LibraryStore.localNotePrefix) }   // notes made on this phone are not the Mac's to remove
            let resend = remote.sources.filter { have[$0.sourceId] != $0.hash }.map(\.sourceId)
            sum.sourcesRemoved += removed.count
            progress("\(nb.title): \(resend.count) of \(remote.sources.count) sources changed")
            // Stored batch by batch: a sync that is cut short (phone locked, app closed, memory pressure) keeps
            // what it already copied, and the next one fetches only the sources still missing. The notebook's
            // digest is written with the last batch only, so a partial copy never looks finished.
            let batches = stride(from: 0, to: resend.count, by: 40).map { Array(resend[$0..<min($0 + 40, resend.count)]) }
            var received = 0
            for (n, batch) in batches.enumerated() {
                var rows: [LibraryChunk] = []
                var after: ChunkPage.After?
                repeat {
                    var body: [String: Any] = ["notebook_id": nb.id, "source_ids": batch, "limit": 200]
                    if let after { body["after"] = ["source_id": after.sourceId, "chunk_index": after.chunkIndex] }
                    let page = try await call(mac, "\(root)/chunks", body, as: ChunkPage.self, bytes: &sum.bytes)
                    for r in page.chunks {
                        guard let vec = Data(base64Encoded: r.vector), vec.count == expectedDims * 2 else { continue }
                        rows.append(.init(notebookId: nb.id, sourceId: r.sourceId, chunkIndex: r.chunkIndex, text: r.text,
                                          summary: r.summary, filename: r.filename, sourceType: r.sourceType, vector: vec))
                    }
                    progress("\(nb.title): \(received + rows.count) chunks received")
                    after = page.more ? page.after : nil
                } while after != nil
                received += rows.count
                let last = n == batches.count - 1
                try await store.apply(notebook: nb.id, title: nb.title, digest: last ? nb.digest : "partial",
                                      removed: n == 0 ? removed : [], resent: batch, chunks: rows,
                                      hashes: remoteHashes.filter { batch.contains($0.key) })
            }
            if batches.isEmpty {
                try await store.apply(notebook: nb.id, title: nb.title, digest: nb.digest, removed: removed, resent: [],
                                      chunks: [], hashes: [:])
            }
            try await store.setCreated(notebook: nb.id, dates: Dictionary(remote.sources.compactMap { s in s.created.map { (s.sourceId, $0) } }, uniquingKeysWith: { a, _ in a }))
            try await store.setMeta("created:\(nb.id)", "1")
            sum.sourcesFetched += resend.count
            sum.chunksFetched += received
            // This notebook is complete: let the app use it now, in the desktop's order, while the rest still copy.
            try await store.setLayout(manifest.notebooks.enumerated().map { (id: $1.id, position: $0, section: $1.section, color: $1.color, collapsed: $1.collapsed ?? false) })
            onNotebook()
        }
        // The desktop's order and sections (the manifest lists notebooks in the order the desktop shows them).
        try await store.setLayout(manifest.notebooks.enumerated().map { (id: $1.id, position: $0, section: $1.section, color: $1.color, collapsed: $1.collapsed ?? false) })
        try await store.setMeta("last_sync", ISO8601DateFormatter().string(from: Date()))
        sum.seconds = Date().timeIntervalSince(started)
        return sum
    }
}
