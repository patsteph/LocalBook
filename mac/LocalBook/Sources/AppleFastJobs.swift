import Foundation
import FoundationModels
import LocalBookCore
import LocalBookEngines
import MLXLMCommon

/// The fast-jobs course run on Apple's on-device model (macOS 26 Apple Intelligence): the same held-out lines, follow-up
/// cases and rewrites as `LibraryModel.runFastJobs`, graded by the same rules, so the row is judged against the same bar.
/// Lives in the Mac app alone: FoundationModels is not built for the phone. Nothing is downloaded and nothing of ours is
/// loaded or unloaded; Apple's model runs in the system's own process beside the answer model, which is the point of the
/// set-up (Patrick, 2026-12-03): with Gemma answering, the small jobs can start the moment retrieval is done.
enum AppleFastJobs {
    static let setup = "Apple Foundation Model"
    /// Stands in for a Hugging Face id in the lab's pickers and runs; nothing is ever downloaded under it.
    static let modelId = "com.apple.SystemLanguageModel"
    static let family = "Apple on-device (Apple)"
    /// Apple's on-device model takes 4,096 tokens in all; the passages are trimmed to leave room for the answer.
    static let contextTokens = 4_096
    static let charsPerToken = 3.5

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
            case .modelNotReady: return "Apple's model is still downloading or getting ready: macOS fetches it after Apple Intelligence is switched on, with the Mac on power and Wi-Fi (System Settings › Apple Intelligence & Siri shows the progress). Come back once it is done; nothing in LocalBook can hurry it."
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

    // MARK: the model-lab course on Apple's model (Patrick, 2026-12-03: can it be the System 1 that answers the easy ones?)

    /// The same course `LibraryModel.runModelLab` gives a candidate, with Apple's model generating: the probes as plain
    /// turns, and every notebook question through the app's own retrieval and prompt (the notebook boundary, numbered
    /// passages, citations), scored as the research bench scores Gemma. The answer model stays loaded; nothing swaps.
    @MainActor static func runCourse(library: LibraryModel, fixture: ResearchBench.Fixture?, notebook: String?,
                                     progress: @MainActor (LibraryModel.ModelLabProgress) -> Void) async -> ModelLab.Run {
        let started = Date()
        var problems: [String] = []
        let questions = (fixture != nil && notebook != nil) ? fixture!.questions : []
        let total = 1 + ModelLab.probes.count + questions.count
        var done = 0
        func report(_ line: String) { progress(LibraryModel.ModelLabProgress(done: done, total: total, line: line)) }
        func run(_ answers: [ModelLab.AnswerResult], _ probes: [ModelLab.ProbeResult], _ speed: ModelLab.Speed?) -> ModelLab.Run {
            ModelLab.Run(modelId: modelId, model: setup, family: family, device: DeviceInfo.current().model,
                         notebookTitle: notebook.map { library.notebookTitle($0) } ?? "none",
                         answers: answers, probes: probes, speed: speed, problems: problems, durationSeconds: Date().timeIntervalSince(started))
        }
        if let why = unavailable { problems.append(why); return run([], [], nil) }

        /// One turn, with the time to the first word and an estimate of words per second from the stream.
        func turn(_ instructions: String, _ prompt: String, tokens: Int) async throws -> (text: String, firstWord: Double?, seconds: Double) {
            let t0 = Date()
            let session = LanguageModelSession(model: .default, instructions: instructions)
            var text = "", first: Double?
            for try await snapshot in session.streamResponse(to: prompt, options: GenerationOptions(temperature: 0, maximumResponseTokens: tokens)) {
                if first == nil { first = Date().timeIntervalSince(t0) }
                text = snapshot.content
            }
            return (text, first, Date().timeIntervalSince(t0))
        }

        // 1. Speed: the bench's shape (a long prompt, a 160-token answer), timed the same way; memory is the system's, not ours.
        var speed: ModelLab.Speed?
        if !Task.isCancelled {
            report("Speed test")
            let filler = Array(repeating: "The harbour master logs every arrival, the tide, the wind and the cargo, and files the sheet at dusk.", count: 40).joined(separator: " ")
            do {
                let r = try await turn("You answer in plain prose.", "Notes:\n\(filler)\n\nIn about 150 words, describe a day at this harbour.", tokens: 160)
                let words = Double(r.text.split(whereSeparator: \.isWhitespace).count)
                let decode = max(0.001, r.seconds - (r.firstWord ?? 0))
                speed = ModelLab.Speed(firstWordSeconds: r.firstWord ?? r.seconds, tokensPerSecond: words * 1.3 / decode,
                                       promptTokensPerSecond: Double(filler.count) / charsPerToken / max(0.001, r.firstWord ?? r.seconds), peakFootprintMB: 0)
                problems.append("speed: tokens per second estimated from words (Apple's model reports no token counts); memory 0 MB because the model lives outside the app")
            } catch { problems.append("speed test: \(error.localizedDescription)") }
        }
        done += 1

        // 2. The probes.
        var probeResults: [ModelLab.ProbeResult] = []
        for probe in ModelLab.probes {
            if Task.isCancelled { break }
            report("Probe: \(probe.id)")
            let t0 = Date()
            var output = ""
            do { output = try await turn(probe.instructions, probe.prompt, tokens: probe.maxTokens).text }
            catch { problems.append("probe \(probe.id): \(error.localizedDescription)") }
            probeResults.append(.init(probeId: probe.id, category: probe.category, output: output,
                                      grade: ModelLab.grade(probe, output: output), seconds: Date().timeIntervalSince(t0)))
            done += 1
        }

        // 3. The notebook questions: the app's retrieval and prompt, Apple's model answering, trimmed to its window.
        var answers: [ModelLab.AnswerResult] = []
        var trimmed = 0, dropped = 0, answerSeconds = 0.0
        if let notebook {
            let personal = await library.personal(for: notebook)
            for q in questions {
                if Task.isCancelled { break }
                report("Answer: \(q.question)")
                let t0 = Date()
                do {
                    let retrieval = try await library.retrieve(question: q.question, notebook: notebook)
                    if retrieval.nothingRelevant || retrieval.hits.isEmpty {
                        let text = AnswerBoundary.noAnswer(notebook: library.notebookTitle(notebook))
                        answers.append(.init(question: q, answer: text, sources: [], score: ResearchBench.score(q, answer: text, passages: [], seconds: Date().timeIntervalSince(t0))))
                    } else {
                        var hits = await library.withMeetingContext(retrieval.hits)
                        let all = hits.count
                        let budget = Int(Double(contextTokens - 450) * charsPerToken)
                        var text = "", cutOff = false
                        while true {
                            let setup = library.generationSetup(question: q.question, hits: hits, personal: personal, withEntityContext: true, notebookTitle: library.notebookTitle(notebook))
                            if setup.instructions.count + setup.prompt.count > budget, hits.count > 1 { hits.removeLast(); continue }
                            do {
                                let r = try await turn(setup.instructions, setup.prompt, tokens: min(400, setup.params.maxTokens ?? 400))
                                text = setup.clean(r.text, false); cutOff = false
                                break
                            } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
                                if hits.count > 1 { hits.removeLast(); continue }
                                problems.append("\(q.question): one passage alone overflows Apple's window"); cutOff = true
                                break
                            }
                        }
                        if hits.count < all { trimmed += 1; dropped += all - hits.count }
                        if cutOff { text = "" }
                        let secs = Date().timeIntervalSince(t0)
                        answerSeconds += secs
                        let refused = AnswerBoundary.isRefusal(text)
                        answers.append(.init(question: q, answer: refused ? AnswerBoundary.noAnswer(notebook: library.notebookTitle(notebook)) : text,
                                             sources: refused ? [] : Array(Set(hits.map(\.filename))).sorted(),
                                             score: ResearchBench.score(q, answer: text, passages: hits.map(\.text), seconds: secs)))
                    }
                } catch {
                    problems.append("answer failed: \(error.localizedDescription)")
                    answers.append(.init(question: q, answer: "", sources: [], score: ResearchBench.score(q, answer: "", passages: [], seconds: 0)))
                }
                done += 1
            }
            if trimmed > 0 { problems.append("\(trimmed) of \(questions.count) questions had passages dropped to fit Apple's \(contextTokens)-token window (\(dropped) passages in all); Gemma saw them all") }
            if !answers.isEmpty, let b = FastJobs.bandwidth(ofChip: ChipInfo.brand) {
                let here = answerSeconds / Double(answers.count)
                let m2 = FastJobs.project(seconds: here, measuredBandwidth: b, onto: FastJobs.profiles[0])
                problems.append("a notebook answer took \(String(format: "%.1f", here)) s here; about \(String(format: "%.1f", m2)) s projected onto \(FastJobs.profiles[0].name) by bandwidth, a projection, not a measurement")
            }
        }
        if Task.isCancelled { problems.append("stopped before the end") }
        report("Done")
        return run(answers, probeResults, speed)
    }
}
