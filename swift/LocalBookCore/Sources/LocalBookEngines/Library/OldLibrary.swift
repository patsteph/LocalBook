import Foundation
import LocalBookCore
import SQLite3

/// The library of the LocalBook that came before this app (the Python one), found on this Mac without that app
/// running. Read-only: the folder is looked at, never changed. The sandbox lets this app read the old app's folder
/// through a read-only exception in the entitlements; when that is missing the Mac app asks for the folder once.
public enum OldLibrary {
    /// What the folder holds, as far as it can be read while the old app is closed.
    public struct Found: Sendable, Equatable {
        public let folder: URL
        /// The old app's version as it last wrote it (`.version`), or empty.
        public let version: String
        /// Notebook titles from the old app's own database, in its order.
        public let notebookTitles: [String]
        /// Sources across every notebook, as the old app counts them.
        public let sources: Int
        /// Agent keys in the old `companion_keys.json`.
        public let agentKeys: Int
        /// Whether the folder holds a fresh token: the old app wrote it the last time it started.
        public let hasToken: Bool
        /// Whether this is the old app's `-dev` folder rather than the one a bundled app uses.
        public let isDevFolder: Bool

        public var notebooks: Int { notebookTitles.count }
    }

    /// The old app's folders, the one a bundled app uses first (`config.py`: `LocalBook`, then `LocalBook-dev`).
    /// The real home folder, not this app's sandbox container.
    public static var candidateFolders: [URL] {
        let home = getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        let support = URL(fileURLWithPath: home).appending(path: "Library/Application Support", directoryHint: .isDirectory)
        return ["LocalBook", "LocalBook-dev"].map { support.appending(path: $0, directoryHint: .isDirectory) }
    }

    /// The first old-app folder on this Mac that holds a library, or nil when there is none (or none readable).
    public static func find() -> Found? {
        for folder in candidateFolders {
            if let found = peek(folder: folder), found.notebooks > 0 || found.hasToken { return found }
        }
        return nil
    }

    /// Looks at one folder. Nil when it is not an old LocalBook folder (no database, no token, no notebooks file)
    /// or the sandbox will not let it be read. Call inside the folder's security scope when the folder was chosen.
    public static func peek(folder: URL) -> Found? {
        let fm = FileManager.default
        let db = folder.appending(path: "localbook.db")
        let token = folder.appending(path: ".app_token")
        let notebooksJSON = folder.appending(path: "notebooks.json")
        let hasToken = fm.isReadableFile(atPath: token.path)
        guard fm.isReadableFile(atPath: db.path) || hasToken || fm.isReadableFile(atPath: notebooksJSON.path) else { return nil }

        var titles: [String] = []
        var sources = 0
        if fm.isReadableFile(atPath: db.path), let read = readDatabase(db) {
            titles = read.titles; sources = read.sources
        } else if let data = try? Data(contentsOf: notebooksJSON),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let books = obj["notebooks"] as? [String: [String: Any]] {
            titles = books.values.compactMap { $0["title"] as? String }.sorted()
            sources = books.values.reduce(0) { $0 + (($1["source_count"] as? Int) ?? 0) }
        }
        let version = (try? String(contentsOf: folder.appending(path: ".version"), encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var keys = 0
        if let data = try? Data(contentsOf: folder.appending(path: CompanionKeys.fileName)),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let companions = obj["companions"] as? [String: Any] {
            keys = companions.count
        }
        return Found(folder: folder, version: version, notebookTitles: titles, sources: sources, agentKeys: keys,
                     hasToken: hasToken, isDevFolder: folder.lastPathComponent.hasSuffix("-dev"))
    }

    /// Notebook titles and the source count from the old app's SQLite file, opened read-only and without touching
    /// its lock or journal (`immutable=1`), so the old app may be running or closed.
    private static func readDatabase(_ url: URL) -> (titles: [String], sources: Int)? {
        var db: OpaquePointer?
        let uri = "file:\(url.path(percentEncoded: true))?mode=ro&immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK, let db else { return nil }
        defer { sqlite3_close(db) }
        var titles: [String] = []
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT title FROM notebooks ORDER BY created_at", -1, &stmt, nil) == SQLITE_OK, let stmt else { return nil }
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let c = sqlite3_column_text(stmt, 0) { titles.append(String(cString: c)) }
        }
        sqlite3_finalize(stmt)
        var sources = 0
        var count: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM sources", -1, &count, nil) == SQLITE_OK, let count {
            if sqlite3_step(count) == SQLITE_ROW { sources = Int(sqlite3_column_int64(count, 0)) }
            sqlite3_finalize(count)
        }
        return (titles, sources)
    }

    /// Copies the old app's agent keys into this app's key file, keeping any key this app already issued. Returns how
    /// many came over. The keys are hashes; a key that worked for an agent in the old app works here unchanged.
    @discardableResult
    public static func importAgentKeys(from folder: URL, into base: URL = AppFolders.base) -> Int {
        let oldURL = folder.appending(path: CompanionKeys.fileName)
        guard let data = try? Data(contentsOf: oldURL),
              let old = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oldKeys = old["companions"] as? [String: Any], !oldKeys.isEmpty else { return 0 }
        let newURL = base.appending(path: CompanionKeys.fileName)
        var merged: [String: Any] = ["version": CompanionKeys.storeVersion, "companions": [String: Any]()]
        if let here = try? Data(contentsOf: newURL), let obj = try? JSONSerialization.jsonObject(with: here) as? [String: Any] {
            merged = obj
        }
        var companions = merged["companions"] as? [String: Any] ?? [:]
        var added = 0
        for (id, entry) in oldKeys where companions[id] == nil { companions[id] = entry; added += 1 }
        guard added > 0 else { return 0 }
        merged["companions"] = companions
        do {
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            let out = try JSONSerialization.data(withJSONObject: merged, options: [.prettyPrinted, .sortedKeys])
            try out.write(to: newURL, options: .atomic)
        } catch { return 0 }
        return added
    }
}

// MARK: - Agents, phones and settings

extension OldLibrary {
    /// What came over besides the library.
    public struct AgentImport: Sendable {
        public var collectors = 0, people = 0, curator = false, routedSenders = 0, phones = 0
        public var primaryNotebook: String?
        public var problems: [String] = []
    }

    /// The old app's agent set-ups, read straight from its folder: Collector configs (`documents` kind
    /// `collector_config`, one per notebook), the Curator profile (`curator_config`), People notebooks
    /// (`people_config`), the Correspondent's sender routing (`sender_routing.json`), the phones it had pinned
    /// (`sync/sync.db`, key `phones`) and the preferred notebook (`user_preferences.json`). Each lands only where this
    /// app has nothing yet, so running the move again changes nothing the person has since set up here.
    /// `notebooks` are the ids this app now holds; configs for other notebooks are left behind.
    public static func importAgents(from folder: URL, notebooks: Set<String>) -> AgentImport {
        var out = AgentImport()
        let docs = documents(in: folder.appending(path: "localbook.db"))

        for (key, body) in docs["collector_config"] ?? [:] where notebooks.contains(key) {
            guard !CollectorStore.load(notebook: key).config.isConfigured else { continue }
            do {
                let config = try lenientDecoder.decode(CollectorConfig.self, from: body)
                guard config.isConfigured else { continue }
                CollectorStore.save(CollectorState(config: config), notebook: key)
                out.collectors += 1
            } catch { out.problems.append("Collector for \(key.prefix(8)): \(error.localizedDescription)") }
        }

        for (key, body) in docs["people_config"] ?? [:] where notebooks.contains(key) {
            guard PeopleStore.load(notebook: key).isEmpty else { continue }
            if let config = PeopleStore.importOld(body, notebook: key), !config.isEmpty {
                PeopleStore.save(config, notebook: key)
                out.people += 1
            } else {
                out.problems.append("People set-up for \(key.prefix(8)) could not be read")
            }
        }

        if let body = docs["curator_config"]?["main"] {
            var state = CuratorStore.load()
            if state.profile == CuratorProfile() {   // untouched here
                // The old voice was a dictionary of narrative settings; this app's is one of three names.
                if var obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any] {
                    if !(obj["voice"] is String) { obj["voice"] = nil }
                    if let data = try? JSONSerialization.data(withJSONObject: obj),
                       let profile = try? lenientDecoder.decode(CuratorProfile.self, from: data) {
                        state.profile = profile
                        CuratorStore.save(state)
                        out.curator = true
                    }
                }
            }
        }

        if let data = try? Data(contentsOf: folder.appending(path: "sender_routing.json")),
           let routing = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Int]], !routing.isEmpty {
            var state = CorrespondentStore.load()
            var added = 0
            for (sender, counts) in routing where state.senderRouting[sender] == nil {
                let kept = counts.filter { notebooks.contains($0.key) }
                if !kept.isEmpty { state.senderRouting[sender] = kept; added += 1 }
            }
            if added > 0 { CorrespondentStore.save(state); out.routedSenders = added }
        }

        out.phones = importPhones(from: folder)

        if let data = try? Data(contentsOf: folder.appending(path: "user_preferences.json")),
           let prefs = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let primary = prefs["primary_notebook_id"] as? String, notebooks.contains(primary) {
            out.primaryNotebook = primary
        }
        return out
    }

    /// The phones the old Mac had pinned, pinned here too (their certificates authenticate them, so once the phone
    /// pairs with this Mac it is recognised at once). Nothing is pinned twice.
    static func importPhones(from folder: URL) -> Int {
        let db = folder.appending(path: "sync", directoryHint: .isDirectory).appending(path: "sync.db")
        guard let raw = kv(in: db, key: "phones"),
              let all = try? JSONSerialization.jsonObject(with: raw) as? [String: [String: Any]] else { return 0 }
        let store = PhoneHostStore.shared
        let have = Set(store.phones().map(\.deviceId))
        var added = 0
        for (id, p) in all where p["revoked_at"] == nil && !have.contains(id) {
            guard let pem = p["cert_pem"] as? String, let der = PhoneSignature.der(pem) else { continue }
            let pairedAt = (p["paired_at"] as? Double).map { Date(timeIntervalSince1970: $0) } ?? Date()
            let seen = (p["last_seen"] as? Double).map { Date(timeIntervalSince1970: $0) }
            store.pin(PairedPhone(deviceId: id, name: p["name"] as? String ?? "iPhone", certPEM: pem,
                                  fingerprint: MacLink.fingerprint(of: der), pairedAt: pairedAt, lastSeen: seen))
            added += 1
        }
        return added
    }

    /// Dates the Python app wrote (ISO 8601 with six fractional digits, or none) and this app's own; anything else
    /// becomes now rather than failing the whole record.
    static var lenientDecoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            if let s = try? c.decode(String.self) { return isoDate(s) ?? Date() }
            if let n = try? c.decode(Double.self) { return n > 1e11 ? Date(timeIntervalSince1970: n / 1000) : Date(timeIntervalSince1970: n) }
            return Date()
        }
        return d
    }

    static func isoDate(_ s: String) -> Date? {
        var t = s.trimmingCharacters(in: .whitespaces)
        if let r = t.range(of: #"\.\d{4,}"#, options: .regularExpression) {      // six fractional digits → three
            t.replaceSubrange(r, with: String(t[r].prefix(4)))
        }
        if !t.hasSuffix("Z"), t.range(of: #"[+-]\d\d:\d\d$"#, options: .regularExpression) == nil { t += "Z" }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: t) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: t)
    }

    /// `documents` rows of the old `localbook.db`, by kind then key, read-only without touching its journal.
    static func documents(in url: URL) -> [String: [String: Data]] {
        var out: [String: [String: Data]] = [:]
        var db: OpaquePointer?
        let uri = "file:\(url.path(percentEncoded: true))?mode=ro&immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK, let db else { return out }
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT kind, key, body_json FROM documents WHERE kind IN ('collector_config','people_config','curator_config')", -1, &stmt, nil) == SQLITE_OK, let stmt else { return out }
        defer { sqlite3_finalize(stmt) }
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let k = sqlite3_column_text(stmt, 0), let key = sqlite3_column_text(stmt, 1), let body = sqlite3_column_text(stmt, 2) else { continue }
            out[String(cString: k), default: [:]][String(cString: key)] = Data(String(cString: body).utf8)
        }
        return out
    }

    /// One value of the old sync state's `kv` table.
    static func kv(in url: URL, key: String) -> Data? {
        var db: OpaquePointer?
        let uri = "file:\(url.path(percentEncoded: true))?mode=ro&immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK, let db else { return nil }
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT value FROM kv WHERE key = ?", -1, &stmt, nil) == SQLITE_OK, let stmt else { return nil }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, key, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        guard sqlite3_step(stmt) == SQLITE_ROW, let v = sqlite3_column_text(stmt, 0) else { return nil }
        return Data(String(cString: v).utf8)
    }
}
