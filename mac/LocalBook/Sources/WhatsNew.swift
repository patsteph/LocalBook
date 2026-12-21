import SwiftUI

/// What's New / What's Changed for someone arriving from the LocalBook that came before. Shown at the end of a
/// migration and from Help › What's New in LocalBook. Plain data, so a flight that adds a feature adds one row here.
enum WhatsNew {
    struct Item: Identifiable {
        let id = UUID()
        let symbol: String
        let title: String
        let detail: String
    }
    struct Section: Identifiable {
        let id = UUID()
        let title: String
        let items: [Item]
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "3"
    }

    static let sections: [Section] = [
        Section(title: "New in this LocalBook", items: [
            Item(symbol: "bolt.fill", title: "Native, and quick to open",
                 detail: "One Swift app: no backend to start, no browser window. The answer model loads when the app opens and stays loaded, so the first question never waits."),
            Item(symbol: "iphone.and.arrow.right.inward", title: "Your iPhone and your other Macs",
                 detail: "Pair a phone or a second Mac from Settings › Sync. Only what changed moves, in both directions, and every device answers on its own, offline."),
            Item(symbol: "sparkles.rectangle.stack", title: "Visuals with a real engine",
                 detail: "Seventeen layouts and six themes, drawn natively and checked before they are shown; painted backdrops on Macs that can; PNG, SVG and PDF out."),
            Item(symbol: "magnifyingglass.circle", title: "Go deeper",
                 detail: "/deep or Go deeper runs a five-step research pass (plan, gather, check, write, verify) inside the notebook, with a live rail showing each step."),
            Item(symbol: "lock.shield", title: "Touch ID lock and FileVault status",
                 detail: "Lock the window at launch or after a pause; the agents keep working behind it. Settings › Security shows whether the disk is encrypted."),
            Item(symbol: "menubar.rectangle", title: "A menu bar item",
                 detail: "Status, live activity, quick capture, the recorder and the agents' actions from the menu bar; ⌃⌥L asks and ⌃⌥N notes from any app."),
            Item(symbol: "keyboard", title: "Keyboard shortcuts for everything",
                 detail: "Help › Keyboard Shortcuts (⌘/) lists them; every pane has one, and the slash menu in Ask reaches the agents."),
            Item(symbol: "waveform", title: "Recordings as sources",
                 detail: "Drop an audio or video file on a notebook, or leave one in a watched folder, and it is transcribed on this Mac with minute marks, kept with the original. The strip at the bottom shows how far through the recording it is, with Stop."),
            Item(symbol: "link.badge.plus", title: "A link is a source in one step",
                 detail: "Paste a web address alone in the Ask field and press Return: it joins the notebook instead of being asked. /link takes several at once, the Sources pane's + menu has files, a web page, a web search and a watched folder, and a link dropped anywhere on the window is added too."),
            Item(symbol: "photo.on.rectangle", title: "Pictures inside documents",
                 detail: "The figures, charts and text in pictures inside PDFs, slide decks and Word files become passages of their source: the text is read on this Mac, figures and charts are described by the answer model in the background, never while an answer is being written."),
            Item(symbol: "heart.text.square", title: "A health light and a Health section",
                 detail: "The dot at the bottom of the sidebar is green when the library, models and link are well, and names the first problem when not. Settings › Library › Health lists every check with a repair beside it and can save a report; Settings › General shows the version and checks for updates."),
        ]),
        Section(title: "What changed", items: [
            Item(symbol: "sidebar.left", title: "Sidebar: notebooks, then Agents",
                 detail: "The sidebar holds your notebooks with their sections and colours, and a folding Agents group (Curator, Collector, Correspondent, People). The notebook's views sit in a strip along the top."),
            Item(symbol: "text.bubble", title: "Ask, then adjust",
                 detail: "A fresh notebook opens on one field. The knobs (length, voice, sources, Studio) appear with the first answer. Each notebook keeps its own chat, and answers stay inside the notebook."),
            Item(symbol: "gearshape.2", title: "Settings moved",
                 detail: "General, Sync, Models (locker and browse), Library, Agents (keys, local API, MCP setup), Security (lock, backups, recovery phrase)."),
            Item(symbol: "rectangle.3.group", title: "Insights is one pane",
                 detail: "Timeline, knowledge graph, contradictions, comparison, perspectives, topics, findings and the writing assistant live together under Insights (⌥⌘4)."),
            Item(symbol: "envelope", title: "Correspondent reads Mail.app or IMAP",
                 detail: "Pick your mail setup once in Correspondent › Inboxes. Mail.app is read in place; IMAP uses the app's own client with passwords kept in the Keychain."),
            Item(symbol: "externaldrive", title: "Backups, same format",
                 detail: ".lbbackup archives and the recovery phrase are interchangeable with the old app's. An encrypted volume is not offered: the sandbox cannot mount one, and FileVault covers the disk."),
            Item(symbol: "person.badge.key", title: "Agent keys and set-ups came with you",
                 detail: "Keys issued in the old app work here unchanged, and your Collector, People and Curator set-ups, mail routing, blocked senders and weekly bundles moved over (Correspondent › Inboxes › Senders). Both apps serve agents on the same local port, so quit the old app before an agent connects."),
            Item(symbol: "paintpalette", title: "Visuals, skills and your voice came too",
                 detail: "The old visuals are Studio items, shown as the pictures they were. Your skills are the Style menu when you make a Briefing, next to the built-in ones. The voice profile the old app built is the writing assistant's “My voice” style (Insights › Writing)."),
            Item(symbol: "iphone", title: "Your iPhone pairs with this Mac once",
                 detail: "This Mac already knows your phone, but the phone still trusts the old app's key, which cannot be copied. One pairing on the phone finishes the move; after that sync is as before."),
            Item(symbol: "bubble.left.and.bubble.right", title: "Chats start fresh",
                 detail: "The old app kept each chat only while its window was open, so there was nothing to bring. From now on every notebook keeps its conversation across launches."),
        ]),
        Section(title: "Not here yet", items: [
            Item(symbol: "camera.viewfinder", title: "Scanning on this Mac",
                 detail: "The paired iPhone scans pages, several at a time, into a note that arrives here with the next sync. This Mac does not scan with its own camera yet."),
            Item(symbol: "gauge.with.dots.needle.33percent", title: "The old dashboard pages",
                 detail: "Health is in Settings › Library now; the research bench and the model lab are behind Developer tools in Settings › General."),
        ]),
    ]
}

struct WhatsNewView: View {
    /// True right after a migration: the heading says so.
    var afterMigration = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(afterMigration ? "Welcome to the new LocalBook" : "What's New in LocalBook \(WhatsNew.version)")
                        .font(.title2.weight(.semibold))
                    Text(afterMigration ? "Everything you had is here. Here is what is new, what moved, and what is still on the way."
                                        : "What this LocalBook does that the one before did not, what moved, and what is still on the way.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                ForEach(WhatsNew.sections) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(section.title).font(.headline)
                        ForEach(section.items) { item in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: item.symbol).font(.title3).foregroundStyle(Color.accentColor).frame(width: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title).font(.body.weight(.medium))
                                    Text(item.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Help › What's New in LocalBook, outside a migration.
struct WhatsNewSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            WhatsNewView()
            Divider()
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent) }.padding(16)
        }
        .frame(width: 620, height: 560)
    }
}
