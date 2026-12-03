import Foundation
import LocalBookCore
import MLXLMCommon

/// Runs the fast-jobs course (`FastJobs`) on this Mac: a generative model (the answer model itself, or another one on
/// this Mac taking its place for the run) routes every held-out line, writes follow-ups and rewrites; the decision head
/// is trained on the seed lines with the search embedder's vectors and judged on the same held-out lines.
extension LibraryModel {
    public func runFastJobs(modelId: String, progress: (@MainActor (ModelLabProgress) -> Void)? = nil) async -> FastJobs.Result {
        let held = FastJobs.heldOut
        let total = held.count + FastJobs.followUpCases.count + FastJobs.rewriteCases.count
        var done = 0
        func report(_ line: String) { progress?(ModelLabProgress(done: done, total: total, line: line)) }
        var problems: [String] = []
        let setup = modelId == AnswerModels.chosenId ? "Answer model alone" : AnswerModels.shortName(modelId)
        let gb = Double(AnswerModels.downloaded().first { $0.id == modelId }?.bytes ?? 0) / 1_073_741_824
        func result(_ correct: Int, _ secs: Double, _ fu: Double?, _ fus: Double?, _ rw: Double?, _ rws: Double?) -> FastJobs.Result {
            FastJobs.Result(setup: setup, modelId: modelId, family: ModelLab.family(of: modelId), device: DeviceInfo.current().model,
                            bandwidth: FastJobs.bandwidth(ofChip: ChipInfo.brand), routingCorrect: correct, routingTotal: held.count, routingUnsure: 0,
                            routingSeconds: secs, followUps: fu, followUpSeconds: fus, rewrites: rw, rewriteSeconds: rws, modelGB: gb, problems: problems)
        }

        let swapped = modelId != AnswerModels.chosenId || gemma == nil
        if swapped { report("Loading \(AnswerModels.shortName(modelId))…") }
        let container: ModelContainer
        do { container = try await labContainer(for: modelId) } catch {
            problems.append("\(AnswerModels.shortName(modelId)) did not load: \(error.localizedDescription)")
            if swapped { await restoreAnswerModel() }
            return result(0, 0, nil, nil, nil, nil)
        }

        func ask(_ instructions: String, _ prompt: String, tokens: Int) async -> (String, Double) {
            let t0 = Date()
            do {
                try GPUGate.check()
                let session = ChatSession(container, instructions: instructions, generateParameters: GenerateParameters(maxTokens: tokens, temperature: 0))
                let out = try await session.respond(to: prompt)
                return (out, Date().timeIntervalSince(t0))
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
        let out = result(correct, routeSeconds / n, fuScore / f, fuSeconds / f, rwScore / r, rwSeconds / r)
        if swapped { await restoreAnswerModel() }
        return out
    }

    /// The decision head: prototypes from the seed lines, judged on the held-out lines, with the embedder's own time.
    /// Nothing is loaded: the search model is already here.
    public func runDecisionHead() async -> FastJobs.Result {
        var problems: [String] = []
        func make(_ correct: Int, _ unsure: Int, _ secs: Double) -> FastJobs.Result {
            FastJobs.Result(setup: "Decision head", modelId: "embeddinggemma-2 + prototypes", family: "EmbeddingGemma (Google) + a prototype per action",
                            device: DeviceInfo.current().model, bandwidth: FastJobs.bandwidth(ofChip: ChipInfo.brand),
                            routingCorrect: correct, routingTotal: FastJobs.heldOut.count, routingUnsure: unsure, routingSeconds: secs,
                            followUps: nil, followUpSeconds: nil, rewrites: nil, rewriteSeconds: nil, modelGB: 0, problems: problems)
        }
        guard let engine, let tokenizer else { problems.append("search model not ready"); return make(0, 0, 0) }
        func vector(_ text: String) async throws -> [Float] {
            let t = queryTemplate.replacingOccurrences(of: "{text}", with: text)
            return try await engine.embed(tokenIds: Array(TokenRepair.spaceFallback(tokenizer.encode(text: t)).prefix(EmbeddingGemma2Engine.maxTokens)))
        }
        var head = FastJobs.DecisionHead()
        do {
            for u in FastJobs.seeds { head.learn(try await vector(u.text), label: u.route) }
            var gold: [(vector: [Float], label: String)] = []
            let t0 = Date()
            for u in FastJobs.heldOut { gold.append((try await vector(u.text), u.route)) }
            let secs = Date().timeIntervalSince(t0) / Double(max(1, FastJobs.heldOut.count))
            let a = head.accuracy(gold)
            return make(a.correct, a.unsure, secs)
        } catch {
            problems.append(error.localizedDescription)
            return make(0, 0, 0)
        }
    }
}

/// The chip this Mac reports ("Apple M5 Pro"), for the lab's bandwidth ratio.
public enum ChipInfo {
    public static var brand: String {
        var size = 0
        guard sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0) == 0 else { return "" }
        return String(cString: buffer)
    }
}
