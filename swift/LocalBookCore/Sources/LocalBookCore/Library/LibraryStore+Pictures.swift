import Foundation
import SQLite3

/// Passages that describe the pictures inside a source (figures, charts, text in images), kept apart from the
/// source's own text at `pictureIndex` and up, where a note's photo already lives. They take part in search like any
/// passage; the source's text view and its passage count leave them out.
extension LibraryStore {
    /// Adds `chunks` to a source that already exists; each should carry an index at `pictureIndex` or above.
    public func appendPassages(notebook: String, sourceId: String, chunks: [LibraryChunk]) throws {
        guard !chunks.isEmpty else { return }
        dropMatrix()
        try exec("BEGIN IMMEDIATE")
        do {
            let insert = try statement("""
                INSERT OR REPLACE INTO chunks(notebook_id, source_id, chunk_index, text, summary, filename, source_type, vector)
                VALUES (?,?,?,?,?,?,?,?)
                """)
            defer { sqlite3_finalize(insert) }
            for c in chunks {
                sqlite3_reset(insert)
                bind(insert, 1, notebook); bind(insert, 2, sourceId)
                sqlite3_bind_int64(insert, 3, Int64(c.chunkIndex))
                bind(insert, 4, c.text); sqlite3_bind_int(insert, 5, c.summary ? 1 : 0)
                bind(insert, 6, c.filename); bind(insert, 7, c.sourceType)
                _ = c.vector.withUnsafeBytes { sqlite3_bind_blob(insert, 8, $0.baseAddress, Int32($0.count), Self.transient) }
                guard sqlite3_step(insert) == SQLITE_DONE else { throw LibraryError.sqlite(String(cString: sqlite3_errmsg(db))) }
            }
            try exec("COMMIT")
        } catch { try? exec("ROLLBACK"); throw error }
    }

    /// How many picture passages a source has.
    public func pictureCount(notebook: String, sourceId: String) -> Int {
        guard let s = try? statement("SELECT COUNT(*) FROM chunks WHERE notebook_id=? AND source_id=? AND chunk_index >= ?") else { return 0 }
        defer { sqlite3_finalize(s) }
        bind(s, 1, notebook); bind(s, 2, sourceId); sqlite3_bind_int64(s, 3, Int64(Self.pictureIndex))
        return sqlite3_step(s) == SQLITE_ROW ? Int(sqlite3_column_int64(s, 0)) : 0
    }

    public func removePicturePassages(notebook: String, sourceId: String) throws {
        dropMatrix()
        let s = try statement("DELETE FROM chunks WHERE notebook_id=? AND source_id=? AND chunk_index >= ?")
        bind(s, 1, notebook); bind(s, 2, sourceId); sqlite3_bind_int64(s, 3, Int64(Self.pictureIndex)); sqlite3_step(s); sqlite3_finalize(s)
    }

    public struct PictureCandidate: Sendable, Equatable {
        public let notebookId: String, sourceId: String, title: String, format: String, file: String
        public init(notebookId: String, sourceId: String, title: String, format: String, file: String) {
            self.notebookId = notebookId; self.sourceId = sourceId; self.title = title; self.format = format; self.file = file
        }
    }

    /// The meta key that says a source's pictures were looked at ("done:3", "none", "skipped:…").
    public static func picturesKey(_ sourceId: String) -> String { "pictures:" + sourceId }

    /// Sources whose kept original is a kind that can hold pictures and that were never looked at for them.
    public func picturesPending(formats: [String]) -> [PictureCandidate] {
        guard !formats.isEmpty else { return [] }
        let marks = formats.map { _ in "?" }.joined(separator: ",")
        guard let s = try? statement("""
            SELECT t.notebook_id, t.source_id, COALESCE((SELECT MIN(filename) FROM chunks c WHERE c.notebook_id = t.notebook_id AND c.source_id = t.source_id), ''),
                   t.format, t.file
            FROM source_text t
            WHERE t.file IS NOT NULL AND t.format IN (\(marks))
              AND NOT EXISTS (SELECT 1 FROM meta m WHERE m.key = 'pictures:' || t.source_id AND m.value <> '')
              AND EXISTS (SELECT 1 FROM notebooks n WHERE n.id = t.notebook_id)
            ORDER BY t.notebook_id, t.source_id
            """) else { return [] }
        defer { sqlite3_finalize(s) }
        for (i, f) in formats.enumerated() { bind(s, Int32(i + 1), f) }
        var out: [PictureCandidate] = []
        while sqlite3_step(s) == SQLITE_ROW {
            out.append(.init(notebookId: String(cString: sqlite3_column_text(s, 0)), sourceId: String(cString: sqlite3_column_text(s, 1)),
                             title: String(cString: sqlite3_column_text(s, 2)), format: String(cString: sqlite3_column_text(s, 3)),
                             file: String(cString: sqlite3_column_text(s, 4))))
        }
        return out
    }
}
