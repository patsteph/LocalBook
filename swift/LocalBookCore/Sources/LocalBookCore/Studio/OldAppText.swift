import Foundation

/// Text the old app (and a paired Mac) writes, read the same way wherever it arrives: over the phone link, over
/// loopback during a move, or straight from the old folder.
public enum OldAppText {
    /// The Mac's timestamps come as "2026-10-20T12:34:56.123456" (no zone, microseconds) or with a zone; read all forms.
    /// Zone-less times are UTC, as the Mac stores them.
    public static func parseDate(_ text: String) -> Date? {
        var t = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "T")
        if let dot = t.firstIndex(of: ".") {
            var end = t.index(after: dot)
            while end < t.endIndex, t[end].isNumber { end = t.index(after: end) }
            let frac = String(t[t.index(after: dot)..<end].prefix(3))
            t = String(t[..<dot]) + "." + frac.padding(toLength: 3, withPad: "0", startingAt: 0) + t[end...]
        }
        let hasZone = t.hasSuffix("Z") || t.range(of: #"[+-]\d\d:?\d\d$"#, options: .regularExpression) != nil
        if !hasZone { t += "Z" }
        let f = ISO8601DateFormatter()
        for options: ISO8601DateFormatter.Options in [[.withInternetDateTime, .withFractionalSeconds], [.withInternetDateTime]] {
            f.formatOptions = options
            if let d = f.date(from: t) { return d }
        }
        return nil
    }

    private static func make(_ r: Remote, _ g: [String: Any]) -> StudioItem? {
        let created = r.created.flatMap(parseDate) ?? Date()
        var item = StudioItem(id: r.id, notebookId: r.notebook_id, kind: .doc, title: r.title, created: created, body: "")
        item.origin = "mac"; item.rev = r.rev
        let encoder = JSONEncoder()
        switch r.kind {
        case "doc":
            guard let text = g["content"] as? String, !text.isEmpty else { return nil }
            item.kind = .doc; item.body = text
        case "quiz":
            let qs: [StudioQuestion] = (g["questions"] as? [[String: Any]] ?? []).compactMap { q in
                guard let text = q["question"] as? String, let choices = q["choices"] as? [String], let a = q["answer"] as? Int else { return nil }
                return StudioQuestion(question: text, choices: choices, answer: a, why: q["why"] as? String)
            }
            guard !qs.isEmpty, let data = try? encoder.encode(qs) else { return nil }
            item.kind = .quiz; item.body = String(decoding: data, as: UTF8.self)
        case "visual":
            guard let svg = g["svg"] as? String, svg.contains("<svg") else { return nil }
            item.kind = .visual; item.body = svg
        case "audio":
            let duration = (g["duration"] as? Double) ?? 0
            let path = g["path"] as? String ?? ""
            let file = r.id + "." + ((path as NSString).pathExtension.isEmpty ? "wav" : (path as NSString).pathExtension)
            let script = AudioScript(file: file, duration: duration, lines: parseScript(g["script"] as? String ?? "", duration: duration))
            guard let data = try? encoder.encode(script) else { return nil }
            item.kind = .audio; item.body = String(decoding: data, as: UTF8.self)
            item.mediaFile = file; item.mediaBytes = g["bytes"] as? Int ?? r.bytes
        case "video":
            let path = g["path"] as? String ?? ""
            let file = r.id + "." + ((path as NSString).pathExtension.isEmpty ? "mp4" : (path as NSString).pathExtension)
            guard let data = try? encoder.encode(VideoInfo(file: file, duration: (g["duration"] as? Double) ?? 0)) else { return nil }
            item.kind = .video; item.body = String(decoding: data, as: UTF8.self)
            item.mediaFile = file; item.mediaBytes = g["bytes"] as? Int ?? r.bytes
        default: return nil
        }
        return item
    }

    /// "Name: words" lines become spoken lines; speakers alternate between the two hosts by first appearance.
    /// Start times are spread by length, since the Mac's audio file carries no markers.
    public static func parseScript(_ script: String, duration: Double) -> [AudioScript.Line] {
        var speakers: [String] = []
        var parsed: [(host: Int, text: String)] = []
        for raw in script.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if let colon = line.firstIndex(of: ":"), line.distance(from: line.startIndex, to: colon) <= 24 {
                let name = String(line[..<colon]).trimmingCharacters(in: CharacterSet(charactersIn: "*# ").union(.whitespaces))
                let text = String(line[line.index(after: colon)...]).trimmingCharacters(in: CharacterSet(charactersIn: "* ").union(.whitespaces))
                if !text.isEmpty {
                    if !speakers.contains(name) { speakers.append(name) }
                    parsed.append((speakers.firstIndex(of: name)! % 2, text)); continue
                }
            }
            parsed.append((parsed.last?.host ?? 0, line))
        }
        let total = max(1, parsed.reduce(0) { $0 + $1.text.count })
        var used = 0
        return parsed.map { p in
            defer { used += p.text.count }
            return AudioScript.Line(host: p.host, text: p.text, start: duration * Double(used) / Double(total))
        }
    }

}
