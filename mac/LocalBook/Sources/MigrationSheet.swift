import LocalBookCore
import LocalBookEngines
import SwiftUI

/// The migration sheet: found your library → Migrate → a calm picture while everything moves → done → What's New.
/// Replaces the folder-first import sheet; the folder chooser remains as the fallback when the sandbox will not let
/// the usual folder be read.
struct MigrationSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var migration = MigrationController.shared

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch migration.phase {
                case .looking: looking
                case .nothingFound: nothingFound
                case .offer: offer
                case .locked(let l): locked(l)
                case .waking(let s): waking(s)
                case .running: running
                case .done: done
                case .failed(let why): failed(why)
                case .whatsNew: WhatsNewView(afterMigration: migration.report != nil)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            footer.padding(16)
        }
        .frame(width: 620, height: 520)
        .onAppear { migration.look() }
        .interactiveDismissDisabled(migration.phase == .running || isWaking)
    }

    private var isWaking: Bool { if case .waking = migration.phase { return true } else { return false } }

    // MARK: Steps

    private var looking: some View {
        VStack(spacing: 12) { ProgressView(); Text("Looking for your LocalBook library…").foregroundStyle(.secondary) }
    }

    /// Nothing readable yet. When the old app is installed, this is the one step the sandbox needs: point at its folder.
    private var nothingFound: some View {
        VStack(spacing: 14) {
            Image(systemName: migration.emptyPick != nil || migration.oldAppInstalled ? "folder.badge.questionmark" : "books.vertical").font(.system(size: 40)).foregroundStyle(.secondary)
            if let empty = migration.emptyPick {
                Text("That folder is empty").font(.title2.weight(.semibold))
                Text("\(empty.lastPathComponent) holds no library right now. If the LocalBook you had kept its library encrypted, it is locked inside \(empty.lastPathComponent).sparsebundle next to that folder, where this app may not look yet. Choose the folder that holds them both, Library › Application Support, and LocalBook will check.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460)
                Button("Choose Application Support…") { migration.chooseFolder() }.buttonStyle(.borderedProminent)
            } else if migration.lockedHint {
                Text("Your earlier LocalBook library is on this Mac").font(.title2.weight(.semibold))
                Text("The LocalBook you had kept its library encrypted, in a disk image next to its folder. Point this app at Library › Application Support once (the chooser opens there; click Use This Folder without opening anything), and the next step shows the one command that unlocks it.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460)
                Button("Show me the folder…") { migration.chooseFolder() }.buttonStyle(.borderedProminent)
            } else {
                Text(migration.oldAppInstalled ? "The LocalBook you had is on this Mac" : "No earlier LocalBook library found").font(.title2.weight(.semibold))
                Text(migration.oldAppInstalled
                     ? "To bring its library over, point this app at it once: the chooser opens at Library › Application Support in your home folder, which holds it; just click Use This Folder. Nothing in it is changed."
                     : "The LocalBook you had keeps its library in Library › Application Support in your home folder. If it is there and this app could not read it, point to that folder once.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 440)
                Button(migration.oldAppInstalled ? "Show me the folder…" : "Choose the folder…") { migration.chooseFolder() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
    }

    /// The library is inside the old app's encrypted image and nothing has mounted it. With the old app still installed,
    /// Migrate wakes it and it opens its own volume (the usual hand-over path); without it, the person runs the old
    /// app's own attach command once, and the sheet moves on by itself when the volume is up.
    private func locked(_ l: OldLibraryLock.Locked) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                Image(systemName: "lock.doc").font(.system(size: 36)).foregroundStyle(.secondary)
                Text("Your library is locked").font(.title2.weight(.semibold))
                Text("The LocalBook you had kept its library encrypted, inside \(l.image.lastPathComponent)\(l.bytes > 0 ? " (\(OldLibraryLock.sizeLine(l.bytes)))" : "") next to its folder, and opened it with a key in this Mac's Keychain each time it started. Nothing has opened it yet, so the folder looks empty."
                     + (migration.oldAppInstalled
                        ? " Migrate opens that app quietly in the background: it unlocks the library the way it always does, then hands everything over. Both apps stay open; quit the old one when you are done with it."
                        : " This app is not allowed to open it itself; one command in Terminal does, the same one that app ran:"))
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 520)
                if !migration.lockedNote.isEmpty {
                    Text("The last try did not open it: \(migration.lockedNote)")
                        .font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center).frame(maxWidth: 520)
                }
                if migration.oldAppInstalled {
                    DisclosureGroup("Or unlock it yourself in Terminal") { commandBox(l) }
                        .font(.callout).frame(maxWidth: 520)
                } else {
                    commandBox(l)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }

    private func commandBox(_ l: OldLibraryLock.Locked) -> some View {
        VStack(spacing: 12) {
            Text(l.unlockCommand)
                .font(.caption.monospaced()).textSelection(.enabled).multilineTextAlignment(.leading)
                .padding(10).frame(maxWidth: 520, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.10)))
            HStack(spacing: 10) {
                // Two branches: a ternary between two button styles does not type-check (different concrete types).
                if migration.oldAppInstalled {
                    Button(migration.copiedCommand ? "Copied" : "Copy the command") { migration.copyUnlockCommand(l) }.buttonStyle(.bordered)
                } else {
                    Button(migration.copiedCommand ? "Copied" : "Copy the command") { migration.copyUnlockCommand(l) }.buttonStyle(.borderedProminent)
                }
                Button("Open Terminal") { migration.openTerminal() }
            }
            Text("Paste it into Terminal and press Return. If macOS asks whether Terminal may use the key, click Allow. The moment the volume is open, this window goes on by itself; it stays open until the Mac restarts, and the LocalBook you had, if you open it again, finds it the way it always did.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 520)
            Text("If Terminal says the item could not be found, the key is not in this Mac's Keychain: the LocalBook you had can put it back with your 24-word recovery phrase (its Settings › Security).")
                .font(.caption).foregroundStyle(.tertiary).multilineTextAlignment(.center).frame(maxWidth: 520)
        }
    }

    private var offer: some View {
        VStack(spacing: 18) {
            MigrationScene(fraction: 0, moving: false).frame(height: 150).padding(.top, 8)
            Text(migration.resuming ? "Your move was cut short" : "Your LocalBook library is on this Mac").font(.title2.weight(.semibold))
            if migration.resuming {
                Text("Part of your library came over before the last move stopped (the app quit or the Mac slept). Migrate finishes it: only what is still missing is copied, nothing is doubled.")
                    .font(.callout).multilineTextAlignment(.center).frame(maxWidth: 480)
            }
            if let f = migration.found {
                Text(summary(f)).font(.callout).multilineTextAlignment(.center).frame(maxWidth: 480)
                if !f.notebookTitles.isEmpty {
                    Text(titles(f))
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.center).frame(maxWidth: 480)
                }
            }
            Text("Migrate brings every notebook over with its sources, passages, notes, Studio items and agent keys. The LocalBook you had keeps its own copy and is not changed; if it is closed, it is opened quietly in the background to hand things over.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 500)
            if !migration.oldAppInstalled {
                Text("The LocalBook you had is not installed any more (installing this app over it replaced the file), so Migrate reads its folder directly and indexes the passages again here. That takes longer than a hand-over; a large library can take a while.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 500)
            }
        }
        .padding(24)
    }

    /// One line about what was found, built in steps (a long interpolation stalls the type checker).
    private func summary(_ f: OldLibrary.Found) -> String {
        var line = "\(f.notebooks) notebook" + (f.notebooks == 1 ? "" : "s")
        line += " with \(f.sources.formatted()) source" + (f.sources == 1 ? "" : "s")
        if f.agentKeys > 0 { line += " and \(f.agentKeys) agent key" + (f.agentKeys == 1 ? "" : "s") }
        if !f.version.isEmpty { line += ", from LocalBook \(f.version)" }
        if f.isDevFolder { line += " (the development folder)" }
        return line + "."
    }

    private func titles(_ f: OldLibrary.Found) -> String {
        var line = f.notebookTitles.prefix(6).joined(separator: " · ")
        if f.notebookTitles.count > 6 { line += " · and \(f.notebookTitles.count - 6) more" }
        return line
    }

    private func waking(_ seconds: Int) -> some View {
        VStack(spacing: 18) {
            MigrationScene(fraction: 0, moving: true).frame(height: 150).padding(.top, 8)
            Text("Waking the LocalBook you had").font(.title2.weight(.semibold))
            Text(seconds < 20 ? "It is opening in the background; its first start can take a minute while its engine loads."
                              : "Still starting (\(seconds) s). Large libraries take a little longer.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 440)
            if seconds >= 20, !migration.waitProblem.isEmpty {
                Text("Last reply: \(migration.waitProblem)")
                    .font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center).frame(maxWidth: 480).textSelection(.enabled)
            }
            ProgressView().controlSize(.small)
            Button("Don't wait, read the folder instead") { migration.stopWaitingForOldApp() }.controlSize(.small)
            Text("If it does not answer in \(MigrationController.wakeLimit) seconds, the folder is read instead.").font(.caption).foregroundStyle(.tertiary)
        }
        .padding(24)
    }

    private var running: some View {
        VStack(spacing: 18) {
            MigrationScene(fraction: migration.fraction, moving: true).frame(height: 150).padding(.top, 8)
            Text("Moving your library").font(.title2.weight(.semibold))
            ProgressView(value: migration.fraction).frame(maxWidth: 360)
            Text(migration.line.isEmpty ? "Starting…" : migration.line).font(.callout).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.center).frame(maxWidth: 480)
            if migration.viaFolder {
                Text("Copying the folder of the LocalBook you had: notebooks, sources, passages, notes and Studio items. The passages are indexed for search afterwards, in the background, as soon as the search model is on this Mac.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 480)
            }
            if let total = migration.found?.notebooks, total > 0 {
                Text("\(min(total, model.library.notebooks.count)) of \(total) notebooks here").font(.footnote).foregroundStyle(.tertiary)
            }
        }
        .padding(24)
    }

    private var done: some View {
        ScrollView {
            VStack(spacing: 14) {
                MigrationScene(fraction: 1, moving: false).frame(height: 120).padding(.top, 4)
                Text("Everything is here").font(.title2.weight(.semibold))
                if let r = migration.report {
                    Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 4) {
                        GridRow { stat(r.notebooks, "notebooks"); stat(r.sources, "sources copied"); stat(r.chunks, "passages") }
                        GridRow { stat(r.texts, "full texts"); stat(r.notes, "notes"); stat(r.studio, "Studio items") }
                        GridRow { stat(r.agentKeys, "agent keys"); stat(r.agents.collectors, "Collectors"); stat(r.agents.people, "People set-ups") }
                        GridRow { stat(r.agents.routedSenders, "mail senders routed"); Text(r.agents.curator ? "Curator profile" : "Curator left as is").font(.callout).foregroundStyle(.secondary); Text("\(Int(r.seconds)) s").font(.callout).foregroundStyle(.secondary) }
                        GridRow { stat(r.more.memories, "memories"); stat(r.more.findings + r.more.highlights, "findings and highlights"); stat(r.more.videos, "videos") }
                        GridRow { stat(r.visuals, "visuals"); stat(r.more.skills, "briefing styles of yours"); Text(r.more.voiceProfile ? "Voice profile" : "No voice profile to bring").font(.callout).foregroundStyle(.secondary) }
                        GridRow { stat(r.more.blockedSenders, "blocked senders"); stat(r.more.weeklySenders, "weekly bundles"); stat(r.more.routingRules, "routing rules") }
                    }
                    if r.viaFolder {
                        Text("Read from the folder: \(r.reindexed.formatted()) sources copied, as the LocalBook you had could not hand its index over.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 480)
                        if r.pendingPassages > 0 { indexingNote(r.pendingPassages) }
                    }
                    if !r.more.watchedFolders.isEmpty { watchedFolders(r.more.watchedFolders) }
                    if !r.problems.isEmpty {
                        Text("\(r.problems.count) item\(r.problems.count == 1 ? "" : "s") could not be copied: \(r.problems.prefix(2).joined(separator: "; "))")
                            .font(.footnote).foregroundStyle(.orange).lineLimit(2).frame(maxWidth: 480)
                    }
                    if r.agents.phones > 0 || !model.phoneHost.phones.isEmpty { phoneHandoff(r.agents.phones) }
                }
                Text(migration.oldAppInstalled
                     ? "The LocalBook you had still holds its copy. Quit it when you are done with it; both apps use the same door for agents, so only one at a time can answer them."
                     : "The folder of the LocalBook you had is unchanged; it can be deleted once you are happy with everything here.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 480)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }

    /// The passages copied from the folder get their vectors in the background; this says where that stands.
    private func indexingNote(_ pending: Int) -> some View {
        let library = model.library
        let line: String
        if let l = library.indexingLine { line = l + "." }
        else if library.searchState == .ready { line = pending.formatted() + " passages are being indexed for search now." }
        else { line = pending.formatted() + " passages will be indexed for search as soon as the search model is on this Mac (" + library.searchLine.replacingOccurrences(of: "Search model: ", with: "") + ")." }
        return VStack(spacing: 4) {
            Label(line, systemImage: "magnifyingglass.circle").font(.footnote.weight(.medium))
            Text("You can use everything now; each notebook answers questions as soon as its passages are in. The sidebar's status dot shows the progress.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(10).frame(maxWidth: 480)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.08)))
    }

    /// Folders the old app watched: the sandbox takes a folder only from a chooser, so each is re-added once.
    private func watchedFolders(_ paths: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(paths.count == 1 ? "One watched folder to add again" : "\(paths.count) watched folders to add again", systemImage: "folder.badge.gearshape").font(.body.weight(.medium))
            Text("The LocalBook you had watched these folders. This app may only read a folder you choose, so add each one once under File › Watch Folder…").font(.footnote).foregroundStyle(.secondary)
            ForEach(paths.prefix(5), id: \.self) { Text($0).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
            if paths.count > 5 { Text("and \(paths.count - 5) more").font(.caption).foregroundStyle(.tertiary) }
        }
        .padding(12)
        .frame(maxWidth: 480)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08)))
    }

    /// The iPhone's half: this Mac already knows the phone (its certificate came over), but the phone still trusts
    /// the old Mac's key, which lives in that app's Keychain and cannot be copied. One step on the phone finishes it.
    private func phoneHandoff(_ count: Int) -> some View {
        VStack(spacing: 8) {
            Label(count == 1 ? "Your iPhone needs one tap to follow" : "Your iPhones need one tap to follow", systemImage: "iphone.and.arrow.right.inward")
                .font(.body.weight(.medium))
            Text("On the phone: LocalBook › Settings › Mac › Pair with a Mac, choose this Mac, and compare the code below. This Mac is listening for it now" + (model.phoneHost.pairingOpen ? "." : "; press Listen if the window has closed."))
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 480)
            if !model.phoneHost.pairingOpen {
                Button("Listen for the phone") { Task { await model.phoneHost.openPairing() } }
            }
            ForEach(model.phoneHost.requests) { request in
                HStack(spacing: 12) {
                    Text(request.name).font(.callout)
                    Text(request.code).font(.title3.monospacedDigit().weight(.semibold))
                    Button("Codes match") { Task { await model.phoneHost.confirm(request) } }.buttonStyle(.borderedProminent)
                    Button("Not mine") { Task { await model.phoneHost.reject(request) } }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.08)))
    }

    private func stat(_ n: Int, _ label: String) -> some View {
        HStack(spacing: 6) {
            Text(n.formatted()).font(.callout.weight(.semibold).monospacedDigit())
            Text(label).font(.callout).foregroundStyle(.secondary)
        }
    }

    private func failed(_ why: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 36)).foregroundStyle(.orange)
            Text("The move did not finish").font(.title2.weight(.semibold))
            Text(why).font(.callout).multilineTextAlignment(.center).frame(maxWidth: 480)
            Text("Nothing is lost: what came over stays, and running Migrate again copies only what is still missing.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 440)
        }
        .padding(24)
    }

    // MARK: Footer

    @ViewBuilder private var footer: some View {
        HStack {
            switch migration.phase {
            case .offer:
                Button("Not now") { migration.notNow(); dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Migrate") { migration.migrate(model: model) }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            case .nothingFound, .looking:
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
            case .locked(let l):
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Text("Waiting for the volume to open…").font(.footnote).foregroundStyle(.secondary)
                Button("Look again") { migration.look() }
                if migration.oldAppInstalled {
                    Button("Migrate") { migration.migrateLocked(l, model: model) }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                }
            case .waking, .running:
                Text("Keep this window open.").font(.footnote).foregroundStyle(.secondary)
                Spacer()
            case .done:
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("See what's new") { migration.showWhatsNew() }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            case .failed:
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Try again") { migration.look() }.buttonStyle(.borderedProminent)
            case .whatsNew:
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }
        }
    }
}

/// The picture: pages drift from the book you had, on the left, into this one, on the right. Calm, slow, and still
/// when motion is reduced or nothing is moving. Everything is drawn in one Canvas; no images.
struct MigrationScene: View {
    /// How full the right-hand book is (0…1).
    let fraction: Double
    /// Whether pages are in flight.
    let moving: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !moving || reduceMotion)) { context in
            Canvas { ctx, size in
                let t = context.date.timeIntervalSinceReferenceDate
                draw(&ctx, size: size, time: moving && !reduceMotion ? t : 0)
            }
        }
        .accessibilityLabel(moving ? "Pages moving from your old LocalBook into this one" : "Your library, ready")
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, time: Double) {
        let accent = Color.accentColor
        let w = size.width, h = size.height
        let bookW = min(96, w * 0.18), bookH = bookW * 1.25
        let leftRect = CGRect(x: w * 0.14 - bookW / 2, y: h / 2 - bookH / 2, width: bookW, height: bookH)
        let rightRect = CGRect(x: w * 0.86 - bookW / 2, y: h / 2 - bookH / 2, width: bookW, height: bookH)

        // The book you had: a closed cover, fading as its pages leave.
        let leftFade = 1 - 0.45 * fraction
        ctx.fill(Path(roundedRect: leftRect, cornerRadius: 8), with: .color(Color.secondary.opacity(0.18 * leftFade)))
        ctx.stroke(Path(roundedRect: leftRect, cornerRadius: 8), with: .color(Color.secondary.opacity(0.5 * leftFade)), lineWidth: 1.5)
        var spine = Path(); spine.move(to: CGPoint(x: leftRect.minX + 12, y: leftRect.minY)); spine.addLine(to: CGPoint(x: leftRect.minX + 12, y: leftRect.maxY))
        ctx.stroke(spine, with: .color(Color.secondary.opacity(0.35 * leftFade)), lineWidth: 1)

        // This LocalBook: an open book filling with pages.
        ctx.fill(Path(roundedRect: rightRect, cornerRadius: 8), with: .color(accent.opacity(0.10 + 0.14 * fraction)))
        ctx.stroke(Path(roundedRect: rightRect, cornerRadius: 8), with: .color(accent.opacity(0.65)), lineWidth: 1.5)
        let lines = Int((fraction * 7).rounded(.down))
        for i in 0..<lines {
            let y = rightRect.minY + 14 + CGFloat(i) * 12
            var p = Path(); p.move(to: CGPoint(x: rightRect.minX + 12, y: y)); p.addLine(to: CGPoint(x: rightRect.maxX - 12 - CGFloat(i % 3) * 8, y: y))
            ctx.stroke(p, with: .color(accent.opacity(0.55)), lineWidth: 2)
        }

        // The path between them: a gentle arc, drawn faintly.
        let start = CGPoint(x: leftRect.maxX + 6, y: h / 2)
        let end = CGPoint(x: rightRect.minX - 6, y: h / 2)
        let control = CGPoint(x: w / 2, y: h * 0.18)
        var arc = Path(); arc.move(to: start); arc.addQuadCurve(to: end, control: control)
        ctx.stroke(arc, with: .color(Color.secondary.opacity(0.12)), style: StrokeStyle(lineWidth: 1, dash: [3, 5]))

        guard time > 0 else {
            if fraction >= 1 {
                // Done: a small check over the full book.
                let c = CGPoint(x: rightRect.midX, y: rightRect.maxY + 16)
                var check = Path()
                check.move(to: CGPoint(x: c.x - 7, y: c.y)); check.addLine(to: CGPoint(x: c.x - 2, y: c.y + 5)); check.addLine(to: CGPoint(x: c.x + 8, y: c.y - 6))
                ctx.stroke(check, with: .color(accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            return
        }

        // Pages in flight: nine of them, staggered along the arc, each four seconds from cover to cover.
        let period = 4.0
        for i in 0..<9 {
            let phase = (time / period + Double(i) / 9.0).truncatingRemainder(dividingBy: 1)
            let u = CGFloat(phase)
            // Quadratic Bézier point and a little bob.
            let x = (1 - u) * (1 - u) * start.x + 2 * (1 - u) * u * control.x + u * u * end.x
            let y = (1 - u) * (1 - u) * start.y + 2 * (1 - u) * u * control.y + u * u * end.y + CGFloat(sin(time * 2 + Double(i))) * 2
            let alpha = Double(sin(Double(u) * .pi))            // fade in, fade out
            let tilt = CGFloat(sin(time * 1.3 + Double(i) * 0.7)) * 0.25
            var page = Path(roundedRect: CGRect(x: -7, y: -9, width: 14, height: 18), cornerRadius: 2)
            page = page.applying(CGAffineTransform(rotationAngle: tilt).concatenating(CGAffineTransform(translationX: x, y: y)))
            ctx.fill(page, with: .color(accent.opacity(0.22 * alpha)))
            ctx.stroke(page, with: .color(accent.opacity(0.7 * alpha)), lineWidth: 1)
            var l = Path(); l.move(to: CGPoint(x: x - 4, y: y - 3)); l.addLine(to: CGPoint(x: x + 4, y: y - 3))
            l.move(to: CGPoint(x: x - 4, y: y + 1)); l.addLine(to: CGPoint(x: x + 2, y: y + 1))
            ctx.stroke(l, with: .color(accent.opacity(0.5 * alpha)), lineWidth: 1)
        }
    }
}
