import LocalBookCore
import LocalBookEngines
import SwiftUI
import AVFoundation
import PhotosUI
import VisionKit
import Speech
@preconcurrency import Vision
import UIKit

/// Dictation: speech to text on the phone (on-device recognition where the language supports it).
@MainActor @Observable
final class Dictation {
    private(set) var listening = false
    private(set) var failure: String?
    private let recognizer = SFSpeechRecognizer(locale: Locale.current)
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var onText: (@MainActor (String) -> Void)?

    func toggle(onText: @escaping @MainActor (String) -> Void) {
        if listening { stop(); return }
        failure = nil
        Self.askPermissions { [self] problem in
            if let problem { failure = problem } else { start(onText) }
        }
    }

    /// Asks for speech and microphone permission. Written outside the main actor because the system calls these
    /// completions on its own queues; closures made inside a main-actor method would be main-actor and halt the app.
    private nonisolated static func askPermissions(_ done: @escaping @MainActor (String?) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            guard status == .authorized else {
                Task { @MainActor in done("Allow Speech Recognition for LocalBook in Settings to dictate.") }
                return
            }
            AVAudioApplication.requestRecordPermission { ok in
                Task { @MainActor in done(ok ? nil : "Allow the microphone for LocalBook in Settings to dictate.") }
            }
        }
    }

    private func start(_ onText: @escaping @MainActor (String) -> Void) {
        guard let recognizer, recognizer.isAvailable else { failure = "Dictation isn't available right now."; return }
        guard recognizer.supportsOnDeviceRecognition else {
            failure = "Dictation needs on-device speech for your language. Turn on Dictation in Settings > General > Keyboard, then try again."
            return
        }
        Task {
            do { try await Self.activateSession() } catch { failure = "Couldn't start dictation: \(error.localizedDescription)"; return }
            begin(onText, recognizer: recognizer)
        }
    }

    /// Switching the audio session can take a moment, so it is done off the main thread.
    @concurrent private static func activateSession() async throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.duckOthers, .defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true, options: .notifyOthersOnDeactivation)
    }

    @concurrent private static func deactivateSession() async {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func begin(_ onText: @escaping @MainActor (String) -> Void, recognizer: SFSpeechRecognizer) {
        do {
            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            req.requiresOnDeviceRecognition = true                                        // stays on the phone
            request = req
            self.onText = onText
            let input = engine.inputNode
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 4096, format: input.outputFormat(forBus: 0), block: Self.tapBlock(req))
            engine.prepare()
            try engine.start()
            listening = true
            task = recognizer.recognitionTask(with: req, resultHandler: Self.resultHandler(self))
        } catch { failure = "Couldn't start dictation: \(error.localizedDescription)"; stop() }
    }

    // Built outside the main actor on purpose: these run on audio and speech queues, and a closure written inside a
    // main-actor method would be main-actor too, which makes the system stop the app the moment it is called there.
    private nonisolated static func tapBlock(_ req: SFSpeechAudioBufferRecognitionRequest) -> @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void {
        nonisolated(unsafe) let sink = req
        return { buffer, _ in sink.append(buffer) }
    }

    private nonisolated static func resultHandler(_ owner: Dictation) -> @Sendable (SFSpeechRecognitionResult?, Error?) -> Void {
        return { result, error in
            let text = result?.bestTranscription.formattedString
            let final = result?.isFinal == true
            let message = error?.localizedDescription
            Task { @MainActor in owner.heard(text: text, final: final, error: message) }
        }
    }

    private func heard(text: String?, final: Bool, error: String?) {
        guard listening else { return }
        if let text { onText?(text) }
        if let error {
            if text?.isEmpty != false { failure = "Dictation stopped: \(error)" }
            stop()
        } else if final { stop() }
    }

    func stop() {
        guard listening || task != nil else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil; task = nil; onText = nil; listening = false
        Task { await Self.deactivateSession() }
    }
}

/// Reads the text in a photo on the phone (Vision), so a photographed page or whiteboard becomes searchable.
enum PhotoText {
    static func read(_ image: UIImage) async -> String {
        guard let cg = image.cgImage else { return "" }
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let req = VNRecognizeTextRequest()
                req.recognitionLevel = .accurate
                req.usesLanguageCorrection = true
                try? VNImageRequestHandler(cgImage: cg).perform([req])
                let lines = req.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
                cont.resume(returning: lines.joined(separator: "\n"))
            }
        }
    }
}

/// The document scanner: the system's page finder (edge detection, perspective fix, several pages in one go), the
/// phone's half of the old app's scan pipeline. Where it is not supported (the simulator) the plain camera stands in
/// with one picture. Every page comes back as one image, in order.
struct DocumentScanner: UIViewControllerRepresentable {
    let onPages: ([UIImage]) -> Void
    @Environment(\.dismiss) private var dismiss

    static var scansDocuments: Bool { VNDocumentCameraViewController.isSupported }

    func makeUIViewController(context: Context) -> UIViewController {
        if Self.scansDocuments {
            let scanner = VNDocumentCameraViewController()
            scanner.delegate = context.coordinator
            return scanner
        }
        let p = UIImagePickerController()
        p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, @preconcurrency VNDocumentCameraViewControllerDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: DocumentScanner
        init(_ p: DocumentScanner) { parent = p }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let pages = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
            if !pages.isEmpty { parent.onPages(pages) }
            parent.dismiss()
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { parent.dismiss() }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: any Error) { parent.dismiss() }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onPages([img]) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

/// Write, dictate, or photograph a note into a notebook.
struct NoteEditor: View {
    let library: LibraryModel
    let notebookId: String
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var text = ""
    @State private var dictation = Dictation()
    @State private var dictationBase = ""
    @State private var camera = false
    @State private var reading = false
    @State private var saving = false
    @State private var fromPhoto = false
    @State private var photo: (image: CGImage, jpeg: Data, thumb: UIImage)?
    @State private var scannedPages = 0
    @State private var transcriber = MediaTranscriber.shared
    @State private var pickVideo = false
    @State private var pickedVideo: PhotosPickerItem?
    @State private var pickFile = false
    @State private var error: String?

    private var notebookTitle: String { library.notebooks.first { $0.id == notebookId }?.title ?? "Notebook" }

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Title (optional)", text: $title) }
                Section {
                    TextEditor(text: $text).frame(minHeight: 220)
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty { Text("Write, dictate or scan a note…").foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 5).allowsHitTesting(false) }
                        }
                } footer: {
                    Text("Saved in “\(notebookTitle)” and searchable straight away. It is sent to your Mac when it is reachable and comes back through sync.")
                }
                if let photo {
                    Section {
                        HStack(spacing: 12) {
                            Image(uiImage: photo.thumb).resizable().scaledToFill().frame(width: 72, height: 72).clipShape(RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(scannedPages > 1 ? "\(scannedPages) pages scanned; the first is attached" : "Photo attached").font(.subheadline)
                                Text(library.vision != nil ? "Searchable by what it shows." : "Turn on picture search in Settings to find it by what it shows.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Remove", role: .destructive) { self.photo = nil; scannedPages = 0 }.font(.footnote)
                        }
                    }
                }
                if reading { Section { HStack { ProgressView(); Text(scannedPages > 1 ? "Reading the pages…" : "Reading the photo…").font(.footnote) } } }
                if transcriber.busy {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(transcriber.status).font(.footnote)
                            ProgressView(value: min(1, max(0.02, transcriber.progress)))
                            Text("Keep LocalBook open on screen while this runs.").font(.caption).foregroundStyle(.secondary)
                            Button("Stop", role: .cancel) { transcriber.cancel() }.font(.footnote)
                        }
                    }
                }
                if let msg = error ?? dictation.failure { Section { Text(msg).font(.footnote).foregroundStyle(.orange) } }
            }
            .navigationTitle("New note").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dictation.stop(); dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(saving || (text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && photo == nil))
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button {
                        dictationBase = text.isEmpty ? "" : text + "\n"
                        dictation.toggle { spoken in text = dictationBase + spoken }
                    } label: { Label(dictation.listening ? "Stop dictating" : "Dictate", systemImage: dictation.listening ? "stop.circle.fill" : "mic.fill") }
                    Spacer()
                    Button { dictation.stop(); camera = true } label: { Label(DocumentScanner.scansDocuments ? "Scan" : "Photo", systemImage: DocumentScanner.scansDocuments ? "doc.viewfinder" : "camera.fill") }
                    Spacer()
                    Menu {
                        Button { pickVideo = true } label: { Label("Video from Photos", systemImage: "video") }
                        Button { pickFile = true } label: { Label("Audio or video file", systemImage: "doc") }
                    } label: { Label("Import", systemImage: "square.and.arrow.down") }
                    .disabled(transcriber.busy)
                }
            }
            .photosPicker(isPresented: $pickVideo, selection: $pickedVideo, matching: .videos)
            .onChange(of: pickedVideo) { _, item in
                guard let item else { return }
                pickedVideo = nil
                Task {
                    guard let movie = try? await item.loadTransferable(type: PickedMovie.self) else { error = "Couldn't open that video."; return }
                    await transcribe(movie.url, label: "Video", delete: true)
                }
            }
            .fileImporter(isPresented: $pickFile, allowedContentTypes: [.audio, .movie]) { result in
                guard case .success(let picked) = result else { return }
                let scoped = picked.startAccessingSecurityScopedResource()
                defer { if scoped { picked.stopAccessingSecurityScopedResource() } }
                let dest = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + picked.pathExtension)
                guard (try? FileManager.default.copyItem(at: picked, to: dest)) != nil else { error = "Couldn't open that file."; return }
                Task { await transcribe(dest, label: picked.deletingPathExtension().lastPathComponent, delete: true) }
            }
            .fullScreenCover(isPresented: $camera) {
                DocumentScanner { pages in
                    reading = true
                    Task {
                        // The first page is the note's picture; the words of every page go in the text, page by page.
                        if let first = pages.first {
                            let small = first.scaledDown(toLongSide: 1600)
                            if let cg = small.cgImage, let jpeg = small.jpegData(compressionQuality: 0.8) {
                                photo = (cg, jpeg, small.scaledDown(toLongSide: 160))
                                fromPhoto = true
                                scannedPages = pages.count
                            }
                        }
                        var found: [String] = []
                        for (i, page) in pages.enumerated() {
                            let words = await PhotoText.read(page)
                            guard !words.isEmpty else { continue }
                            found.append(pages.count > 1 ? "--- Page \(i + 1) ---\n\(words)" : words)
                        }
                        reading = false
                        let joined = found.joined(separator: "\n\n")
                        if !joined.isEmpty { text = text.isEmpty ? joined : text + "\n\n" + joined }
                        if pages.count > 1, title.trimmingCharacters(in: .whitespaces).isEmpty {
                            title = "Scan " + Date().formatted(date: .abbreviated, time: .shortened)
                        }
                    }
                }.ignoresSafeArea()
            }
        }
    }

    /// Adds what is spoken in the file to the note. The audio itself is not kept.
    private func transcribe(_ url: URL, label: String, delete: Bool) async {
        defer { if delete { try? FileManager.default.removeItem(at: url) } }
        error = nil
        do {
            let words = try await transcriber.transcribe(url)
            guard !words.isEmpty else { error = "No speech was found in that."; return }
            text = text.isEmpty ? words : text + "\n\n" + words
            if title.trimmingCharacters(in: .whitespaces).isEmpty {
                title = label + " " + Date().formatted(date: .abbreviated, time: .shortened)
            }
        } catch { self.error = error.localizedDescription }
    }

    private func save() async {
        dictation.stop(); saving = true; defer { saving = false }
        do {
            try await library.addNote(notebook: notebookId, title: title, text: text, kind: fromPhoto ? "image" : "note",
                                      photo: photo.map { ($0.image, $0.jpeg) })
            dismiss()
        } catch { self.error = "Couldn't save: \(error.localizedDescription)" }
    }
}

/// Notes made on this phone, with delete.
struct MyNotesView: View {
    let library: LibraryModel
    @State private var notes: [LibraryStore.LocalNote] = []
    @State private var sent: Set<String> = []

    private func load() async {
        notes = await library.localNotes()
        var s: Set<String> = []
        for n in notes where await library.noteSentSourceId(n.id) != nil { s.insert(n.id) }
        sent = s
    }

    var body: some View {
        List {
            if let why = library.noteSendProblem { Label(why, systemImage: "wifi.slash").font(.footnote).foregroundStyle(.orange) }
            if notes.isEmpty { Text("No notes yet. Tap New note on the Ask or Notebooks screen.").foregroundStyle(.secondary) }
            ForEach(notes) { n in
                HStack(alignment: .top, spacing: 10) {
                    if n.hasPicture, let ui = UIImage(contentsOfFile: LibraryModel.photoURL(n.id).path) {
                        Image(uiImage: ui.scaledDown(toLongSide: 120)).resizable().scaledToFill().frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(n.title).font(.body)
                    Text((library.notebooks.first { $0.id == n.notebookId }?.title ?? "") + (sent.contains(n.id) ? " · sent to your Mac" : " · waiting to send"))
                        .font(.caption).foregroundStyle(.secondary)
                    Text(n.text).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
                }
                .swipeActions { Button("Delete", role: .destructive) { Task { await library.removeNote(n); notes = await library.localNotes() } } }
            }
        }
        .navigationTitle("My notes")
        .task {
            await load()                                   // show the list at once; sending can take minutes
            await library.flushNotes()
            await load()
        }
    }
}

extension UIImage {
    /// Scaled so the longer side is at most `side` points (pixels at scale 1); the same image if already smaller.
    func scaledDown(toLongSide side: CGFloat) -> UIImage {
        let longest = max(size.width, size.height) * scale
        guard longest > side else { return self }
        let f = side / longest
        let target = CGSize(width: size.width * scale * f, height: size.height * scale * f)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }
}

/// Settings: the optional image encoder that lets a typed question find a photo by what it shows.
struct PictureSearchSection: View {
    let library: LibraryModel
    var body: some View {
        Section {
            switch library.visionState {
            case .none:
                Button("Turn on picture search (\(EmbeddingModelStore.visionDownloadSize))") { Task { await library.installVision() } }
                    .disabled(library.searchState != .ready)
            case .downloading(let p):
                HStack { ProgressView(value: p); Text("\(Int(p * 100))%").font(.footnote) }
            case .ready:
                Label("Picture search is on", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                Button("Turn off and remove", role: .destructive) { library.removeVision() }
            case .failed(let why):
                Text(why).font(.footnote).foregroundStyle(.orange)
                Button("Try again") { Task { await library.installVision() } }
            }
        } header: { Text("Picture search") } footer: {
            Text("Photos you add to a notebook become findable by what they show, not only by text in them. It downloads once, then works on this phone; nothing about your photos leaves it.")
        }
    }
}
