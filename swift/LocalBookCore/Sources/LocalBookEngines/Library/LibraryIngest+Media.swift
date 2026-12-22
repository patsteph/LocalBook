import Foundation
import LocalBookCore

/// Recordings as sources: an audio file or a video dropped on a notebook, opened with LocalBook, or found in a
/// watched folder is transcribed on this device and filed like any other source (summary, questions, citations), with
/// the recording kept beside it. The old app's audio and video readers in `document_processor.py`.
extension LibraryModel {
    /// Transcribes `url` and makes the words a source of `notebook`. `progress` hears the stages; `fraction` hears
    /// 0…1 of the way through the recording. Throws with a plain sentence when the file has no speech.
    @discardableResult
    public func ingestMedia(_ url: URL, notebook: String, keep: OriginalFile = .copy, stopper: LongTranscriber.Stopper = LongTranscriber.Stopper(),
                            progress: (@MainActor (String) -> Void)? = nil, fraction: (@MainActor (Double) -> Void)? = nil) async throws -> IngestReport {
        guard let format = MediaTranscript.kind(of: url) else { throw LabError.model("\(url.lastPathComponent) is not a recording this Mac can transcribe") }
        // A copy in the temp folder: the recognizer may hold the file for minutes, and a watched folder is never written.
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + url.pathExtension)
        try FileManager.default.copyItem(at: url, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        let hold = KeepAwake.begin(reason: "Transcribing")
        defer { hold.end() }
        let result = try await MediaTranscript.transcribe(copy, stopper: stopper,
                                                          status: { s in Task { @MainActor in progress?(s) } },
                                                          progress: { f in Task { @MainActor in fraction?(f) } })
        let sourceId = Self.newSourceId()
        let file: String?
        switch keep {
        case .copy: file = try? Self.keepOriginal(url, notebook: notebook, sourceId: sourceId)
        case .reference: file = url.path(percentEncoded: false)
        case .none: file = nil
        }
        SoakTrace.log("media: \(url.lastPathComponent) transcribed, \(result.words) words in \(Int(result.seconds)) s of \(format)")
        return try await ingestText(result.text, title: url.lastPathComponent, format: format, notebook: notebook, url: nil,
                                    sourceId: sourceId, file: file, progress: progress)
    }
}
