import Foundation
import SQLite3

/// The library's own health, in a few SQL questions: the checks the old app's health portal ran against its store
/// (`data_health.py`, the integrity and orphan checks of `health_portal.py`), for Settings › Library › Health and the
/// health light at the foot of the sidebar. Every question is cheap except `quickCheck`, which reads the file.
extension LibraryStore {
    /// SQLite's `PRAGMA quick_check`: nil when the file is sound, otherwise the first problem it names. Seconds on a
    /// library of gigabytes, so callers run it off the main path and never on every refresh.
    public func quickCheck() -> String? {
        guard let s = try? statement("PRAGMA quick_check(1)") else { return lastError }
        defer { sqlite3_finalize(s) }
        guard sqlite3_step(s) == SQLITE_ROW, let text = sqlite3_column_text(s, 0) else { return "quick_check gave no answer" }
        let line = String(cString: text)
        return line == "ok" ? nil : line
    }

    /// Passages whose notebook is gone (a notebook removed while its passages were still being written).
    public func orphanedChunkCount() -> Int {
        one("SELECT COUNT(*) FROM chunks WHERE notebook_id NOT IN (SELECT id FROM notebooks)")
    }

    /// Removes the passages, texts and source rows of notebooks that no longer exist. Returns how many passages went.
    @discardableResult
    public func removeOrphanedChunks() throws -> Int {
        let n = orphanedChunkCount()
        guard n > 0 else { return 0 }
        dropMatrix()
        try exec("BEGIN IMMEDIATE")
        do {
            for t in ["chunks", "sources", "source_text", "note_text"] {
                try exec("DELETE FROM \(t) WHERE notebook_id NOT IN (SELECT id FROM notebooks)")
            }
            try exec("COMMIT")
        } catch { try? exec("ROLLBACK"); throw error }
        return n
    }

    /// Sources that have a row but not one passage (an ingest that failed after the first write, or an import that
    /// kept no text). They cannot be found by any question.
    public func sourcesWithoutPassages() -> Int {
        one("""
            SELECT COUNT(*) FROM sources s
            WHERE NOT EXISTS (SELECT 1 FROM chunks c WHERE c.notebook_id = s.notebook_id AND c.source_id = s.source_id)
            """)
    }

    public struct DuplicateSource: Sendable, Equatable {
        public let notebookId: String
        /// The copy to remove: the newer one; the oldest copy of each text stays.
        public let sourceId: String
        public let title: String
    }

    /// The extra copies of a source added twice to one notebook: synced sources by the Mac's hash, sources made here by
    /// their whole text. The oldest copy of each is kept; these are the others.
    public func duplicateSources() -> [DuplicateSource] {
        var out: [DuplicateSource] = []
        let queries = [
            // Synced from a Mac: the hash the Mac computed.
            """
            SELECT s.notebook_id, s.source_id FROM sources s
            WHERE s.hash <> 'local' AND EXISTS (
              SELECT 1 FROM sources o WHERE o.notebook_id = s.notebook_id AND o.hash = s.hash AND o.source_id <> s.source_id
                AND (COALESCE(o.created, '') < COALESCE(s.created, '') OR (COALESCE(o.created, '') = COALESCE(s.created, '') AND o.source_id < s.source_id)))
            """,
            // Made here: the same text in the same notebook.
            """
            SELECT t.notebook_id, t.source_id FROM source_text t JOIN sources s ON s.notebook_id = t.notebook_id AND s.source_id = t.source_id
            WHERE LENGTH(t.text) > 0 AND EXISTS (
              SELECT 1 FROM source_text u JOIN sources r ON r.notebook_id = u.notebook_id AND r.source_id = u.source_id
              WHERE u.notebook_id = t.notebook_id AND u.source_id <> t.source_id AND LENGTH(u.text) = LENGTH(t.text) AND u.text = t.text
                AND (COALESCE(r.created, '') < COALESCE(s.created, '') OR (COALESCE(r.created, '') = COALESCE(s.created, '') AND r.source_id < s.source_id)))
            """,
        ]
        for sql in queries {
            guard let s = try? statement(sql) else { continue }
            defer { sqlite3_finalize(s) }
            while sqlite3_step(s) == SQLITE_ROW {
                let notebook = String(cString: sqlite3_column_text(s, 0)), source = String(cString: sqlite3_column_text(s, 1))
                if out.contains(where: { $0.notebookId == notebook && $0.sourceId == source }) { continue }
                out.append(.init(notebookId: notebook, sourceId: source, title: sourceTitle(notebook: notebook, sourceId: source)))
            }
        }
        return out
    }

    private func sourceTitle(notebook: String, sourceId: String) -> String {
        guard let s = try? statement("SELECT MIN(filename) FROM chunks WHERE notebook_id=? AND source_id=?") else { return sourceId }
        defer { sqlite3_finalize(s) }
        bind(s, 1, notebook); bind(s, 2, sourceId)
        guard sqlite3_step(s) == SQLITE_ROW, let text = sqlite3_column_text(s, 0) else { return sourceId }
        return String(cString: text)
    }

    /// Size of the library file and its journal on disk.
    public func fileBytes() -> Int64 {
        guard let file = filePath() else { return 0 }
        var total: Int64 = 0
        for suffix in ["", "-wal", "-shm"] {
            if let n = (try? FileManager.default.attributesOfItem(atPath: file + suffix)[.size] as? NSNumber)?.int64Value { total += n }
        }
        return total
    }

    /// Where SQLite says the main database lives (the store keeps no copy of its path).
    public func filePath() -> String? {
        guard let s = try? statement("PRAGMA database_list") else { return nil }
        defer { sqlite3_finalize(s) }
        while sqlite3_step(s) == SQLITE_ROW {
            guard let name = sqlite3_column_text(s, 1), String(cString: name) == "main", let file = sqlite3_column_text(s, 2) else { continue }
            let p = String(cString: file)
            return p.isEmpty ? nil : p
        }
        return nil
    }

    private func one(_ sql: String) -> Int {
        guard let s = try? statement(sql) else { return 0 }
        defer { sqlite3_finalize(s) }
        return sqlite3_step(s) == SQLITE_ROW ? Int(sqlite3_column_int64(s, 0)) : 0
    }
}
