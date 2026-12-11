import LocalBookCore
import SwiftUI

/// The selected notebook: a strip of its views along the top, the chosen view below. The sidebar holds notebooks
/// and the two cross-notebook agents only; everything about one notebook lives here, so switching notebooks keeps
/// the view and no pane needs a notebook picker of its own (flight 11, after Patrick's 2026-11-29 review).
struct NotebookContent: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            // No strip over a notebook that has not been asked anything yet: the Ask view is then one box in the
            // middle of the window, and the strip arrives with the first answer ("Ask, then adjust").
            if model.currentNotebookId != nil, model.view != .ask || model.conversationStarted { NotebookViewStrip() }
            Group {
                switch model.view {
                case .ask: AskView()
                case .sources: SourcesPane()
                case .studio: StudioPane()
                case .notes: NotesPane()
                case .meetings: MeetingsPane()
                case .insights: InsightsPane()
                case .canvas: CanvasPane()
                case .constellation: ConstellationPane()
                case .collector: CollectorPane()
                case .people: PeoplePane()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Soft pills, no rule under them: the notebook's views. A More menu appears only if a view is ever not pinned (a
/// view chosen from More shows as a pill while it is on screen, so the strip always says where you are).
struct NotebookViewStrip: View {
    @Environment(AppModel.self) private var model

    private var shown: [AppModel.NotebookView] {
        var v = AppModel.NotebookView.pinned
        if !v.contains(model.view) { v.append(model.view) }
        return v
    }
    private var more: [AppModel.NotebookView] { AppModel.NotebookView.allCases.filter { !shown.contains($0) && $0.sidebarDestination == nil } }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(shown) { v in pill(v) }
            if !more.isEmpty { Menu {
                ForEach(more) { v in
                    Button { model.show(v) } label: { Label(v.label, systemImage: v.symbol) }      // the shortcuts live in the View menu
                }
            } label: {
                Label("More", systemImage: "ellipsis").labelStyle(.titleAndIcon)
                    .font(.callout).padding(.horizontal, 10).padding(.vertical, 5)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize() }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.background)
    }

    private func pill(_ v: AppModel.NotebookView) -> some View {
        let on = model.view == v
        return Button { model.show(v) } label: {
            Label(v.label, systemImage: v.symbol)
                .labelStyle(.titleOnly)
                .font(.callout.weight(on ? .semibold : .regular))
                .foregroundStyle(on ? Color.primary : Color.secondary)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(on ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(v.shortcut.map { $0.help(v.label) } ?? v.label)
    }
}
