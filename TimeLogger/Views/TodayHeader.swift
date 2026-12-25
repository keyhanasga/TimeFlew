import SwiftUI
import SwiftData

/// Top of the main screen: today's total, a button to the full history, and a
/// small scrollable strip of what's been done today (newest first).
struct TodayHeader: View {
    /// Today's entries, including the running one (it counts toward the total).
    let entries: [TimeEntry]
    let showsStrip: Bool
    /// Off when the History button lives elsewhere (e.g. atop the side pane on wide screens).
    var showsHistoryButton = true
    /// The just-stopped entry that can still be resumed with a tap, if any.
    let resumableID: PersistentIdentifier?
    let onOpenHistory: () -> Void
    let onSelect: (TimeEntry) -> Void
    let onResume: (TimeEntry) -> Void

    /// Today's finished entries, with back-to-back same-activity entries merged. Newest first.
    private var runs: [LogRun] {
        LogRun.group(entries.filter { !$0.isRunning })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                TimelineView(.periodic(from: .now, by: 30)) { timeline in
                    let total = entries.reduce(0) { $0 + $1.duration(at: timeline.date) }
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("Today")
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .foregroundStyle(Theme.ink)
                        Text(total.shortDuration)
                            .font(Theme.rounded(.title3, weight: .heavy))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .contentTransition(.numericText())
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer()
                if showsHistoryButton {
                    HistoryButton(action: onOpenHistory)
                }
            }
            // Keeps the row's height steady whether or not the button is shown.
            .frame(minHeight: HistoryButton.height)
            .padding(.horizontal, 20)

            if showsStrip {
                strip
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    @ViewBuilder
    private var strip: some View {
        let runs = runs
        if runs.isEmpty {
            Text("Nothing logged yet today")
                .font(Theme.rounded(.subheadline, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .frame(height: 36)
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(runs) { run in
                        chip(for: run, resumable: run.latest.persistentModelID == resumableID)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .animation(.spring(response: 0.4, dampingFraction: 0.75), value: runs.map(\.id))
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: resumableID)
        }
    }

    /// A small chip for one run of an activity; tapping it edits the most recent part.
    /// Right after stopping, a small Resume button appears at its end for a few seconds.
    private func chip(for run: LogRun, resumable: Bool) -> some View {
        let name = run.category?.name ?? "Untitled"
        let duration = run.duration().shortDuration
        return HStack(spacing: 6) {
            Button { onSelect(run.latest) } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(run.category?.color ?? .gray)
                        .frame(width: 9, height: 9)
                    Text(run.category?.displayName ?? name)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text(duration)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(name), \(duration)")

            if resumable {
                Button { onResume(run.latest) } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 9, weight: .black))
                        Text("Resume")
                    }
                    .font(Theme.rounded(.caption, weight: .heavy))
                    .foregroundStyle(Theme.onInk)
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(Theme.ink, in: .capsule)
                }
                .buttonStyle(BouncyButtonStyle())
                .accessibilityLabel("Resume \(name)")
                .transition(.scale(scale: 0.5, anchor: .leading).combined(with: .opacity))
            }
        }
        .font(Theme.rounded(.subheadline, weight: .bold))
        .padding(.leading, 12)
        .padding(.trailing, resumable ? 5 : 12)
        .frame(height: 36)
        .background(Theme.card, in: .capsule)
    }
}

/// The capsule button that opens the full history.
struct HistoryButton: View {
    static let height: CGFloat = 40
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                Text("History")
            }
            .font(Theme.rounded(.subheadline, weight: .heavy))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(height: Self.height)
            .background(Theme.card, in: .capsule)
            .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
        }
        .buttonStyle(BouncyButtonStyle())
    }
}

#Preview("Just stopped") {
    let container = PreviewData.idleContainer
    let entries = (try? container.mainContext.fetch(FetchDescriptor<TimeEntry>())) ?? []
    let today = entries.filter { Calendar.current.isDateInToday($0.start) }
    TodayHeader(
        entries: today,
        showsStrip: true,
        resumableID: today.max { $0.start < $1.start }?.persistentModelID,
        onOpenHistory: {}, onSelect: { _ in }, onResume: { _ in }
    )
    .padding(.vertical)
    .background(Theme.background)
    .modelContainer(container)
}
