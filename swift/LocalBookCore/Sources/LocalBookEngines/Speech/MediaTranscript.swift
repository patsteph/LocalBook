import AVFoundation
import Foundation
import LocalBookCore
import UniformTypeIdentifiers

/// An audio file or a video, turned into the words said in it with the recognizers the meeting recorder uses (Apple's
/// model when the system has it, Parakeet otherwise), on this device. One path for a drop on a notebook, a file in a
/// watched folder and the phone's media notes; the old app's `speech_to_text.transcribe` behind
/// `_extract_from_audio` and `_extract_from_video`, which indexed the plain text and threw the timings away. Here a
/// `[m:ss]` marker opens each minute at a sentence boundary, so a citation can say where in the recording it was said.
public enum MediaTranscript {
    public struct Result: Sendable {
        /// The transcript, paragraphs opened by `[m:ss]` markers.
        public let text: String
        public let seconds: Double
        public let words: Int
    }

    /// Whether `url` is a recording this device can transcribe (by its extension).
    public static func canRead(_ url: URL) -> Bool { kind(of: url) != nil }

    /// The source format a recording becomes: "audio" or "video" (the old app's names), or nil for anything else.
    public static func kind(of url: URL) -> String? {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return nil }
        if type.conforms(to: .audio) { return "audio" }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return "video" }
        return nil
    }

    /// Every minute at a sentence boundary gets a marker; a recording under this is left as one paragraph.
    public static let markerSeconds = 60.0

    /// Transcribes `url`. `status` hears the stage in words (taking the sound out of a video, downloading a model once,
    /// transcribing); `progress` hears 0…1 of the way through the recording. Throws `LongTranscriber.Failure` with a
    /// plain sentence when the file has no sound or the recognizer could not run.
    public static func transcribe(_ url: URL, stopper: LongTranscriber.Stopper,
                                  status: @escaping @Sendable (String) -> Void = { _ in },
                                  progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> Result {
        let asset = AVURLAsset(url: url)
        guard let audioTracks = try? await asset.loadTracks(withMediaType: .audio), !audioTracks.isEmpty else {
            throw LongTranscriber.Failure(text: "There is no sound in \(url.lastPathComponent).")
        }
        let total = max(1, (try? await asset.load(.duration).seconds) ?? 1)

        var audioURL = url
        var extracted: URL?
        defer { if let extracted { try? FileManager.default.removeItem(at: extracted) } }
        let videoTracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []
        if !videoTracks.isEmpty || ["mov", "mp4", "m4v"].contains(url.pathExtension.lowercased()) {
            status("Taking the sound from \(url.lastPathComponent)…")
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
            guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
                throw LongTranscriber.Failure(text: "The sound of \(url.lastPathComponent) could not be read.")
            }
            try await export.export(to: temp, as: .m4a)
            audioURL = temp; extracted = temp
        }
        if stopper.isStopped { throw LongTranscriber.Failure(text: "Stopped.") }

        status("Transcribing \(url.lastPathComponent)…")
        let words = try await LongTranscriber.transcribe(audioURL, total: total, stopper: stopper, step: status, progress: progress)
        let text = join(words)
        guard !text.isEmpty else { throw LongTranscriber.Failure(text: "No speech was found in \(url.lastPathComponent).") }
        return Result(text: text, seconds: total, words: words.count)
    }

    /// Timed words into paragraphs: a `[m:ss]` marker opens the text and again at the first sentence end after each
    /// further minute, so long recordings read in pieces and a passage carries its place in the recording.
    public static func join(_ words: [LongTranscriber.Word]) -> String {
        var out = ""
        var paragraph = ""
        var nextMarker = 0.0
        var sentenceEnded = true
        for w in words {
            let piece = w.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !piece.isEmpty else { continue }
            if sentenceEnded, w.start >= nextMarker {
                if !paragraph.isEmpty { out += paragraph + "\n\n"; paragraph = "" }
                paragraph = "[\(stamp(w.start))] "
                nextMarker = (w.start / markerSeconds).rounded(.down) * markerSeconds + markerSeconds
            }
            paragraph = paragraph.hasSuffix("] ") ? paragraph + piece : LongTranscriber.join(paragraph, piece)
            sentenceEnded = piece.last.map { ".?!".contains($0) } ?? false
        }
        if !paragraph.isEmpty { out += paragraph }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 0:00, 12:07, 1:02:30.
    public static func stamp(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
}
