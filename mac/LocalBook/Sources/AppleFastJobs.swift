import FoundationModels
import LocalBookCore
import LocalBookEngines

/// The fast-jobs course run on Apple's on-device model (macOS 26 Apple Intelligence): the same held-out lines, follow-up
/// cases and rewrites as `LibraryModel.runFastJobs`, graded by the same rules, so the row is judged against the same bar.
/// Lives in the Mac app alone: FoundationModels is not built for the phone. Nothing is downloaded and nothing of ours is
/// loaded or unloaded; Apple's model runs in the system's own process beside the answer model, which is the point of the
/// set-up (Patrick, 2026-12-03): with Gemma answering, the small jobs can start the moment retrieval is done.
enum AppleFastJobs {
    static let setup = "Apple Foundation Model"

    /// Apple's published figure for the on-device model (~3B parameters at 2 bits) with its working memory, an estimate
    /// for the fit check, not a measurement: the model's memory is the system's, not the app's.
    static let estimatedGB = 1.5

    /// Why the set-up cannot run on this Mac, or nil when it can.
    @MainActor static var unavailable: String? {
        switch SystemLanguageModel.default.availability {
        case .available: return nil
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return "This Mac cannot run Apple Intelligence."
            case .appleIntelligenceNotEnabled: return "Apple Intelligence is off (System Settings › Apple Intelligence & Siri)."
            case .modelNotReady: return "Apple's model is still downloading or getting ready."
            @unknown default: return "Apple's model is not available right now."
            }
        }
    }

    @MainActor static func run(progress: @MainActor (LibraryModel.ModelLabProgress) -> Void) async -> FastJobs.Result {
        let held = FastJobs.heldOut
        let total = held.count + FastJobs.followUpCases.count + FastJobs.rewriteCases.count
        var done = 0
        var problems: [String] = []
        func report(_ line: String) { progress(LibraryModel.ModelLabProgress(done: done, total: total, line: line)) }
        func result(_ correct: Int, _ secs: Double, _ fu: Double?, _ fus: Double?, _ rw: Double?, _ rws: Double?) -> FastJobs.Result {
            FastJobs.Result(setup: setup, modelId: "com.apple.SystemLanguageModel", family: "Apple on-device (Apple) · beside the answer model",
                            device: DeviceInfo.current().model, bandwidth: FastJobs.bandwidth(ofChip: ChipInfo.brand),
                            routingCorrect: correct, routingTotal: held.count, routingUnsure: 0, routingSeconds: secs,
                            followUps: fu, followUpSeconds: fus, rewrites: rw, rewriteSeconds: rws, modelGB: estimatedGB, problems: problems)
        }
        if let why = unavailable {
            problems.append(why)
            return result(0, 0, nil, nil, nil, nil)
        }
        problems.append("memory counted as \(estimatedGB) GB, Apple's figure for the on-device model, not measured; the model lives outside the app")

        /// A fresh session per call, as the app would use it: no transcript carried over, temperature 0 for a like-for-like grade.
        func ask(_ instructions: String, _ prompt: String, tokens: Int) async -> (String, Double) {
            let t0 = Date()
            do {
                let session = LanguageModelSession(model: .default, instructions: instructions)
                let out = try await session.respond(to: prompt, options: GenerationOptions(temperature: 0, maximumResponseTokens: tokens))
                return (out.content, Date().timeIntervalSince(t0))
            } catch {
                problems.append(error.localizedDescription)
                return ("", Date().timeIntervalSince(t0))
            }
        }

        var correct = 0, routeSeconds = 0.0
        for u in held {
            if Task.isCancelled { break }
            report("Route: \(u.text)")
            let (out, s) = await ask("You name the action a person wants. One word.", FastJobs.routingPrompt(u.text), tokens: 6)
            if FastJobs.route(in: out) == u.route { correct += 1 }
            routeSeconds += s
            done += 1
        }
        var fuScore = 0.0, fuSeconds = 0.0
        for c in FastJobs.followUpCases {
            if Task.isCancelled { break }
            report("Follow-ups: \(c.question)")
            let (out, s) = await ask("You suggest follow-up questions. JSON only.", FastJobs.followUpPrompt(c), tokens: 90)
            fuScore += FastJobs.gradeFollowUps(c, reply: out).score
            fuSeconds += s
            done += 1
        }
        var rwScore = 0.0, rwSeconds = 0.0
        for c in FastJobs.rewriteCases {
            if Task.isCancelled { break }
            report("Rewrite: \(c.question)")
            let (out, s) = await ask("You rewrite search queries. Two lines, nothing else.", FastJobs.rewritePrompt(c), tokens: 60)
            rwScore += FastJobs.gradeRewrite(c, reply: out).score
            rwSeconds += s
            done += 1
        }
        if Task.isCancelled { problems.append("stopped before the end") }
        report("Done")
        let n = Double(max(1, held.count)), f = Double(max(1, FastJobs.followUpCases.count)), r = Double(max(1, FastJobs.rewriteCases.count))
        return result(correct, routeSeconds / n, fuScore / f, fuSeconds / f, rwScore / r, rwSeconds / r)
    }
}
