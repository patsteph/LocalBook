import Foundation
import SQLite3

/// The old app's library as its folder alone tells it, for a move that cannot wake the old app (it was replaced by
/// this one, is too old, or will not start). `localbook.db` holds the notebooks, each source's extracted text, the
/// Canvas notes, the tags and every Studio item; only the passages and their vectors live in the old app's own index
/// format, so those are cut and embedded again here. Read-only, journal untouched: the old app may be open or gone.
public enum OldFolderRead {
    public struct Notebook: Sendable, Equatable {
        public let id: String, title: String, section: String?, color: String?, collapsed: Bool
    }

    public struct Source: Sendable, Equatable {
        public let id: String, notebookId: String, name: String, text: String, url: String?, format: String, created: String
        public let tags: [String]
    }

    public struct Note: Sendable, Equatable {
        public let id: String, notebookId: String, title: String, text: String, kind: String, created: String
    }

    /// One Studio item the old app made, with the file to copy for audio and video (a path inside the old folder).
    public struct Studio: Sendable {
        public let item: StudioItem
        public let file: URL?
    }

    /// Notebooks in the order the desktop app showed them: those in no section first, then each section in its own
    /// order, all newest first (the old `notebook_layout`). An older database without sections lists them by date.
    public static func notebooks(db: URL) -> [Notebook] {
        guard let conn = open(db) else { return [] }
        defer { sqlite3_close(conn) }
        let sections = rows(conn, "SELECT id, name, collapsed FROM notebook_sections ORDER BY sort_order, created_at")
        var books = rows(conn, "SELECT id, title, section_id, color FROM notebooks ORDER BY created_at DESC")
        if books.isEmpty { books = rows(conn, "SELECT id, title FROM notebooks ORDER BY created_at DESC") }
        let names = Dictionary(sections.compactMap { r -> (String, String)? in
            guard let id = r["id"] as? String, let name = r["name"] as? String else { return nil }
            return (id, name)
        }, uniquingKeysWith: { a, _ in a })
        func make(_ r: [String: Any], section: String?, collapsed: Bool) -> Notebook? {
            guard let id = r["id"] as? String, let title = r["title"] as? String else { return nil }
            return Notebook(id: id, title: title, section: section, color: r["color"] as? String, collapsed: collapsed)
        }
        var out = books.compactMap { r -> Notebook? in
            if let sec = r["section_id"] as? String, names[sec] != nil { return nil }
            return make(r, section: nil, collapsed: false)
        }
        for s in sections {
            guard let sid = s["id"] as? String, let name = names[sid] else { continue }
            let collapsed = ((s["collapsed"] as? Int64) ?? 0) != 0
            out += books.compactMap { r in (r["section_id"] as? String) == sid ? make(r, section: name, collapsed: collapsed) : nil }
        }
        return out
    }

    /// How many sources the old database holds in all, so progress can count before any text is read.
    public static func sourceCount(db: URL) -> Int {
        guard let conn = open(db) else { return 0 }
        defer { sqlite3_close(conn) }
        return (rows(conn, "SELECT COUNT(*) AS n FROM sources").first?["n"] as? Int64).map(Int.init) ?? 0
    }

    /// Every source of one notebook with the text the old app extracted (empty when it kept none), oldest first.
    public static func sources(db: URL, notebook: String) -> [Source] {
        guard let conn = open(db) else { return [] }
        defer { sqlite3_close(conn) }
        return rows(conn, "SELECT id, notebook_id, filename, content, url, format, type, created_at, tags FROM sources WHERE notebook_id = \(quote(notebook)) ORDER BY created_at").compactMap { r in
            guard let id = r["id"] as? String else { return nil }
            let format = (r["format"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (r["type"] as? String ?? "text")
            return Source(id: id, notebookId: notebook, name: r["filename"] as? String ?? "Untitled", text: r["content"] as? String ?? "",
                          url: (r["url"] as? String).flatMap { $0.isEmpty ? nil : $0 }, format: format,
                          created: r["created_at"] as? String ?? "", tags: tags(r["tags"]))
        }
    }

    /// The Canvas notes of one notebook (typed, scanned, dictated), newest first; the old `/migrate/notes`.
    public static func notes(db: URL, notebook: String) -> [Note] {
        guard let conn = open(db) else { return [] }
        defer { sqlite3_close(conn) }
        return rows(conn, "SELECT id, title, content_markdown, note_type, created_at FROM canvas_notes WHERE notebook_id = \(quote(notebook)) ORDER BY updated_at DESC").compactMap { r in
            guard let id = r["id"] as? String else { return nil }
            let text = r["content_markdown"] as? String ?? ""
            let title = (r["title"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty || !title.isEmpty else { return nil }
            return Note(id: id, notebookId: notebook, title: title.isEmpty ? String(text.split(separator: "\n").first?.prefix(80) ?? "Note") : title,
                        text: text, kind: r["note_type"] as? String ?? "note", created: r["created_at"] as? String ?? "")
        }
    }

    /// The tag cloud of one notebook, as the old Sources panel counted it: a topic per tag, most used first, and how
    /// many sources carry no tag at all (the old `/migrate/topics`).
    public static func topics(sources: [Source]) -> (topics: [LibraryStore.TopicInfo], untagged: Int) {
        var counts: [String: Int] = [:]
        var untagged = 0
        for s in sources {
            let clean = Set(s.tags.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
            if clean.isEmpty { untagged += 1 }
            for t in clean { counts[t, default: 0] += 1 }
        }
        let list = counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(200)
        return (list.map { .init(id: $0.key, notebookId: sources.first?.notebookId ?? "", name: $0.key, keywords: [], chunks: 0, sources: $0.value) }, untagged)
    }

    /// Every Studio item the old app made for the given notebooks: briefings, quizzes (multiple choice and true/false
    /// only, as the phone shelf took them), visuals with their SVG, finished audio overviews and videos.
    public static func studio(db: URL, folder: URL, notebooks: Set<String>) -> [Studio] {
        guard let conn = open(db) else { return [] }
        defer { sqlite3_close(conn) }
        let encoder = JSONEncoder()
        var out: [Studio] = []
        func base(_ r: [String: Any], id: String, kind: StudioItem.Kind, title: String) -> StudioItem? {
            guard let nb = r["notebook_id"] as? String, notebooks.contains(nb) else { return nil }
            var item = StudioItem(id: id, notebookId: nb, kind: kind, title: title, created: created(r), body: "")
            item.origin = "mac"; item.rev = r["updated_at"] as? String
            return item
        }
        for r in rows(conn, "SELECT content_id, notebook_id, skill_name, topic, content, created_at, updated_at FROM content_generations") {
            guard let id = r["content_id"] as? String, let text = r["content"] as? String, !text.isEmpty else { continue }
            let skill = r["skill_name"] as? String ?? "", topic = r["topic"] as? String ?? ""
            let title = !topic.isEmpty && topic.lowercased() != skill.lowercased() ? "\(skill): \(topic)" : (skill.isEmpty ? "Document" : skill)
            guard var item = base(r, id: id, kind: .doc, title: title) else { continue }
            item.body = text
            out.append(Studio(item: item, file: nil))
        }
        for r in rows(conn, "SELECT quiz_id, notebook_id, topic, questions_json, created_at, updated_at FROM quiz_generations") {
            guard let id = r["quiz_id"] as? String else { continue }
            let topic = r["topic"] as? String ?? ""
            let qs = questions(r["questions_json"] as? String ?? "")
            guard !qs.isEmpty, let data = try? encoder.encode(qs), var item = base(r, id: id, kind: .quiz, title: topic.isEmpty ? "Quiz" : "Quiz: \(topic)") else { continue }
            item.body = String(decoding: data, as: UTF8.self)
            out.append(Studio(item: item, file: nil))
        }
        for r in rows(conn, "SELECT visual_id, notebook_id, title, topic, svg_markup, created_at, updated_at FROM visual_generations") {
            guard let id = r["visual_id"] as? String, let svg = r["svg_markup"] as? String, svg.contains("<svg") else { continue }
            let topic = r["topic"] as? String ?? ""
            let title = (r["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (topic.isEmpty ? "Visual" : "Visual: \(topic)")
            guard var item = base(r, id: id, kind: .visual, title: title) else { continue }
            item.body = svg
            out.append(Studio(item: item, file: nil))
        }
        for r in rows(conn, "SELECT audio_id, notebook_id, topic, script, duration_seconds, audio_file_path, created_at, updated_at FROM audio_generations WHERE status = 'completed'") {
            guard let id = r["audio_id"] as? String, let url = mediaURL(r["audio_file_path"], folder: folder) else { continue }
            let topic = r["topic"] as? String ?? ""
            let duration = number(r["duration_seconds"])
            let file = id + "." + (url.pathExtension.isEmpty ? "wav" : url.pathExtension)
            let script = AudioScript(file: file, duration: duration, lines: OldAppText.parseScript(r["script"] as? String ?? "", duration: duration))
            guard let data = try? encoder.encode(script), var item = base(r, id: id, kind: .audio, title: topic.isEmpty ? "Audio overview" : "Audio overview: \(topic)") else { continue }
            item.body = String(decoding: data, as: UTF8.self); item.mediaFile = file
            item.mediaBytes = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int
            out.append(Studio(item: item, file: url))
        }
        for r in rows(conn, "SELECT video_id, notebook_id, topic, duration_seconds, video_file_path, created_at, updated_at FROM video_generations WHERE status = 'completed'") {
            guard let id = r["video_id"] as? String, let url = mediaURL(r["video_file_path"], folder: folder) else { continue }
            let topic = r["topic"] as? String ?? ""
            let file = id + "." + (url.pathExtension.isEmpty ? "mp4" : url.pathExtension)
            guard let data = try? encoder.encode(VideoInfo(file: file, duration: number(r["duration_seconds"]))),
                  var item = base(r, id: id, kind: .video, title: topic.isEmpty ? "Video" : "Video: \(topic)") else { continue }
            item.body = String(decoding: data, as: UTF8.self); item.mediaFile = file
            item.mediaBytes = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int
            out.append(Studio(item: item, file: url))
        }
        return out
    }

    /// The old quiz questions in the shelf's shape: multiple choice and true/false with a known right answer; the
    /// rest needed typed answers and are left out (the old `_quiz_for_phone`).
    public static func questions(_ json: String) -> [StudioQuestion] {
        guard let raw = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]] else { return [] }
        return raw.compactMap { q in
            var options = (q["options"] as? [Any] ?? []).map { "\($0)" }
            let kind = (q["question_type"] as? String ?? "").lowercased()
            if options.isEmpty, ["true_false", "true/false", "boolean"].contains(kind) { options = ["True", "False"] }
            let answer = "\(q["answer"] ?? "")".trimmingCharacters(in: .whitespaces)
            guard options.count >= 2,
                  let idx = options.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces).lowercased() == answer.lowercased() }) else { return nil }
            let why = q["explanation"] as? String
            return StudioQuestion(question: q["question"] as? String ?? "", choices: options, answer: idx, why: (why?.isEmpty ?? true) ? nil : why)
        }
    }

    // MARK: helpers

    /// A media path as the old database wrote it (absolute, under its data folder) resolved against the folder we
    /// were given, which may be the same folder under another name or a copy; nil when no such file is there.
    static func mediaURL(_ value: Any?, folder: URL) -> URL? {
        guard let path = value as? String, !path.isEmpty else { return nil }
        let fm = FileManager.default
        if path.hasPrefix("/"), fm.isReadableFile(atPath: path) { return URL(fileURLWithPath: path) }
        // The part after the old data folder's name, whatever its absolute prefix was.
        let parts = path.split(separator: "/").map(String.init)
        for marker in ["LocalBook-dev", "LocalBook"] {
            if let i = parts.lastIndex(of: marker), i + 1 < parts.count {
                let candidate = folder.appending(path: parts[(i + 1)...].joined(separator: "/"))
                if fm.isReadableFile(atPath: candidate.path) { return candidate }
            }
        }
        let relative = folder.appending(path: path)
        return fm.isReadableFile(atPath: relative.path) ? relative : nil
    }

    static func tags(_ v: Any?) -> [String] {
        guard let s = v as? String, let arr = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [Any] else { return [] }
        return arr.map { "\($0)" }
    }

    static func number(_ v: Any?) -> Double {
        switch v { case let d as Double: return d; case let i as Int64: return Double(i); default: return 0 }
    }

    static func created(_ r: [String: Any]) -> Date {
        (r["created_at"] as? String).flatMap(OldAppText.parseDate) ?? Date()
    }

    static func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "''") + "'" }

    static func open(_ url: URL) -> OpaquePointer? {
        var db: OpaquePointer?
        let uri = "file:\(url.path(percentEncoded: true))?mode=ro&immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK, let db else { return nil }
        return db
    }

    /// Rows of one query; a missing table or column gives none. Text, integers and reals come back as String, Int64, Double.
    static func rows(_ db: OpaquePointer, _ sql: String) -> [[String: Any]] {
        var out: [[String: Any]] = []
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
