import Foundation

/// A briefing style: a short brief the model follows when it writes a Studio briefing. The built-in ones are the
/// LocalBook that came before's skills; the user's own come over in the migration and live in `skills.json`.
public struct StudioSkill: Codable, Identifiable, Sendable, Hashable {
    public var id: String
    public var name: String
    public var prompt: String
    public var description: String
    public var builtin: Bool

    public init(id: String, name: String, prompt: String, description: String = "", builtin: Bool = false) {
        self.id = id; self.name = name; self.prompt = prompt; self.description = description; self.builtin = builtin
    }
}

public enum SkillsStore {
    static var url: URL { AppFolders.base.appendingPathComponent("skills.json") }

    public static let builtins: [StudioSkill] = [
        StudioSkill(id: "summary", name: "Summary", prompt: "Provide a concise summary of the key points from the documents.", description: "Summarize the main ideas", builtin: true),
        StudioSkill(id: "deep_dive", name: "Deep Dive", prompt: "Create an in-depth analysis and exploration of the topic, covering nuances, implications, and connections between ideas.", description: "In-depth topic exploration", builtin: true),
        StudioSkill(id: "explain", name: "Explain Like I'm 5", prompt: "Explain this concept in simple terms that anyone can understand, using analogies and everyday examples.", description: "Simple explanations for complex topics", builtin: true),
        StudioSkill(id: "debate", name: "Debate", prompt: "Write a balanced debate where two voices take opposing viewpoints on the topic, presenting arguments and counterarguments.", description: "Explore multiple perspectives through debate", builtin: true),
        StudioSkill(id: "study_guide", name: "Study Guide", prompt: "Create a comprehensive study guide with key concepts, definitions, important facts, and review questions. Organize by topic with clear headings.", description: "Study materials and review questions", builtin: true),
        StudioSkill(id: "faq", name: "FAQ", prompt: "Generate a list of frequently asked questions and detailed answers based on the content. Include both basic and advanced questions.", description: "Q&A from the content", builtin: true),
        StudioSkill(id: "briefing", name: "Executive Briefing", prompt: "Create a concise executive briefing document with key findings, implications, and recommended actions. Use bullet points and clear sections.", description: "Professional briefing document", builtin: true),
        StudioSkill(id: "feynman_curriculum", name: "Feynman Learning Curriculum", prompt: "Create a multi-part learning curriculum using the Feynman Technique. Progress from novice to near-expert in 4 parts: Foundation (explain to a 12-year-old), Building Understanding (connections and examples), First Principles (why things work), and Mastery Synthesis (teach it back). Include self-assessments at each level.", description: "Novice-to-expert learning path", builtin: true),
        StudioSkill(id: "interview", name: "Interview", prompt: "Write a podcast-style interview where one host asks probing questions and the other answers as a subject matter expert, drawing on the research content.", description: "Expert Q&A interview format", builtin: true),
        StudioSkill(id: "storytelling", name: "Storytelling", prompt: "Weave the research into a compelling story with a beginning, middle, and end. Use vivid descriptions, real-world examples, and a narrative arc.", description: "Narrative-driven telling", builtin: true),
    ]

    /// The user's own skills, as saved.
    public static func custom() -> [StudioSkill] {
        guard let data = try? Data(contentsOf: url), let list = try? JSONDecoder().decode([StudioSkill].self, from: data) else { return [] }
        return list.map { var s = $0; s.builtin = false; return s }
    }

    /// Every style to offer: the user's own first, then the built-ins they have not replaced.
    public static func all() -> [StudioSkill] {
        let own = custom()
        let ids = Set(own.map(\.id))
        return own.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } + builtins.filter { !ids.contains($0.id) }
    }

    public static func skill(_ id: String) -> StudioSkill? { all().first { $0.id == id } }

    public static func save(_ skill: StudioSkill) {
        var list = custom().filter { $0.id != skill.id }
        var s = skill; s.builtin = false
        list.append(s)
        write(list)
    }

    public static func remove(_ id: String) { write(custom().filter { $0.id != id }) }

    private static func write(_ list: [StudioSkill]) {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? e.encode(list) { try? data.write(to: url, options: .atomic) }
    }
}
