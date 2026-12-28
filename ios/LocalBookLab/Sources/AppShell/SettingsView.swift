import LocalBookCore
import LocalBookEngines
import SwiftUI

struct SettingsView: View {
    let library: LibraryModel
    let onForget: () -> Void
    /// A Mac was paired from here (the phone had been looking around with the sample notebook).
    var onPaired: () -> Void = {}
    @State private var confirmForget = false
    @State private var pairing = false
    @State private var confirmRemoveSample = false
    @State private var sampleProblem: String?
    @State private var freed = ""
    @State private var unsent = 0
    @State private var length = AnswerLength.current.rawValue
    @State private var voice = ReadAloudVoice.current.id
    @State private var speed = Double(ReadAloudVoice.speed)
    @State private var reader = ReadAloud()
    @State private var searchUnits = UserDefaults.standard.string(forKey: "searchUnits") ?? "ane"
    @State private var stoppable = UserDefaults.standard.object(forKey: "stoppablePrefill") as? Bool ?? true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let mac = MacLink.paired {
                        LabeledContent("Paired with", value: mac.name)
                        LabeledContent("This phone", value: PhoneIdentity.deviceName)
                        Button("Remove this Mac and delete the library from this phone", role: .destructive) { freed = Self.librarySize(); Task { unsent = await library.unsentNoteCount(); confirmForget = true } }
                    } else {
                        Button("Pair with your Mac") { pairing = true }
                    }
                } header: { Text("Your Mac") } footer: {
                    if MacLink.paired == nil {
                        Text("Pairing copies the notebooks you choose from a Mac running LocalBook, over your own Wi-Fi, and keeps them in sync.")
                    }
                }
                if SampleNotebook.isPresent(in: library) {
                    Section {
                        Button("Remove the sample notebook", role: .destructive) { confirmRemoveSample = true }
                        if let sampleProblem { Text(sampleProblem).font(.footnote).foregroundStyle(.red) }
                    } header: { Text("Sample notebook") } footer: {
                        Text("“\(SampleNotebook.title)” came with the app. Removing it is for good; it doesn't come back.")
                    }
                }
                Section("On this phone") {
                    LabeledContent("Notebooks", value: "\(library.notebooks.count)")
                    LabeledContent("Passages", value: "\(library.chunkCount)")
                    NavigationLink("Local data") { LocalDataView(library: library) }
                    Text(library.lastSyncLine).font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Text("Questions are searched and answered on this phone. Nothing about them is sent to your Mac or anywhere else. The library is a copy of what your Mac chose to share; keep a notebook on one device only, on your Mac, to stop it arriving.")
                        .font(.footnote)
                    Link(destination: AppLinks.privacyPolicy) { Label("Privacy policy", systemImage: "hand.raised") }
                    Link(destination: AppLinks.support) { Label("Support", systemImage: "questionmark.circle") }
                } header: { Text("Privacy") }
                PictureSearchSection(library: library)
                Section {
                    Picker("Answer length", selection: $length) {
                        ForEach(AnswerLength.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: length) { _, v in UserDefaults.standard.set(v, forKey: "answerLength") }
                } header: { Text("Answers") } footer: {
                    Text("Short ≈ 200 words, Standard ≈ 350, Detailed ≈ 500. Longer answers take longer to write.")
                }
                Section {
                    Picker("Voice", selection: $voice) {
                        ForEach(ReadAloudVoice.Accent.allCases, id: \.self) { accent in
                            Section(accent == .american ? "American" : "British") {
                                ForEach(ReadAloudVoice.all.filter { $0.accent == accent }) { v in
                                    Text("\(v.name) · \(v.feminine ? "woman" : "man")").tag(v.id)
                                }
                            }
                        }
                    }
                    .onChange(of: voice) { _, v in UserDefaults.standard.set(v, forKey: "readAloudVoice"); if reader.isActive { reader.start(ReadAloudVoice.sampleLine) } }
                    HStack {
                        Text("Speed")
                        Slider(value: $speed, in: 0.7...1.3, step: 0.05)
                        Text(speed.formatted(.number.precision(.fractionLength(2))) + "×").monospacedDigit().foregroundStyle(.secondary)
                    }
                    .onChange(of: speed) { _, v in UserDefaults.standard.set(v, forKey: "readAloudSpeed") }
                    Button(reader.isActive ? "Stop" : "Hear it") { if reader.isActive { reader.stop() } else { reader.start(ReadAloudVoice.sampleLine) } }
                } header: { Text("Read aloud") } footer: {
                    Text("Heart comes with the app; another voice is fetched the first time it speaks, then kept. Your Mac uses the same voice.")
                }
                DisclosureGroup("Advanced") {
                    Toggle("Stop safely when the screen locks", isOn: $stoppable)
                        .onChange(of: stoppable) { _, on in
                            library.useStoppablePrefill = on
                            Task { await library.reloadAnswerModel() }
                        }
                    Picker("Search runs on", selection: $searchUnits) {
                        Text("Neural Engine").tag("ane")
                        Text("GPU").tag("gpu")
                    }
                    .onChange(of: searchUnits) { _, v in UserDefaults.standard.set(v, forKey: "searchUnits") }
                    Text("Takes effect the next time the app opens. Neural Engine is the proven setting; GPU is being timed.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("On (recommended) reads each question in small steps so locking the screen stops an answer cleanly. Changing it reloads the answer model.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("About") {
                    Text(library.recipeLine).font(.footnote).foregroundStyle(.secondary)
                    Text(library.rerankerLine).font(.footnote).foregroundStyle(.secondary)
                    if FileManager.default.fileExists(atPath: SoakTrace.url.path) {
                        ShareLink("Share diagnostics (startup and event log)", item: SoakTrace.url)
                    }
                    LabeledContent("Pairing key", value: PhoneIdentity.keyIsHardware ? "Secure Enclave" : "Software (Simulator)")
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                }
            }
            .navigationTitle("Settings")
            .onDisappear { reader.stop() }
            .sheet(isPresented: $pairing) { OnboardingView(library: library, onDone: { pairing = false; onPaired() }) }
            .confirmationDialog("Remove the sample notebook?", isPresented: $confirmRemoveSample, titleVisibility: .visible) {
                Button("Remove for good", role: .destructive) { Task { sampleProblem = await SampleNotebook.remove(from: library) } }
            } message: {
                Text("Its four sources and anything you asked in it go. It won't be offered again.")
            }
            .confirmationDialog("Remove this Mac?", isPresented: $confirmForget, titleVisibility: .visible) {
                Button("Remove and delete library", role: .destructive) {
                    Task {
                        await library.wipeLibrary()
                        MacLink.paired = nil
                        SampleNotebook.libraryWiped()
                        onForget()
                    }
                }
            } message: {
                Text("The copy of your library on this phone is deleted\(unsent > 0 ? ", including \(unsent) note\(unsent == 1 ? "" : "s") you made here that haven't reached your Mac yet and will be lost" : "")\(freed.isEmpty ? "" : ", freeing about \(freed)"). You can pair again any time.")
            }
        }
    }

    private static func librarySize() -> String {
        let dir = LibraryStore.defaultURL().deletingLastPathComponent()
        var total: Int64 = 0
        if let files = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let url as URL in files { total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        }
        return total > 0 ? ByteCountFormatter.string(fromByteCount: total, countStyle: .file) : ""
    }
}
