import Foundation
import LocalBookCore

/// Moves the library of the LocalBook already on this Mac (the Python app) into this app, in one go and one way.
/// The old app must be running: it answers over loopback (`/migrate/…`, backend/api/migrate.py) with the same
/// shapes the phone link uses, for every notebook, plus each source's whole text and the Canvas notes. The old app's
/// folder is read once, for the token that lets a process on this Mac talk to it; nothing in it is changed.
public enum LibraryImport {
    public struct OldApp: Sendable {
        public let folder: URL
        public let token: String
        public let port: Int
        public let name: String
        /// The old app's device id, the one a pairing made from this app would have pinned.
        public let deviceId: String
        public let notebooks: Int
        public let deviceOnly: Int
    }

    public struct Report: Sendable {
        public var notebooks = 0, sources = 0, chunks = 0, texts = 0, notes = 0, studio = 0, agentKeys = 0
        /// Of the Studio items, the old visuals (their SVG, shown as a picture).
        public var visuals = 0
        /// Questions on the learning journey and Canvas maps, read from the old folder's database.
        public var journey = 0, canvases = 0
        /// The agents' set-ups, the pinned phones and the preferred notebook, read from the old folder.
        public var agents = OldLibrary.AgentImport()
        /// Memory, findings, highlights, videos and the watched folders to grant again.
        public var more = OldLibrary.MoreImport()
        public var seconds = 0.0
        public var problems: [String] = []
    }

    /// Where the old app keeps its data. The real home folder, not this app's sandbox container.
    public static var defaultFolder: URL {
        let home = getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appending(path: "Library/Application Support/LocalBook", directoryHint: .isDirectory)
    }

    /// Reads the old app's token from its folder and asks it what it has. Call inside the folder's security scope.
    public static func find(folder: URL) async throws -> OldApp {
        let tokenURL = folder.appending(path: ".app_token")
        guard let raw = try? String(contentsOf: tokenURL, encoding: .utf8) else {
            throw LabError.model("That folder has no .app_token, so it is not the LocalBook folder (usually ~/Library/Application Support/LocalBook).")
        }
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var port = 8000
        if let env = try? String(contentsOf: folder.appending(path: ".env"), encoding: .utf8) {
            for line in env.split(separator: "\n") where line.hasPrefix("API_PORT=") {
                port = Int(line.dropFirst("API_PORT=".count).trimmingCharacters(in: .whitespaces)) ?? port
            }
        }
        let call = loopback(token: token, port: port)
        let data: Data
        do { data = try await call("/migrate/hello", Data("{}".utf8)) }
        catch {
            throw LabError.model("The LocalBook on this Mac is not answering (port \(port)). Open it, wait for it to finish starting, and try again. (\(error.localizedDescription))")
        }
        guard let r = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw LabError.model("The old app gave an answer this app cannot read.") }
        return OldApp(folder: folder, token: token, port: port, name: r["name"] as? String ?? "LocalBook",
                      deviceId: r["device_id"] as? String ?? "", notebooks: r["notebooks"] as? Int ?? 0, deviceOnly: r["device_only"] as? Int ?? 0)
    }

    static func loopback(token: String, port: Int) -> LibraryCall {
        return { path, body in
            var req = URLRequest(url: URL(string: "http://127.0.0.1:\(port)\(path)")!)
            req.httpMethod = "POST"
            req.timeoutInterval = 300
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue(token, forHTTPHeaderField: "x-localbook-token")
            let (data, response) = try await URLSession.shared.data(for: req)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else {
                let detail = String(decoding: data.prefix(200), as: UTF8.self)
                throw LabError.model(status == 401 ? "the old app refused the token (it changes on every launch; choose the folder again)" : "\(path): HTTP \(status) \(detail)")
            }
            return data
        }
    }

    /// Everything, in order: notebooks with their chunks and vectors (the sync, from the old app), the whole text of
    /// every source, the Canvas notes, then the Studio items, topics, the learning journey with the Canvas maps, and
    /// the agents. Safe to run again: each step skips what is here.
    /// `fraction` says how far along the whole move is (0…1), for a progress bar: notebooks with their passages are
    /// the first two thirds, full texts and notes the next quarter, Studio items, topics and keys the rest.
    public static func run(_ app: OldApp, store: LibraryStore, onNotebook: @escaping @Sendable () -> Void = {},
                           fraction: @escaping @Sendable (Double) -> Void = { _ in },
                           progress: @escaping @Sendable (String) -> Void) async throws -> Report {
        let started = Date()
        let call = loopback(token: app.token, port: app.port)
        var report = Report()
        fraction(0.01)
        let total = max(1, app.notebooks)
        let counted = ProgressCounter()
        let sum = try await LibrarySync.run(store: store, call: call, origin: .oldAppOnThisMac, onNotebook: {
            let n = counted.next()
            fraction(0.02 + 0.63 * min(1, Double(n) / Double(total)))
            onNotebook()
        }, progress: progress)
        report.notebooks = sum.notebooks; report.sources = sum.sourcesFetched; report.chunks = sum.chunksFetched
        fraction(0.65)

        // The whole text of each source, for reading (the chunks are pieces of it).
        let books = await store.notebooks()
        for (index, nb) in books.enumerated() {
            fraction(0.65 + 0.25 * Double(index) / Double(max(1, books.count)))
            let sources = await store.sources(notebook: nb.id).filter { !$0.isLocal }
            var done = 0
            for s in sources {
                if await store.hasSourceText(notebook: nb.id, sourceId: s.id) { continue }
                do {
                    let data = try await call("/migrate/source_text", try JSONSerialization.data(withJSONObject: ["notebook_id": nb.id, "source_id": s.id]))
                    if let r = try JSONSerialization.jsonObject(with: data) as? [String: Any], let text = r["text"] as? String, !text.isEmpty {
                        try await store.setSourceText(notebook: nb.id, sourceId: s.id, text: text, url: r["url"] as? String, format: r["format"] as? String)
                        report.texts += 1
                    }
                } catch { report.problems.append("\(s.name): \(error.localizedDescription)") }
                done += 1
                if done % 10 == 0 { progress("\(nb.title): text of \(done) of \(sources.count) sources") }
            }
            // Canvas notes.
            do {
                let data = try await call("/migrate/notes", try JSONSerialization.data(withJSONObject: ["notebook_id": nb.id]))
                if let r = try JSONSerialization.jsonObject(with: data) as? [String: Any], let notes = r["notes"] as? [[String: Any]] {
                    for n in notes {
                        guard let id = n["id"] as? String else { continue }
                        let text = n["text"] as? String ?? ""
                        let title = (n["title"] as? String ?? "").trimmingCharacters(in: .whitespaces)
                        guard !text.isEmpty || !title.isEmpty else { continue }
                        try await store.addImportedNote(.init(id: id, notebookId: nb.id, title: title.isEmpty ? String(text.split(separator: "\n").first?.prefix(80) ?? "Note") : title,
                                                              text: text, kind: n["note_type"] as? String ?? "note", created: n["created_at"] as? String ?? ""))
                        report.notes += 1
                    }
                }
            } catch { report.problems.append("\(nb.title) notes: \(error.localizedDescription)") }
            progress("\(nb.title): text and notes moved")
        }

        fraction(0.9)
        progress("Studio items…")
        let before = StudioStore.all(notebook: nil).count
        let visualsBefore = StudioStore.all(notebook: nil).filter { $0.kind == .visual && $0.body.contains("<svg") }.count
        if await StudioPull.pull(call: call, root: "/migrate/studio") {
            report.studio = max(0, StudioStore.all(notebook: nil).count - before)
            report.visuals = max(0, StudioStore.all(notebook: nil).filter { $0.kind == .visual && $0.body.contains("<svg") }.count - visualsBefore)
        } else if let why = await StudioPull.lastProblem {
            report.problems.append("Studio items: \(why)")
        }
        fraction(0.96)
        progress("Topics…")
        let topicProblems = await TopicsPull.pull(call: call, root: "/migrate", store: store, notebooks: await store.notebooks().map(\.id))
        if !topicProblems.isEmpty { report.problems.append("Topics: \(topicProblems.count) notebook(s) had none readable (\(topicProblems.values.first ?? ""))") }
        progress("Journey and canvases…")
        let brought = OldCanvasImport.bring(from: app.folder.appending(path: "localbook.db"), notebooks: Set(await store.notebooks().map(\.id)))
        report.journey = brought.turns; report.canvases = brought.canvases
        progress("Agent keys and set-ups…")
        report.agentKeys = OldLibrary.importAgentKeys(from: app.folder)
        report.agents = OldLibrary.importAgents(from: app.folder, notebooks: Set(await store.notebooks().map(\.id)))
        report.problems.append(contentsOf: report.agents.problems)
        progress("Memory, findings, videos, voice, styles and senders…")
        report.more = await OldLibrary.importMore(from: app.folder, notebooks: Set(await store.notebooks().map(\.id)))
        report.problems.append(contentsOf: report.more.problems)
        try await store.setMeta("imported_from", app.folder.path)
        try await store.setMeta("imported_at", ISO8601DateFormatter().string(from: Date()))
        fraction(1)
        report.seconds = Date().timeIntervalSince(started)
        SoakTrace.log("import: \(report.notebooks) notebooks, \(report.chunks) chunks, \(report.texts) texts, \(report.notes) notes, \(report.studio) studio, \(report.journey) journey turns, \(report.canvases) canvases in \(Int(report.seconds)) s; \(report.problems.count) problems")
        return report
    }
}

/// Counts notebooks as the sync hands them over, from any thread.
final class ProgressCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func next() -> Int { lock.lock(); defer { lock.unlock() }; n += 1; return n }
}

extension LibraryModel {
    /// The old app's Canvas notes for a notebook (or all), moved over by the import.
    public func importedNotes(in notebook: String?) async -> [LibraryStore.ImportedNote] { await store?.importedNotes(notebook: notebook) ?? [] }

    /// Runs the import against the open library, as a sync: progress shows where sync does, the lists reload after.
    public func importOldApp(_ app: LibraryImport.OldApp, fraction: @escaping @Sendable (Double) -> Void = { _ in },
                             progress: @escaping @Sendable (String) -> Void) async throws -> LibraryImport.Report {
        guard let store else { throw LabError.model("The library is not open.") }
        syncState = .syncing("Moving your library…")
        do {
            let report = try await LibraryImport.run(app, store: store, onNotebook: { Task { @MainActor in await self.refresh() } }, fraction: fraction) { line in
                Task { @MainActor in if case .syncing = self.syncState { self.syncState = .syncing(line) } }
                progress(line)
            }
            await refresh()
            syncState = .idle
            return report
        } catch {
            syncState = .failed(error.localizedDescription)
            throw error
        }
    }
}
