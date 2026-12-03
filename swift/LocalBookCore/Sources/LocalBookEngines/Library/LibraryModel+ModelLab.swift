import Foundation
import LocalBookCore
import MLX
import MLXLMCommon

/// Runs the model lab (`ModelLab`) on this Mac: the candidate takes the answer model's place for the length of the
/// run (two 4 GB models do not fit side by side), goes through the speed test, the probes and the notebook questions,
/// and the chosen model is loaded back when the course is over. Nothing is downloaded here: a candidate must already
/// be on the Mac (Settings › Models › Locker), and which model answers is not changed.
extension LibraryModel {
    public struct ModelLabProgress: Sendable {
        public var done: Int
        public var total: Int
        public var line: String
        public init(done: Int, total: Int, line: String) { self.done = done; self.total = total; self.line = line }
    }

    /// `fixture` may be nil: the probes and the speed test still run, and the answers category is left out.
    public func runModelLab(modelId: String, fixture: ResearchBench.Fixture?, notebook: String?,
                            progress: (@MainActor (ModelLabProgress) -> Void)? = nil) async -> ModelLab.Run {
        let started = Date()
        var problems: [String] = []
        let questions = (fixture != nil && notebook != nil) ? fixture!.questions : []
        let total = 1 + ModelLab.probes.count + questions.count
        var done = 0
        func report(_ line: String) { progress?(ModelLabProgress(done: done, total: total, line: line)) }

        // 1. The candidate takes the answer model's place.
        let swapped = modelId != AnswerModels.chosenId || gemma == nil
        if swapped {
            report("Loading \(AnswerModels.shortName(modelId))…")
            stopAnswer()
            gemma = nil
            Memory.clearCache()
            do {
                Memory.cacheLimit = 64 * 1024 * 1024
                let plain = try await AnswerModels.loadContainer(id: modelId)
                if useStoppablePrefill { gemma = await StoppableLM.wrap(plain) } else { gemma = plain }
            } catch {
                problems.append("\(AnswerModels.shortName(modelId)) did not load: \(error.localizedDescription)")
                let run = ModelLab.Run(modelId: modelId, model: AnswerModels.shortName(modelId), family: ModelLab.family(of: modelId),
                                       device: DeviceInfo.current().model, notebookTitle: notebook.map { notebookTitle($0) } ?? "none",
                                       answers: [], probes: [], speed: nil, problems: problems, durationSeconds: Date().timeIntervalSince(started))
                await restoreAnswerModel()
                return run
            }
        }
        guard let container = gemma else {
            return ModelLab.Run(modelId: modelId, model: AnswerModels.shortName(modelId), family: ModelLab.family(of: modelId),
                                device: DeviceInfo.current().model, notebookTitle: notebook.map { notebookTitle($0) } ?? "none",
                                answers: [], probes: [], speed: nil, problems: ["no answer model is loaded"], durationSeconds: Date().timeIntervalSince(started))
        }

        // 2. Speed.
        var speed: ModelLab.Speed?
        if !Task.isCancelled {
            report("Speed test")
            do {
                let r = try await AnswerBench.run(container, model: AnswerModels.shortName(modelId))
                speed = ModelLab.Speed(firstWordSeconds: r.firstWordSeconds, tokensPerSecond: r.tokensPerSecond,
                                       promptTokensPerSecond: r.promptTokensPerSecond, peakFootprintMB: r.peakFootprintMB)
            } catch { problems.append("speed test: \(error.localizedDescription)") }
        }
        done += 1

        // 3. The probes: a plain chat turn each, graded by rule.
        var probeResults: [ModelLab.ProbeResult] = []
        for probe in ModelLab.probes {
            if Task.isCancelled { break }
            report("Probe: \(probe.id)")
            let t0 = Date()
            var output = ""
            do {
                try GPUGate.check()
                let session = ChatSession(container, instructions: probe.instructions, generateParameters: GenerateParameters(maxTokens: probe.maxTokens, temperature: 0))
                output = try await session.respond(to: probe.prompt)
            } catch { problems.append("probe \(probe.id): \(error.localizedDescription)") }
            probeResults.append(.init(probeId: probe.id, category: probe.category, output: output,
                                      grade: ModelLab.grade(probe, output: output), seconds: Date().timeIntervalSince(t0)))
            done += 1
        }

        // 4. The notebook questions through the real answer path, scored as the research bench scores them.
        var answers: [ModelLab.AnswerResult] = []
        if let notebook {
            for q in questions {
                if Task.isCancelled { break }
                report("Answer: \(q.question)")
                do {
                    let a = try await localAnswer(question: q.question, notebook: notebook)
                    answers.append(.init(question: q, answer: a.answer, sources: Self.sourceNames(a.sources),
                                         score: ResearchBench.score(q, answer: a.answer, passages: a.sources.map(\.text), seconds: a.seconds)))
                } catch {
                    problems.append("answer failed: \(error.localizedDescription)")
                    answers.append(.init(question: q, answer: "", sources: [], score: ResearchBench.score(q, answer: "", passages: [], seconds: 0)))
                }
                done += 1
            }
        }
        if Task.isCancelled { problems.append("stopped before the end") }
        report("Done")

        let run = ModelLab.Run(modelId: modelId, model: AnswerModels.shortName(modelId), family: ModelLab.family(of: modelId),
                               device: DeviceInfo.current().model, notebookTitle: notebook.map { notebookTitle($0) } ?? "none",
                               answers: answers, probes: probeResults, speed: speed, problems: problems,
                               durationSeconds: Date().timeIntervalSince(started))

        // 5. The chosen model answers again.
        if swapped { await restoreAnswerModel() }
        return run
    }

    /// Drops whatever is loaded and loads the chosen model again.
    private func restoreAnswerModel() async {
        gemma = nil
        Memory.clearCache()
        await reloadAnswerModel()
    }

    private static func sourceNames(_ hits: [LibraryHit]) -> [String] {
        var out: [String] = []
        for h in hits where !out.contains(h.filename) { out.append(h.filename) }
        return out
    }
}
