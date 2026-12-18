import Foundation
import LocalBookCore
import SQLite3

/// The library of the LocalBook that came before this app (the Python one), found on this Mac without that app
/// running. Read-only: the folder is looked at, never changed. Sandboxed, this app cannot read another app's folder in
/// Library by itself, so the Mac app asks for the folder once (an open panel, kept as a bookmark); `find()` still
/// works for a build without the sandbox.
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
            guard let pem = p["cert_pem"] as? String, let der = PEM.der(pem) else { continue }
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
    static func documents(in url: URL, kinds: [String] = ["collector_config", "people_config", "curator_config"]) -> [String: [String: Data]] {
        var out: [String: [String: Data]] = [:]
        var db: OpaquePointer?
        let uri = "file:\(url.path(percentEncoded: true))?mode=ro&immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK, let db else { return out }
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        let list = kinds.map { "'" + $0.replacingOccurrences(of: "'", with: "") + "'" }.joined(separator: ",")
        guard sqlite3_prepare_v2(db, "SELECT kind, key, body_json FROM documents WHERE kind IN (\(list))", -1, &stmt, nil) == SQLITE_OK, let stmt else { return out }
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

// MARK: - Everything else: memory, findings, highlights, videos, watched folders

extension OldLibrary {
    /// The rest of what the old app held, so nothing is left behind on purpose (Patrick, 2026-12-04: everything from the
    /// old app comes over by default).
    public struct MoreImport: Sendable {
        public var memories = 0, findings = 0, highlights = 0, videos = 0
        /// The writing assistant's voice profile came over.
        public var voiceProfile = false
        /// The user's own briefing styles (the old app's custom skills), blocked senders, weekly bundles and routing rules.
        public var skills = 0, blockedSenders = 0, weeklySenders = 0, routingRules = 0
        /// Visuals the old app saved without a drawing: nothing to bring.
        public var visualsWithoutDrawing = 0
        /// Folders the old app watched. The sandbox cannot be handed them; the person re-adds each one once.
        public var watchedFolders: [String] = []
        public var problems: [String] = []
    }

    public static func importMore(from folder: URL, notebooks: Set<String>) async -> MoreImport {
        var out = MoreImport()
        let db = folder.appending(path: "localbook.db")

        // Memory: core facts (documents of kind core_memory, or memory/core_memory.json) and archival records.
        do {
            let memory = try MemoryStore()
            let have = Set(try await memory.all().map(\.text))
            var facts: [[String: Any]] = []
            for (_, body) in documents(in: db, kinds: ["core_memory"])["core_memory"] ?? [:] {
                if let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any] { facts.append(obj) }
            }
            if facts.isEmpty, let data = try? Data(contentsOf: folder.appending(path: "memory/core_memory.json")),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                facts = (obj["entries"] as? [[String: Any]]) ?? (obj.values.compactMap { $0 as? [String: Any] })
            }
            for f in facts {
                let key = (f["key"] as? String ?? "").trimmingCharacters(in: .whitespaces)
                let value = (f["value"] as? String ?? "").trimmingCharacters(in: .whitespaces)
                guard !value.isEmpty else { continue }
                let text = key.isEmpty ? value : "\(key): \(value)"
                guard !have.contains(text) else { continue }
                _ = try await memory.add(.core, text: text, category: f["category"] as? String ?? "", source: "old-app")
                out.memories += 1
            }
            let recall = folder.appending(path: "memory", directoryHint: .isDirectory).appending(path: "recall_memory.db")
            for r in rows(in: recall, sql: "SELECT content, topics, source_notebook_id FROM archival_records ORDER BY created_at") {
                let text = (r["content"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty, !have.contains(text) else { continue }
                if let nb = r["source_notebook_id"] as? String, !nb.isEmpty, !notebooks.contains(nb) { continue }
                let topics = (r["topics"] as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String] } ?? []
                _ = try await memory.add(.archival, text: text, category: topics.prefix(3).joined(separator: ", "), source: "old-app")
                out.memories += 1
            }
        } catch { out.problems.append("Memory: \(error.localizedDescription)") }

        // Findings and highlights become findings here.
        let haveFindings = Set(FindingsStore.all(notebook: nil).map(\.id))
        for r in rows(in: db, sql: "SELECT id, notebook_id, type, title, content_json, tags, starred, created_at, updated_at FROM findings") {
            guard let id = r["id"] as? String, let nb = r["notebook_id"] as? String, notebooks.contains(nb), !haveFindings.contains(id) else { continue }
            let content = (r["content_json"] as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] } ?? [:]
            var text = ""
            for k in ["text", "content", "answer", "summary", "body", "quote", "note"] { if let v = content[k] as? String, !v.isEmpty { text = v; break } }
            if text.isEmpty {
                let strings: [String] = content.values.compactMap { $0 as? String }
                text = strings.max { $0.count < $1.count } ?? ""
            }
            var refs: [String] = []
            for k in ["source_ids", "sources", "citations"] { if let list = content[k] as? [String] { refs = list; break } }
            if refs.isEmpty, let one = content["source_id"] as? String { refs = [one] }
            let kind = Finding.Kind(rawValue: r["type"] as? String ?? "") ?? .answer
            let tags = (r["tags"] as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String] } ?? []
            FindingsStore.save(Finding(id: id, notebookId: nb, kind: kind, title: r["title"] as? String ?? "Finding", text: text, refs: refs, tags: tags,
                                       starred: (r["starred"] as? Int64 ?? 0) != 0,
                                       created: isoDate(r["created_at"] as? String ?? "") ?? Date(), updated: isoDate(r["updated_at"] as? String ?? "") ?? Date()))
            out.findings += 1
        }
        for r in rows(in: db, sql: "SELECT highlight_id, notebook_id, source_id, highlighted_text, annotation, created_at, updated_at FROM highlights") {
            guard let id = r["highlight_id"] as? String, let nb = r["notebook_id"] as? String, notebooks.contains(nb), !haveFindings.contains(id) else { continue }
            let quote = (r["highlighted_text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !quote.isEmpty else { continue }
            let note = (r["annotation"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            FindingsStore.save(Finding(id: id, notebookId: nb, kind: .highlight, title: String(quote.prefix(80)), text: note.isEmpty ? quote : quote + "\n\n" + note,
                                       refs: [r["source_id"] as? String ?? ""].filter { !$0.isEmpty },
                                       created: isoDate(r["created_at"] as? String ?? "") ?? Date(), updated: isoDate(r["updated_at"] as? String ?? "") ?? Date()))
            out.highlights += 1
        }

        // Videos: the old app's files are copied in as Studio items (the phone route never carried video).
        let haveStudio = Set(StudioStore.all(notebook: nil).map(\.id))
        for r in rows(in: db, sql: "SELECT video_id, notebook_id, topic, narration_script, video_file_path, duration_seconds, created_at FROM video_generations WHERE status = 'completed'") {
            guard let id = r["video_id"] as? String, let nb = r["notebook_id"] as? String, notebooks.contains(nb), !haveStudio.contains(id),
                  let path = r["video_file_path"] as? String, !path.isEmpty else { continue }
            var source = URL(fileURLWithPath: path)
            if !FileManager.default.fileExists(atPath: source.path) {
                source = folder.appending(path: "video", directoryHint: .isDirectory).appending(path: source.lastPathComponent)
            }
            guard FileManager.default.fileExists(atPath: source.path) else { out.problems.append("Video \(r["topic"] as? String ?? id): file missing"); continue }
            let file = "old-\(id).\(source.pathExtension.isEmpty ? "mp4" : source.pathExtension)"
            let dest = StudioStore.folder.appendingPathComponent(file)
            do {
                if !FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.copyItem(at: source, to: dest) }
                let bytes = (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? Int) ?? 0
                var item = StudioItem(id: id, notebookId: nb, kind: .video, title: r["topic"] as? String ?? "Video",
                                      created: isoDate(r["created_at"] as? String ?? "") ?? Date(), body: r["narration_script"] as? String ?? "", origin: "old-app")
                item.mediaFile = file; item.mediaBytes = bytes
                StudioStore.save(item)
                out.videos += 1
            } catch { out.problems.append("Video \(r["topic"] as? String ?? id): \(error.localizedDescription)") }
        }

        // The voice profile (one row), for the writing assistant's "My voice" style.
        if VoiceProfileStore.load() == nil,
           let r = rows(in: db, sql: "SELECT profile_json, sample_count, last_rebuilt FROM voice_profile WHERE id = 1").first,
           let json = (r["profile_json"] as? String).flatMap({ try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }),
           let profile = VoiceProfile(old: json, samples: Int(r["sample_count"] as? Int64 ?? 0), rebuilt: isoDate(r["last_rebuilt"] as? String ?? "")) {
            VoiceProfileStore.save(profile)
            out.voiceProfile = true
        }

        // The user's own skills become briefing styles; the built-in ones are built in here too.
        let haveSkills = Set(SkillsStore.custom().map(\.id))
        let builtin = Set(SkillsStore.builtins.map(\.id))
        for r in rows(in: db, sql: "SELECT skill_id, name, system_prompt, description, is_builtin FROM skills WHERE is_builtin = 0") {
            guard let id = r["skill_id"] as? String, !id.isEmpty, !haveSkills.contains(id), !builtin.contains(id),
                  let prompt = r["system_prompt"] as? String, !prompt.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            SkillsStore.save(StudioSkill(id: id, name: r["name"] as? String ?? id, prompt: prompt, description: r["description"] as? String ?? ""))
            out.skills += 1
        }
        if out.skills == 0, let data = try? Data(contentsOf: folder.appending(path: "skills.json")),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let dict = obj["skills"] as? [String: [String: Any]] {
            for (id, sk) in dict where (sk["is_builtin"] as? Bool) != true && !haveSkills.contains(id) && !builtin.contains(id) {
                guard let prompt = sk["system_prompt"] as? String, !prompt.isEmpty else { continue }
                SkillsStore.save(StudioSkill(id: id, name: sk["name"] as? String ?? id, prompt: prompt, description: sk["description"] as? String ?? ""))
                out.skills += 1
            }
        }

        // The Correspondent's blocklist, weekly bundles and routing rules.
        var mail = CorrespondentStore.load()
        var mailChanged = false
        for r in rows(in: db, sql: "SELECT sender_email, reason, blocked_at, snooze_until FROM sender_blocklist") {
            guard let email = r["sender_email"] as? String, !email.isEmpty, !mail.isBlocked(email, at: .distantPast) else { continue }
            let snooze = (r["snooze_until"] as? String).flatMap(isoDate)
            if let snooze, snooze < Date() { continue }                 // a snooze that ran out blocks nothing any more
            mail.blocked.append(BlockedSender(email: email, reason: r["reason"] as? String, blockedAt: isoDate(r["blocked_at"] as? String ?? "") ?? Date(), snoozeUntil: snooze))
            out.blockedSenders += 1; mailChanged = true
        }
        for r in rows(in: db, sql: "SELECT sender_email, bundle_mode, digest_day, digest_hour FROM sender_settings WHERE bundle_mode = 'weekly_digest'") {
            guard let email = r["sender_email"] as? String, !email.isEmpty, mail.senderModes[MailRouter.normalizeSender(email)] == nil else { continue }
            mail.setMode(SenderMode(bundle: .weekly, digestDay: Int(r["digest_day"] as? Int64 ?? 1), digestHour: Int(r["digest_hour"] as? Int64 ?? 8)), for: email)
            out.weeklySenders += 1; mailChanged = true
        }
        for r in rows(in: db, sql: "SELECT scope_participants, notebook_id, hit_count FROM routing_rules WHERE enabled = 1") {
            guard let nb = r["notebook_id"] as? String, notebooks.contains(nb) else { continue }
            let people = (r["scope_participants"] as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String] } ?? []
            let weight = max(1, Int(r["hit_count"] as? Int64 ?? 0))
            var used = false
            for p in people where p.contains("@") {
                let key = MailRouter.normalizeSender(p)
                var counts = mail.senderRouting[key] ?? [:]
                if counts[nb] == nil { counts[nb] = weight; mail.senderRouting[key] = counts; used = true }
            }
            if used { out.routingRules += 1; mailChanged = true }
        }
        if mailChanged { CorrespondentStore.save(mail) }

        // Visuals come over with the Studio items (their SVG); one line for any saved without a drawing.
        if let r = rows(in: db, sql: "SELECT COUNT(*) AS n FROM visual_generations WHERE svg_markup IS NULL OR trim(svg_markup) = ''").first,
           let n = r["n"] as? Int64, n > 0 {
            out.visualsWithoutDrawing = Int(n)
            out.problems.append("\(n) visual\(n == 1 ? "" : "s") had no drawing saved in the old app, so there was nothing to bring")
        }

        // Watched folders: listed for the person to grant again (the sandbox takes a folder only from a chooser).
        for r in rows(in: db, sql: "SELECT path, notebook_id, enabled FROM folder_links WHERE enabled = 1") {
            if let nb = r["notebook_id"] as? String, !nb.isEmpty, !notebooks.contains(nb) { continue }
            if let path = r["path"] as? String, !path.isEmpty { out.watchedFolders.append(path) }
        }
        return out
    }

    /// Rows of one query against an old SQLite file, read-only and without touching its journal; text, integers and
    /// reals come back as String, Int64 and Double. An unreadable file or a missing table gives no rows.
    static func rows(in url: URL, sql: String) -> [[String: Any]] {
        var out: [[String: Any]] = []
        var db: OpaquePointer?
        let uri = "file:\(url.path(percentEncoded: true))?mode=ro&immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK, let db else { return out }
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return out }
        defer { sqlite3_finalize(stmt) }
        let count = sqlite3_column_count(stmt)
        while sqlite3_step(stmt) == SQLITE_ROW {
            var row: [String: Any] = [:]
            for i in 0..<count {
                let name = String(cString: sqlite3_column_name(stmt, i))
                switch sqlite3_column_type(stmt, i) {
                case SQLITE_INTEGER: row[name] = sqlite3_column_int64(stmt, i)
                case SQLITE_FLOAT: row[name] = sqlite3_column_double(stmt, i)
                case SQLITE_TEXT: if let c = sqlite3_column_text(stmt, i) { row[name] = String(cString: c) }
                default: break
                }
            }
            out.append(row)
        }
        return out
    }
}

// MARK: - Looking at the folder the person chose

extension OldLibrary {
    /// What a chosen folder turned out to be.
    public enum Look: Sendable, Equatable {
        /// A readable library (the folder itself, or `LocalBook` / `LocalBook-dev` inside it).
        case library(Found)
        /// The library is locked inside its encrypted image, beside an empty folder.
        case locked(OldLibraryLock.Locked)
        /// The chosen folder is named like an old data folder but holds nothing readable. Its image, if the old app
        /// encrypted the library, sits beside it where this app may not look: the person chooses the parent instead.
        case emptyDataFolder(URL)
        case nothing
    }

    /// The old app's data folder names, the one a bundled app uses first.
    public static let folderNames = ["LocalBook", "LocalBook-dev"]
    /// `~/Library/Application Support` in the real home folder: the folder that holds the old app's data folder, its
    /// image, flag and keys. Choosing it once lets this app see all of them.
    public static var supportFolder: URL { candidateFolders[0].deletingLastPathComponent() }

    /// Looks at the folder the person chose (inside its security scope): the folder itself as a library, then each old
    /// data folder inside it, production first, as a library or as a locked image. The production folder wins over the
    /// dev one even when locked: it is the one a bundled old app used, and the image beside it holds its library.
    public static func inspect(chosen: URL) -> Look {
        if let f = peek(folder: chosen), f.notebooks > 0 || f.hasToken { return .library(f) }
        let name = chosen.lastPathComponent
        let parent = folderNames.contains(name) ? chosen.deletingLastPathComponent() : chosen
        let names = folderNames.contains(name) ? [name] : folderNames
        for n in names {
            let folder = parent.appending(path: n, directoryHint: .isDirectory)
            if let f = peek(folder: folder), f.notebooks > 0 || f.hasToken { return .library(f) }
            if let l = OldLibraryLock.locked(folder: folder) { return .locked(l) }
        }
        if let f = peek(folder: chosen) { return .library(f) }          // a database with no notebooks yet: still theirs
        return folderNames.contains(name) ? .emptyDataFolder(chosen) : .nothing
    }

    /// A cheap sign that the old app's data is on this Mac, for the first-launch offer: the folder or its image exists.
    /// The sandbox may hide both (then this is false and the sidebar's "Move my library here…" remains).
    public static var dataSeemsPresent: Bool {
        let fm = FileManager.default
        return candidateFolders.contains { fm.fileExists(atPath: $0.path) || fm.fileExists(atPath: OldLibraryLock.image(for: $0).path) }
    }
}
