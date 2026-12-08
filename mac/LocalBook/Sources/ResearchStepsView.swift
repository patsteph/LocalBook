import LocalBookCore
import SwiftUI

/// The research pipeline as a picture: five steps in a rail (Plan → Gather → Check → Write → Verify), the running one
/// pulsing, the done ones ticked, the skipped ones dimmed, and under it the lines each step produced (sub-questions,
/// passages found, disagreements, what the check dropped). The deep answer and the research agent both show it, so a
/// longer run reads as work in progress rather than a wait.
struct ResearchStepsView: View {
    let progress: ResearchProgress
    /// Show every step's lines (the research pane) or only the running step's and the warnings (the Ask area).
    var expanded = false
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var showAll: Bool { expanded || open }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                let steps = railSteps
                ForEach(Array(steps.enumerated()), id: \.element) { i, step in
                    stepChip(step)
                    if i < steps.count - 1 {
                        Rectangle().fill(connectorColor(after: step)).frame(height: 1.5).frame(maxWidth: .infinity)
                    }
                }
                if progress.isFinished {
                    Text("\(Int(progress.seconds)) s").font(.caption2.monospacedDigit()).foregroundStyle(.secondary).padding(.leading, 8)
                }
                if !expanded {
                    Button { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { open.toggle() } } label: {
                        Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary).padding(.leading, 6)
                    .help(open ? "Show less" : "Show every step")
                }
            }
            let shown = linesToShow
            if !shown.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(shown) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            if showAll { Text(line.step.label).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).frame(width: 44, alignment: .leading) }
                            Image(systemName: line.ok == true ? "checkmark" : (line.ok == false ? "exclamationmark.triangle" : "circle.fill"))
                                .font(.system(size: line.ok == nil ? 5 : 9, weight: .semibold))
                                .foregroundStyle(line.ok == true ? Color.green : (line.ok == false ? Color.orange : Color.secondary))
                                .frame(width: 10)
                            Text(line.text).font(.caption).foregroundStyle(line.ok == false ? .primary : .secondary).lineLimit(showAll ? 3 : 1)
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    /// A finished run shows only the steps it ran: a web search ends at Gather, and dimmed Check · Write · Verify
    /// after it read as a run that stopped.
    private var railSteps: [ResearchProgress.Step] {
        progress.isFinished ? ResearchProgress.Step.allCases.filter { progress.state($0) != .skipped } : ResearchProgress.Step.allCases
    }

    /// Every line when expanded; otherwise the running step's lines plus every warning, so the compact view still
    /// says what is happening and what went wrong.
    private var linesToShow: [ResearchProgress.Line] {
        if showAll { return progress.lines }
        if let current = progress.current { return progress.lines.filter { $0.step == current || $0.ok == false }.suffix(6).map { $0 } }
        return progress.lines.filter { $0.ok == false || $0.step == .verify }.suffix(4).map { $0 }
    }

    private func stepChip(_ step: ResearchProgress.Step) -> some View {
        let state = progress.state(step)
        return HStack(spacing: 5) {
            ZStack {
                Circle().fill(fill(state)).frame(width: 20, height: 20)
                switch state {
                case .running: ProgressView().controlSize(.mini).tint(.white)
                case .done: Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                case .skipped: Image(systemName: "minus").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                case .waiting: Image(systemName: step.symbol).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                }
            }
            Text(step.label).font(.caption.weight(state == .running ? .semibold : .regular))
                .foregroundStyle(state == .waiting || state == .skipped ? Color.secondary : Color.primary)
        }
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(state == .running ? AnyShapeStyle(.tint.opacity(0.12)) : AnyShapeStyle(.clear), in: Capsule())
        .help("\(step.label): \(stateWord(state))")
    }

    private func fill(_ state: ResearchProgress.State) -> Color {
        switch state { case .running: .accentColor; case .done: .green; case .skipped: Color(nsColor: .quaternaryLabelColor); case .waiting: Color(nsColor: .quaternaryLabelColor) }
    }
    private func connectorColor(after step: ResearchProgress.Step) -> Color {
        progress.state(step) == .done ? Color.green.opacity(0.6) : Color(nsColor: .separatorColor)
    }
    private func stateWord(_ s: ResearchProgress.State) -> String {
        switch s { case .waiting: "waiting"; case .running: "running"; case .done: "done"; case .skipped: "skipped" }
    }
    private var accessibilityText: String {
        ResearchProgress.Step.allCases.map { "\($0.label) \(stateWord(progress.state($0)))" }.joined(separator: ", ")
    }
}
