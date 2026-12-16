import Foundation
import LocalBookCore

/// Brings what the Mac has made in Studio onto this phone's shelf. Diff-only: it lists the Mac's items (a few bytes
/// each), fetches the text of only the ones it lacks or whose revision changed, and removes ones the Mac deleted.
/// Audio and video files are large, so they download when you ask, not before.
public enum StudioPull {
    private struct Remote: Decodable {
        let kind: String, id: String, notebook_id: String, title: String
        let created: String?, rev: String?, bytes: Int?
    }
    private struct Listing: Decodable { let items: [Remote] }

    /// Why the last pull brought nothing, in words a pane can show; nil after a pull that reached the Mac.
    @MainActor public private(set) static var lastProblem: String?

    /// Returns true when the Mac answered (even if nothing changed).
    @discardableResult
    public static func pull() async -> Bool {
        guard let mac = MacLink.paired else {
            await MainActor.run { lastProblem = "Not paired with a Mac." }
            return false
        }
        return await pull(call: { path, body in try await MacLink.signedCall(mac, path: path, body: body, timeout: 90) }, root: "/phone/library/studio")
    }

    /// The same pull from any origin: the paired Mac's link, or the old app on this Mac being moved over.
    @discardableResult
    public static func pull(call mac: @escaping LibraryCall, root: String) async -> Bool {
        func post(_ path: String, _ json: [String: Any]) async throws -> Data {
            try await mac("\(root)/\(path)", try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]))
        }
        do {
            let data = try await post("list", [:])
            let remote = try JSONDecoder().decode(Listing.self, from: data).items
            let local = Dictionary(uniqueKeysWithValues: StudioStore.all(notebook: nil).map { ($0.id, $0) })
            let hidden = StudioSync.read(StudioSync.hiddenURL)
            let deleting = StudioSync.read(StudioSync.deleteQueueURL)
            let remoteIds = Set(remote.map(\.id))

            // Mac items the Mac no longer has.
            for (id, item) in local where item.origin == "mac" && !remoteIds.contains(id) { StudioStore.delete(item) }

            // New or changed on the Mac.
            let wanted = remote.filter { r in
                if hidden.contains(r.id) || deleting.contains(r.id) { return false }
                guard let have = local[r.id] else { return true }
                guard have.origin == "mac" else { return false }
                if have.rev != r.rev { return true }
                // Earlier versions kept the wrong date; refetch once so the real one lands.
                if let real = r.created.flatMap(parseDate), abs(real.timeIntervalSince(have.created)) > 60 { return true }
                return false
            }
            for start in stride(from: 0, to: wanted.count, by: 20) {
                let batch = Array(wanted[start..<min(wanted.count, start + 20)])
                let ask = batch.map { ["kind": $0.kind, "id": $0.id] }
                let reply = try await post("get", ["items": ask])
                guard let got = (try JSONSerialization.jsonObject(with: reply) as? [String: Any])?["items"] as? [[String: Any]] else { continue }
                let byId = Dictionary(uniqueKeysWithValues: got.compactMap { g in (g["id"] as? String).map { ($0, g) } })
                for r in batch {
                    guard let g = byId[r.id], var item = make(r, g) else { continue }
                    if let old = local[r.id], old.mediaFile != nil, item.mediaFile == old.mediaFile { item.mediaBytes = old.mediaBytes }
                    StudioStore.save(item)
                }
            }
            SoakTrace.log("studio pull: \(remote.count) on the Mac, \(wanted.count) fetched")
            await MainActor.run { lastProblem = nil }
            return true
        } catch {
            SoakTrace.log("studio pull failed: \(error.localizedDescription)")
            await MainActor.run { lastProblem = error.localizedDescription }
            return false
        }
    }

    /// The Mac's timestamps in any of their forms (see `OldAppText`).
    public static func parseDate(_ text: String) -> Date? { OldAppText.parseDate(text) }

    /// "Name: words" lines as spoken lines (see `OldAppText`).
    public static func parseScript(_ script: String, duration: Double) -> [AudioScript.Line] { OldAppText.parseScript(script, duration: duration) }

    /// Downloads a Mac item's audio or video file. `progress` is 0…1. Throws if the Mac can't be reached.
    public static func download(_ item: StudioItem, progress: @escaping @MainActor (Double) -> Void) async throws {
        guard let mac = MacLink.paired, let media = item.mediaFile else { throw URLError(.cannotConnectToHost) }
        let kind = item.kind == .video ? "video" : "audio"
        let url = StudioStore.audioURL(media)
        let part = url.appendingPathExtension("part")
        try? FileManager.default.removeItem(at: part)
        FileManager.default.createFile(atPath: part.path, contents: nil)
        let handle = try FileHandle(forWritingTo: part)
        defer { try? handle.close() }
        var offset = 0, total = Int.max
        while offset < total {
            let reply = try await MacLink.signedCall(mac, path: "/phone/library/studio/file",
                                                     json: ["kind": kind, "id": item.id, "offset": offset], timeout: 120)
            guard let r = try JSONSerialization.jsonObject(with: reply) as? [String: Any],
                  let b64 = r["data"] as? String, let chunk = Data(base64Encoded: b64), !chunk.isEmpty else { throw URLError(.cannotParseResponse) }
            total = r["total"] as? Int ?? offset + chunk.count
            try handle.write(contentsOf: chunk)
            offset += chunk.count
            await progress(min(1, Double(offset) / Double(max(1, total))))
        }
        try? FileManager.default.removeItem(at: url)
        try FileManager.default.moveItem(at: part, to: url)
    }
}
