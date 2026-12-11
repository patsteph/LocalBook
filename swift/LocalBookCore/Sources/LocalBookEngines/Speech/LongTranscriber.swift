import AVFoundation
import FluidAudio
import Foundation
import LocalBookCore
import Speech

/// Words from a recording of any length, on this phone, with the time each was said.
/// Uses Apple's SpeechAnalyzer (iOS 26+), which is built for long recordings such as meetings and lectures.
/// The older SFSpeechRecognizer drops most of a long recording; a 10 minute call came back as its last few sentences.
public enum LongTranscriber {
    public struct Word: Sendable { public var start: Double; public var end: Double; public var text: String }

    /// Set from anywhere to end a transcription early.
    public final class Stopper: @unchecked Sendable {
        public init() {}
        private let lock = NSLock()
        private var stopped = false
        public func stop() { lock.lock(); stopped = true; lock.unlock() }
        public var isStopped: Bool { lock.lock(); defer { lock.unlock() }; return stopped }
    }

    public struct Failure: Error, LocalizedError {
        public let text: String
        public init(text: String) { self.text = text }
        public var errorDescription: String? { text }
    }

    /// `progress` gets 0…1 as words arrive. `step` gets a short note when the speech model must be downloaded first.
    public static func transcribe(_ url: URL, total: Double, stopper: Stopper,
                           step: @escaping @Sendable (String) -> Void,
                           progress: @escaping @Sendable (Double) -> Void) async throws -> [Word] {
        // Apple's model when the system has it; otherwise Parakeet, the app's own model (the old app's transcriber),
        // so a meeting never waits on a system download that may not come (seen on a macOS beta, 2026-12-04).
        if let transcriber = await SpeechModel.transcriber(), await SpeechModel.isInstalled(for: transcriber) {
            SoakTrace.log("transcribe: Apple's model, \(Int(total)) s")
            return try await apple(transcriber, url, total: total, stopper: stopper, step: step, progress: progress)
        }
        SoakTrace.log("transcribe: Apple's model not on this device; Parakeet, \(Int(total)) s")
        return try await ParakeetTranscriber.transcribe(url, total: total, stopper: stopper, step: step, progress: progress)
    }

    private static func apple(_ transcriber: SpeechTranscriber, _ url: URL, total: Double, stopper: Stopper,
                              step: @escaping @Sendable (String) -> Void,
                              progress: @escaping @Sendable (Double) -> Void) async throws -> [Word] {
        step("Writing down the words…")

        // Results arrive while the file is being read; collect them as they come.
        let collector = Task { () -> [Word] in
            var words: [Word] = []
            for try await result in transcriber.results {
                for run in result.text.runs {
                    let piece = String(result.text[run.range].characters)
                    if let range = run.audioTimeRange {
                        let start = range.start.seconds, end = range.end.seconds
                        words.append(Word(start: start, end: end.isFinite ? end : start, text: piece))
                        progress(min(1, end / max(1, total)))
                    } else if !words.isEmpty {
                        words[words.count - 1].text += piece          // spacing or punctuation belongs to the word before it
                    }
                }
            }
            return words
        }

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let watcher = Task {                                             // honours Stop within a second
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if stopper.isStopped { await analyzer.cancelAndFinishNow(); return }
            }
        }
        defer { watcher.cancel() }
        do {
            let file = try AVAudioFile(forReading: url)
            if let last = try await analyzer.analyzeSequence(from: file) {
                try await analyzer.finalizeAndFinish(through: last)
            } else {
                await analyzer.cancelAndFinishNow()
            }
        } catch {
            collector.cancel()
            if stopper.isStopped { throw Failure(text: "Stopped. The recording is still on \(SpeechModel.deviceName).") }
            throw error
        }
        let words = (try? await collector.value) ?? []
        if stopper.isStopped { throw Failure(text: "Stopped. The recording is still on \(SpeechModel.deviceName).") }
        SoakTrace.log("transcribe: \(words.count) words, last at \(Int(words.last?.end ?? 0)) s")
        return words
    }

    /// Joins two pieces of speech with a space only where one is needed.
    public static func join(_ a: String, _ b: String) -> String {
        guard let l = a.last, let f = b.first else { return a + b }
        if l.isWhitespace || f.isWhitespace || ",.;:!?)’'".contains(f) { return a + b }
        return a + " " + b
    }
}

/// Apple's speech model for the user's language. The system downloads and keeps it (it is shared between apps and
/// can't be packed into the app). `downloadAndInstall()` alone gives no progress and can sit for ever when the
/// system's download never starts (its `.downloading` status only means "on the system's to-do list"), so the
/// model is fetched once after launch, and a fetch at write-up time shows real progress and gives up when nothing
/// moves, instead of holding a meeting hostage.
public enum SpeechModel {
    public enum State: Sendable, Equatable { case queued, downloading(Double), installing, installed }

    public static var deviceName: String {
        #if os(macOS)
        "this Mac"
        #else
        "your phone"
        #endif
    }

    /// The transcriber configuration meetings and media notes use, or nil when the language isn't supported.
    public static func transcriber() async -> SpeechTranscriber? {
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current) else { return nil }
        return SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
    }

    public static func isInstalled(for transcriber: SpeechTranscriber) async -> Bool {
        if case .installed = await AssetInventory.status(forModules: [transcriber]) { return true }
        return false
    }

    /// Makes sure the model is on this device. `report` gets each change; `patience` is how long the download may
    /// make no progress before it is asked for again (the system merges requests, so that is safe); after two
    /// such stalls it fails with a plain message. Stop ends the wait within a second.
    public static func ensureInstalled(for transcriber: SpeechTranscriber, stopper: LongTranscriber.Stopper? = nil,
                                       patience: Duration = .seconds(120),
                                       report: @escaping @Sendable (State) -> Void) async throws {
        if await isInstalled(for: transcriber) { report(.installed); return }
        let stopped = LongTranscriber.Failure(text: "Stopped. The recording is still on \(deviceName).")
        for attempt in 1...2 {
            if stopper?.isStopped == true { throw stopped }
            guard let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) else { break }
            SoakTrace.log("speech model: download requested (attempt \(attempt))")
            report(.queued)
            // Unstructured on purpose: a structured group would wait for `downloadAndInstall()` to return, which is
            // the very call that can sit for ever. The watcher below decides; a stuck call is cancelled and left behind.
            let done = Flag()
            let download = Task { defer { done.set() }; try await request.downloadAndInstall() }
            var outcome = Outcome.finished
            var last = -1.0, lastChange = ContinuousClock.now
            while true {
                try? await Task.sleep(for: .seconds(1))
                if done.isSet { outcome = .finished; break }
                if stopper?.isStopped == true { outcome = .stopped; break }
                let fraction = request.progress.fractionCompleted
                if fraction != last {
                    last = fraction; lastChange = .now
                    report(fraction > 0 ? .downloading(fraction) : .queued)
                } else if ContinuousClock.now - lastChange > patience { outcome = .stalled(fraction); break }
            }
            if case .finished = outcome {
                do { try await download.value } catch {
                    // The system's first attempt can fail and be retried by it later; one more ask from here, then a plain message.
                    SoakTrace.log("speech model: download failed: \(error)")
                    continue
                }
            } else { download.cancel(); request.progress.cancel() }
            switch outcome {
            case .stopped:
                throw stopped
            case .stalled(let fraction):
                SoakTrace.log("speech model: no progress for \(patience) at \(Int(fraction * 100))%")
                continue
            case .finished:
                // The call can return a moment before the asset shows as installed.
                report(.installing)
                for _ in 0..<30 {
                    if await isInstalled(for: transcriber) { break }
                    try await Task.sleep(for: .seconds(1))
                }
                SoakTrace.log("speech model: download finished")
            }
            break
        }
        guard await isInstalled(for: transcriber) else {
            throw LongTranscriber.Failure(text: "The system hasn't finished downloading its speech model, so the words can't be written down yet. "
                + "The recording is safe on \(deviceName). Check that the system can reach Apple (System Settings › General › Software Update), "
                + "then press Try again; on a beta system the model can be unavailable for a while.")
        }
        report(.installed)
    }

    private enum Outcome: Sendable { case finished, stopped, stalled(Double) }

    private final class Flag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        func set() { lock.withLock { value = true } }
        var isSet: Bool { lock.withLock { value } }
    }
}

/// Parakeet TDT v3 (NVIDIA, through FluidAudio on the Neural Engine): the old app's transcriber, used whenever
/// Apple's model isn't on this device. Its weights are the app's own download (once, beside the speaker model),
/// so after that it works with no network and no system download. Word times come from the model's token times.
public enum ParakeetTranscriber {
    public static var isInstalled: Bool {
        AsrModels.modelsExist(at: AsrModels.defaultCacheDirectory(for: .v3), version: .v3)
    }

    /// Brings the weights down once; `progress` gets 0…1 while they come.
    public static func prepare(progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        _ = try await AsrModels.download(version: .v3, progressHandler: { p in progress(p.fractionCompleted) })
    }

    public static func transcribe(_ url: URL, total: Double, stopper: LongTranscriber.Stopper,
                                  step: @escaping @Sendable (String) -> Void,
                                  progress: @escaping @Sendable (Double) -> Void) async throws -> [LongTranscriber.Word] {
        let stopped = LongTranscriber.Failure(text: "Stopped. The recording is still on \(SpeechModel.deviceName).")
        if !isInstalled {
            step("Downloading the transcription model (once)…")
            do {
                try await prepare { f in step("Downloading the transcription model (once)… \(Int(f * 100))%") }
            } catch {
                SoakTrace.log("parakeet: download failed: \(error)")
                throw LongTranscriber.Failure(text: "No transcription model is on \(SpeechModel.deviceName) yet, and it couldn't be "
                    + "downloaded (\(error.localizedDescription)). The recording is safe; check the connection and press Try again.")
            }
            if stopper.isStopped { throw stopped }
        }
        step("Loading the transcription model…")
        let models = try await AsrModels.loadFromCache(version: .v3)
        let manager = AsrManager(config: .default)
        try await manager.loadModels(models)
        step("Writing down the words…")
        let stream = await manager.transcriptionProgressStream       // emitted for audio over ~15 s
        let ticker = Task { for try await f in stream { progress(f) } }
        let work = Task {
            var state = try TdtDecoderState()
            return try await manager.transcribe(url, decoderState: &state)
        }
        let watcher = Task {                                          // honours Stop within a second
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if stopper.isStopped { work.cancel(); return }
            }
        }
        defer { watcher.cancel(); ticker.cancel() }
        let result: ASRResult
        do { result = try await work.value } catch {
            await manager.cleanup()
            if stopper.isStopped { throw stopped }
            throw error
        }
        await manager.cleanup()
        var words = buildWordTimings(from: result.tokenTimings ?? []).map {
            LongTranscriber.Word(start: $0.startTime, end: $0.endTime, text: $0.word)
        }
        let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if words.isEmpty, !text.isEmpty { words = [LongTranscriber.Word(start: 0, end: total, text: text)] }
        SoakTrace.log("parakeet: \(words.count) words, last at \(Int(words.last?.end ?? 0)) s, \(String(format: "%.1f", result.processingTime)) s")
        return words
    }
}

/// Fetches the two small models meetings need, once, quietly after the app has started, so the first meeting doesn't wait.
/// (Apple's speech model is a system download and can't be packed into the app; the speaker model is fetched with it.)
public enum MeetingModels {
    @MainActor private static var running: Task<Void, Never>?

    /// Runs once at a time: a second caller (a recording starting while the launch fetch runs) waits for the first.
    @MainActor public static func prepare() async {
        if let running { await running.value; return }
        let task = Task { await fetch() }
        running = task
        await task.value
        running = nil
    }

    private static func fetch() async {
        let transcriber = await SpeechModel.transcriber()
        if let transcriber, await SpeechModel.isInstalled(for: transcriber) {
            SoakTrace.log("startup: speech model on this device")
        } else {
            // Apple's download may never come (its status only says "to do"); the app's own transcriber comes
            // down at the same time, so the first meeting is written up either way.
            let parakeet = Task.detached(priority: .utility) {
                if ParakeetTranscriber.isInstalled { SoakTrace.log("startup: Parakeet on this device"); return }
                do {
                    SoakTrace.log("startup: downloading Parakeet")
                    try await ParakeetTranscriber.prepare()
                    SoakTrace.log("startup: Parakeet ready")
                } catch { SoakTrace.log("startup: Parakeet not fetched: \(error.localizedDescription)") }
            }
            if let transcriber {
                do {
                    SoakTrace.log("startup: downloading speech model")
                    try await SpeechModel.ensureInstalled(for: transcriber, patience: .seconds(600)) { _ in }
                    SoakTrace.log("startup: speech model ready")
                } catch { SoakTrace.log("startup: speech model not fetched: \(error.localizedDescription)") }
            } else { SoakTrace.log("startup: speech model: language not supported") }
            await parakeet.value
        }
        do {
            try await OfflineDiarizerManager(config: OfflineDiarizerConfig()).prepareModels()
            SoakTrace.log("startup: speaker model ready")
        } catch { SoakTrace.log("startup: speaker model not fetched: \(error.localizedDescription)") }
    }
}
