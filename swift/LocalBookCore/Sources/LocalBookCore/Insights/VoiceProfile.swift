import Foundation

/// The user's own voice, as the LocalBook that came before described it from their writing samples (vocabulary,
/// habits, how they structure thoughts, formality, recurring interests). The writing assistant's "My voice" style
/// writes from it. Comes over in the migration; one file next to the library.
public struct VoiceProfile: Codable, Sendable, Equatable {
    public var vocabulary = ""
    public var styleMarkers = ""
    public var thinkingFramework = ""
    public var formality = ""
    public var interests: [String] = []
    public var sampleCount = 0
    public var rebuilt: Date?
    /// "old-app" when it came over in the migration.
    public var origin: String?

    public init() {}

    public var isEmpty: Bool { vocabulary.isEmpty && styleMarkers.isEmpty && thinkingFramework.isEmpty && formality.isEmpty }

    /// The style line for the writing prompt.
    public var direction: String {
        var parts = ["Style: the user's own voice, matched closely."]
        if !vocabulary.isEmpty { parts.append("Vocabulary: \(vocabulary).") }
        if !styleMarkers.isEmpty { parts.append("Habits: \(styleMarkers).") }
        if !thinkingFramework.isEmpty { parts.append("Structure: \(thinkingFramework).") }
        if !formality.isEmpty { parts.append("Formality: \(formality).") }
        return parts.joined(separator: " ")
    }

    /// From the old app's `profile_json` (keys vocabulary, style_markers, thinking_framework, formality, interests).
    public init?(old json: [String: Any], samples: Int, rebuilt: Date?) {
        func s(_ k: String) -> String { ((json[k] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        vocabulary = s("vocabulary"); styleMarkers = s("style_markers"); thinkingFramework = s("thinking_framework"); formality = s("formality")
        interests = (json["interests"] as? [String] ?? []).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        sampleCount = samples; self.rebuilt = rebuilt; origin = "old-app"
        if isEmpty { return nil }
    }
}

public enum VoiceProfileStore {
    static var url: URL { AppFolders.base.appendingPathComponent("voice-profile.json") }

    public static func load() -> VoiceProfile? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        guard let p = try? d.decode(VoiceProfile.self, from: data), !p.isEmpty else { return nil }
        return p
    }

    public static func save(_ p: VoiceProfile) {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? e.encode(p) { try? data.write(to: url, options: .atomic) }
    }

    public static func remove() { try? FileManager.default.removeItem(at: url) }
}
