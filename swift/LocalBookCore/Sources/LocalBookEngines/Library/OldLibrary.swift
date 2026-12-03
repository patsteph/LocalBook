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
