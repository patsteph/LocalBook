import Foundation
import LocalBookCore
import MLXLMCommon

/// One prompt, one reply, from the loaded answer model, for the agents. Cancelled by the GPU guard when the screen
/// locks, like every other generation in the app.
enum AgentText {
    /// `onText` sees the whole text so far after each chunk, on the main actor, so a pane can show it forming.
    static func generate(_ gemma: ModelContainer, instructions: String, prompt: String, tokens: Int, temperature: Float = 0.3, label: String = "agent", onText: (@MainActor (String) -> Void)? = nil) async -> String? {
        let session = ChatSession(gemma, instructions: instructions, generateParameters: GenerateParameters(maxTokens: tokens, temperature: temperature))
        let box = Box()
        let work = Task { @MainActor in
            for try await item in session.streamDetails(to: prompt) { if case .chunk(let s) = item { box.append(s); onText?(box.text) } }
        }
        let observer = GPUGuard.protect(work, label: label)
        do { try await work.value } catch {}
        NotificationCenter.default.removeObserver(observer)
        let text = box.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return work.isCancelled || text.isEmpty ? nil : text
    }

    /// The loaded model, or a load if the app has not loaded it yet.
    @MainActor static func model(_ library: LibraryModel) async -> ModelContainer? {
        if let g = library.gemma { return g }
        return try? await AnswerModels.loadContainer()
    }

    private final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var buffer = ""
        func append(_ s: String) { lock.lock(); buffer += s; lock.unlock() }
        var text: String { lock.lock(); defer { lock.unlock() }; return buffer }
    }

    /// A plain GET with the app's User-Agent and a short timeout.
    static func fetch(_ url: URL, accept: String = "application/rss+xml, application/atom+xml, application/xml, text/xml;q=0.9, text/html;q=0.8, */*;q=0.5", timeout: TimeInterval = 20) async throws -> (Data, String?) {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue(WebExtract.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(accept, forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw LabError.model(http.statusCode == 429 ? "\(url.host() ?? "the site") is busy (too many requests); try again later"
                                 : "\(url.host() ?? "the site") answered \(http.statusCode) \(HTTPURLResponse.localizedString(forStatusCode: http.statusCode))")
        }
        return (data, (response as? HTTPURLResponse)?.mimeType)
    }
}

/// The agents the app runs, one of each, shared by the panes, the Ask field and the local API.
@MainActor
public enum Agents {
    /// Whether the clocks run on this Mac (see `SyncRole`): true on the Mac that holds the library, false on a Mac
    /// paired with it unless its owner turns the schedules on there too. The Now buttons ignore this.
    @MainActor public static var schedulesRunHere = true
    public static let collector = CollectorEngine()
    public static let curator = CuratorEngine()
    public static let research = ResearchEngine()
    public static let correspondent = CorrespondentEngine()
    public static let people = PeopleEngine()
    /// The Canvas's away-time pass: connections while the Mac is quiet, one web lookup while its owner is away.
    public static let canvasIdle = CanvasIdleEngine()
}
