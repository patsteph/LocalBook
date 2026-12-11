import Foundation
import SQLite3

/// Brings the learning journey and the canvases over from the old app's `localbook.db`: its `exploration_queries`
/// (every question asked, with the sources the answer used) become `JourneyStore` turns, and its `canvas_nodes`,
/// `canvas_edges`, `canvas_viewport`, `canvas_topics` and `canvas_recall` become a `CanvasLayout` per notebook. The
/// file is opened read-only without touching its journal, so the old app may be running or closed. Nothing here is
/// written twice: a turn already on the journey (by id) is skipped, and a notebook that already has a map keeps it.
public enum OldCanvasImport {
    public struct Brought: Sendable, Equatable { public var turns = 0; public var canvases = 0; public var notebooks = 0 }

    /// Reads the old database and writes what this app does not have yet. `notebooks` limits the move; nil moves all.
    @discardableResult
    public static func bring(from db: URL, notebooks only: Set<String>? = nil) -> Brought {
        var out = Brought()
        let read = read(db: db)
        var touched = Set<String>()
        for (notebook, turns) in read.journey where only?.contains(notebook) ?? true {
            let have = Set(JourneyStore.turns(notebook: notebook).map(\.id))
            let missing = turns.filter { !have.contains($0.id) }.sorted { $0.timestamp < $1.timestamp }
            guard !missing.isEmpty else { continue }
            for t in missing { JourneyStore.append(t) }
            out.turns += missing.count; touched.insert(notebook)
        }
        for (notebook, layout) in read.layouts where only?.contains(notebook) ?? true {
            guard CanvasStore.load(notebook: notebook).nodes.isEmpty, !layout.nodes.isEmpty else { continue }
            CanvasStore.save(layout, notebook: notebook)
            out.canvases += 1; touched.insert(notebook)
        }
        out.notebooks = touched.count
        return out
    }

    public struct Read: Sendable { public var journey: [String: [JourneyTurn]] = [:]; public var layouts: [String: CanvasLayout] = [:] }

    /// Everything the old database holds for the journey and the canvases, by notebook.
    public static func read(db url: URL) -> Read {
        var out = Read()
        var db: OpaquePointer?
        let uri = "file:\(url.path(percentEncoded: true))?mode=ro&immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK, let db else { return out }
        defer { sqlite3_close(db) }

        for r in rows(db, "SELECT id, notebook_id, query, topics, sources_used, confidence, answer_preview, timestamp FROM exploration_queries ORDER BY timestamp") {
            guard let id = r["id"] as? String, let nb = r["notebook_id"] as? String, let q = r["query"] as? String, !q.isEmpty else { continue }
            var t = JourneyTurn(id: id, notebookId: nb, question: q, answer: r["answer_preview"] as? String ?? "",
                                sourcesUsed: strings(r["sources_used"]), filenames: strings(r["topics"]),
                                timestamp: date(r["timestamp"]) ?? Date(), origin: "ask")
            if let c = r["confidence"] as? Double, c > 0 { t.confidence = c }
            out.journey[nb, default: []].append(t)
        }

        var nodes: [String: [[String: Any]]] = [:]
        for r in rows(db, "SELECT id, notebook_id, x, y, kind, ref_type, ref_id, snapshot_json, title, z, width, height, topic_id, parent_id, intent, created_at, updated_at FROM canvas_nodes") {
            guard let nb = r["notebook_id"] as? String else { continue }
            var n = r
            if let s = r["snapshot_json"] as? String, let obj = try? JSONSerialization.jsonObject(with: Data(s.utf8)) { n["snapshot"] = obj }
            n["snapshot_json"] = nil; n["notebook_id"] = nil
            nodes[nb, default: []].append(n)
        }
        var edges: [String: [[String: Any]]] = [:]
        for r in rows(db, "SELECT id, notebook_id, source, target, state, label, meta_json, created_at FROM canvas_edges") {
            guard let nb = r["notebook_id"] as? String else { continue }
            var e = r
            if let s = r["meta_json"] as? String, let obj = try? JSONSerialization.jsonObject(with: Data(s.utf8)) { e["meta"] = obj }
            e["meta_json"] = nil; e["notebook_id"] = nil
            edges[nb, default: []].append(e)
        }
        var viewports: [String: [String: Any]] = [:]
        for r in rows(db, "SELECT notebook_id, x, y, zoom FROM canvas_viewport") {
            guard let nb = r["notebook_id"] as? String else { continue }
            viewports[nb] = ["x": r["x"] ?? 0, "y": r["y"] ?? 0, "zoom": r["zoom"] ?? 1]
        }
        var topics: [String: [[String: Any]]] = [:]
        for r in rows(db, "SELECT id, notebook_id, title, synthesis, centroid_json, member_count, created_at FROM canvas_topics") {
            guard let nb = r["notebook_id"] as? String, let id = r["id"] as? String else { continue }
            let centroid = (r["centroid_json"] as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [Double] } ?? []
            topics[nb, default: []].append(["id": id, "title": r["title"] ?? "", "summary": r["synthesis"] ?? "", "centroid": centroid,
                                            "members": r["member_count"] ?? 0, "created_at": r["created_at"] ?? ""])
        }
        var recall: [String: [String: Any]] = [:]
        for r in rows(db, "SELECT notebook_id, node_id, interval_days, ease, reps, next_due FROM canvas_recall") {
            guard let nb = r["notebook_id"] as? String, let node = r["node_id"] as? String else { continue }
            let due = Date(timeIntervalSince1970: (r["next_due"] as? Double) ?? 0)
            recall[nb, default: [:]][node] = ["interval": Int((r["interval_days"] as? Double ?? 0).rounded()), "ease": r["ease"] ?? 2.5,
                                             "repetitions": r["reps"] ?? 0, "next_due": ISO8601DateFormatter().string(from: due), "reviews": r["reps"] ?? 0]
        }
        for nb in Set(nodes.keys).union(edges.keys) {
            let body: [String: Any] = ["nodes": nodes[nb] ?? [], "edges": edges[nb] ?? [], "viewport": viewports[nb] ?? ["x": 0, "y": 0, "zoom": 1],
                                       "topics": topics[nb] ?? [], "recall": recall[nb] ?? [:]]
            if let data = try? JSONSerialization.data(withJSONObject: body), let layout = CanvasStore.decode(data) { out.layouts[nb] = layout }
        }
        return out
    }

    // MARK: helpers

    static func rows(_ db: OpaquePointer, _ sql: String) -> [[String: Any]] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }
        let count = Int(sqlite3_column_count(stmt))
        let names = (0..<count).map { String(cString: sqlite3_column_name(stmt, Int32($0))) }
        var out: [[String: Any]] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            var row: [String: Any] = [:]
            for i in 0..<count {
                switch sqlite3_column_type(stmt, Int32(i)) {
                case SQLITE_INTEGER: row[names[i]] = Int(sqlite3_column_int64(stmt, Int32(i)))
                case SQLITE_FLOAT: row[names[i]] = sqlite3_column_double(stmt, Int32(i))
                case SQLITE_TEXT: if let c = sqlite3_column_text(stmt, Int32(i)) { row[names[i]] = String(cString: c) }
                default: break
                }
            }
            out.append(row)
        }
        return out
    }

    static func strings(_ v: Any?) -> [String] {
        guard let s = v as? String, let obj = try? JSONSerialization.jsonObject(with: Data(s.utf8)) else { return [] }
        if let a = obj as? [String] { return a }
        if let a = obj as? [[String: Any]] { return a.compactMap { ($0["source_id"] ?? $0["id"] ?? $0["name"]) as? String } }
        return []
    }

    static func date(_ v: Any?) -> Date? {
        guard let s = v as? String else { return nil }
        if let d = CanvasPresentation.date(s) { return d }
        // Python's `datetime.now().isoformat()` has no zone: read it as local time.
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = .current
        for fmt in ["yyyy-MM-dd'T'HH:mm:ss.SSSSSS", "yyyy-MM-dd'T'HH:mm:ss"] { f.dateFormat = fmt; if let d = f.date(from: s) { return d } }
        return nil
    }
}
