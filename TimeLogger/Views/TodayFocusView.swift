import SwiftData
import SwiftUI

/// Today as the main screen: one card per activity with today's
/// total, most recent on top. Starting an activity turns its own card live (its color, a
/// ticking clock, a stop button); while nothing runs, every card can pick its activity
/// back up with one click.
struct TodayFocusView: View {
    /// Today's entries, including the running one.
    let entries: [TimeEntry]
    let onResume: (LogCategory) -> Void
    let onStop: () -> Void
    let onEdit: (TimeEntry) -> Void
    let onDelete: (TimeEntry) -> Void

    /// Activities whose sessions are shown. Owned by the parent so it survives the
    /// layout switching around (e.g. iPhone Duo folding).
    @Binding var expanded: Set<AnyHashable>

    /// Nothing has ever been logged: the empty screen invites the very first one instead.
    var neverLogged = false
    /// Whether there are activities in the panel below to pick from.
    var hasActivities = true

    /// Everything done today for one activity.
    struct Activity: Identifiable {
        let category: LogCategory?
        /// Newest first. Never empty.
        let entries: [TimeEntry]

        var id: AnyHashable { category.map { AnyHashable($0.persistentModelID) } ?? AnyHashable("untitled") }
        var running: TimeEntry? { entries.first(where: \.isRunning) }
        var finished: [TimeEntry] { entries.filter { !$0.isRunning } }

        /// When it was last worked on; the running activity sorts first.
        var lastActive: Date { running == nil ? (entries.compactMap(\.end).max() ?? .distantPast) : .distantFuture }

        /// Today's time in finished sessions.
        var finishedTotal: TimeInterval {
            finished.reduce(0) { $0 + $1.duration() }
        }

        /// Groups today's entries by activity, most recently active first.
        static func group(_ entries: [TimeEntry]) -> [Activity] {
            Dictionary(grouping: entries) { $0.category?.persistentModelID }
                .values
                .map { group in
                    Activity(category: group.first?.category, entries: group.sorted { $0.start > $1.start })
                }
                .sorted { $0.lastActive > $1.lastActive }
        }
    }

    var body: some View {
        let activities = Activity.group(entries)
        let somethingRuns = activities.contains { $0.running != nil }
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(activities) { activity in
                    ActivityCard(
                        activity: activity,
                        isExpanded: expanded.contains(activity.id),
                        // Only one thing runs at a time: play buttons wait until it stops.
                        canResume: !somethingRuns,
                        onToggle: { toggle(activity) },
                        onResume: { if let category = activity.category { onResume(category) } },
                        onStop: onStop,
                        onEdit: onEdit,
                        onDelete: onDelete
                    )
                    .transition(.scale(scale: 0.95).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: activities.map(\.id))
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: somethingRuns)
        }
        .scrollIndicators(.hidden)
        .overlay {
            if activities.isEmpty && neverLogged {
                FirstLogPrompt(hasActivities: hasActivities)
                    .transition(.opacity)
            } else if activities.isEmpty {
                ContentUnavailableView(
                    "Nothing Yet Today",
                    systemImage: "sun.max",
                    description: Text("Start something below and it shows up here.")
                )
            }
        }
    }

    private func toggle(_ activity: Activity) {
        withAnimation(.snappy) {
            if expanded.contains(activity.id) { expanded.remove(activity.id) } else { expanded.insert(activity.id) }
        }
    }
}

/// One activity's card. The same view whether stopped or running, so starting and stopping
/// morph it in place: the background fills with the activity's color, the total turns into a
/// ticking clock and play turns into stop. Clicking it opens today's sessions inside it.
private struct ActivityCard: View {
    let activity: TodayFocusView.Activity
    let isExpanded: Bool
    let canResume: Bool
    let onToggle: () -> Void
    let onResume: () -> Void
    let onStop: () -> Void
    let onEdit: (TimeEntry) -> Void
    let onDelete: (TimeEntry) -> Void

    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        let running = activity.running
        let isRunning = running != nil
        let hue = activity.category?.hue ?? 0
        let color = Color(categoryHue: hue)
        let ink = isRunning ? Color(textOnCategoryHue: hue) : Theme.ink

        VStack(spacing: 0) {
            HStack(spacing: 12) {
                EmojiBadge(category: activity.category, size: 44, tile: isRunning ? ink.opacity(0.14) : nil)

                VStack(alignment: .leading, spacing: 2) {
                    Text(activity.category?.name ?? "Untitled")
                        .font(Theme.rounded(.title3, weight: .bold))
                        // Long names wrap rather than get cut off on narrow phones.
                        .lineLimit(2)
                        .minimumScaleFactor(0.9)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        if isRunning {
                            // As tall as the capital letters of "NOW", sitting on the same baseline.
                            let capHeight = UIFont.preferredFont(forTextStyle: .caption1).capHeight
                            Circle()
                                .frame(width: capHeight, height: capHeight)
                                .alignmentGuide(.firstTextBaseline) { $0[.bottom] }
                                .phaseAnimator([1.0, 0.35]) { dot, opacity in
                                    dot.opacity(opacity)
                                } animation: { _ in .easeInOut(duration: 0.8) }
                            Text("Now")
                                .textCase(.uppercase)
                                .kerning(1)
                                .fontWeight(.heavy)
                                // Never cut short; the "earlier today" part gives way instead.
                                .fixedSize()
                            // What was already done today, before this session.
                            if activity.finishedTotal > 0 {
                                // Shortened on narrow screens instead of wrapping.
                                ViewThatFits(in: .horizontal) {
                                    Text("· \(activity.finishedTotal.shortDuration) earlier today")
                                    Text("· +\(activity.finishedTotal.compactDuration)")
                                }
                                .lineLimit(1)
                            }
                        } else {
                            // Drops detail on narrow screens instead of truncating.
                            ViewThatFits(in: .horizontal) {
                                Text(lastActiveWithCount)
                                Text("Last \(lastTime)")
                                Text(lastTime)
                            }
                        }
                        if !activity.finished.isEmpty {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                                .accessibilityHidden(true)
                        }
                    }
                    .font(Theme.rounded(.caption, weight: .medium))
                    .lineLimit(1)
                    .opacity(0.7)
                }
                // Fills the room left by the time and button (no Spacer: it would add
                // the row's spacing twice and squeeze the name).
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)

                // Today's total: ticking while running, fixed otherwise. Same spot and size,
                // so one crossfades into the other.
                Group {
                    if let running {
                        // This session; earlier ones are summed up under the name.
                        Text(timerInterval: running.start...Date.distantFuture, countsDown: false)
                    } else {
                        // Compact ("2h 20m") so the name and status keep their room.
                        Text(activity.finishedTotal.compactDuration)
                    }
                }
                // Same type as the name beside it.
                .font(Theme.rounded(.title3, weight: .bold).monospacedDigit())
                .lineLimit(1)
                .fixedSize()
                .transition(.opacity)

                if isRunning || canResume {
                    Button(action: isRunning ? onStop : onResume) {
                        Image(systemName: isRunning ? "stop.fill" : "play.fill")
                            .font(.system(size: 16, weight: .black))
                            .contentTransition(.symbolEffect(.replace))
                            .foregroundStyle(isRunning ? color : Color(textOnCategoryHue: hue))
                            .frame(width: 44, height: 44)
                            .background(isRunning ? ink : color, in: .circle)
                    }
                    .buttonStyle(BouncyButtonStyle(pressedScale: 0.85))
                    .accessibilityLabel(isRunning ? "Stop" : "Resume \(activity.category?.name ?? "")")
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .contentShape(.rect)
            .onTapGesture {
                if !activity.finished.isEmpty { onToggle() }
            }
            // The sessions fade in underneath while the card grows, never over this row.
            .zIndex(1)

            if isExpanded && !activity.finished.isEmpty {
                sessions(ink: ink)
                    .transition(.opacity)
            }
        }
        // Animate the card as one piece, so it grows instead of its parts flying in.
        .geometryGroup()
        .foregroundStyle(ink)
        .background(isRunning ? color : Theme.card, in: shape)
        .clipShape(shape)
        .shadow(color: isRunning ? color.opacity(0.35) : .black.opacity(0.04), radius: isRunning ? 14 : 10, y: 5)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: isRunning)
    }

    /// When it was last worked on, e.g. "15:21".
    private var lastTime: String {
        (activity.entries.compactMap(\.end).max() ?? .now).formatted(date: .omitted, time: .shortened)
    }

    /// "Last 15:21 · 3 sessions"
    private var lastActiveWithCount: String {
        let count = activity.entries.count
        return count == 1
            ? String(localized: "Last \(lastTime)")
            : String(localized: "Last \(lastTime) · \(count) sessions")
    }

    /// Today's finished sessions, newest first, inside the card. Click one to edit it.
    private func sessions(ink: Color) -> some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(ink.opacity(0.12))
                .frame(height: 1)
                .padding(.horizontal, 18)
            ForEach(activity.finished, id: \.persistentModelID) { entry in
                Button { onEdit(entry) } label: {
                    HStack(spacing: 10) {
                        Text(timeRange(entry))
                            .font(Theme.rounded(.subheadline, weight: .semibold))
                        if !entry.note.isEmpty {
                            Text(entry.note)
                                .font(Theme.rounded(.caption, weight: .medium))
                                .opacity(0.7)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(entry.duration().shortDuration)
                            .font(Theme.rounded(.subheadline, weight: .bold))
                            .monospacedDigit()
                            .opacity(0.7)
                    }
                    // Lines up with the name, past the emoji.
                    .padding(.leading, 74)
                    .padding(.trailing, 18)
                    .padding(.vertical, 9)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Edit", systemImage: "pencil") { onEdit(entry) }
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        withAnimation { onDelete(entry) }
                    }
                }
            }
        }
        .padding(.bottom, 8)
    }

    private func timeRange(_ entry: TimeEntry) -> String {
        let start = entry.start.formatted(date: .omitted, time: .shortened)
        guard let end = entry.end else { return start }
        return "\(start) – \(end.formatted(date: .omitted, time: .shortened))"
    }
}

/// Before the very first log: a wave, one line on what to do, and an arrow bobbing toward
/// the start panel below, where the activities are.
private struct FirstLogPrompt: View {
    let hasActivities: Bool
    @State private var bob = false

    var body: some View {
        VStack(spacing: 10) {
            Text("👋")
                .font(.system(size: 56))
                .rotationEffect(.degrees(bob ? 14 : -8), anchor: .bottomTrailing)
                .accessibilityHidden(true)
            Text("Let’s log your first one")
                .font(Theme.rounded(.title2, weight: .heavy))
                .foregroundStyle(Theme.ink)
            Group {
                if hasActivities {
                    Text("What are you doing right now? Tap it below and the clock starts.")
                } else {
                    Text("What are you doing right now? Tap + below and give it a name.")
                }
            }
            .font(Theme.rounded(.body, weight: .semibold))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            Image(systemName: "arrow.down")
                .font(.system(size: 22, weight: .black))
                .foregroundStyle(Theme.ink.opacity(0.35))
                .offset(y: bob ? 8 : -2)
                .padding(.top, 14)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: 420)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { bob = true }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The activity's emoji on a soft tile, or a dot in its color when it has none.
/// Used wherever an activity is listed, so it looks the same everywhere.
struct EmojiBadge: View {
    let category: LogCategory?
    let size: CGFloat
    /// The tile behind the emoji; a light tint of the activity's color by default.
    var tile: Color? = nil

    var body: some View {
        let hue = category?.hue ?? 0
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(tile ?? Color(categoryHue: hue).opacity(0.18))
            if let emoji = category?.emoji, !emoji.isEmpty {
                Text(emoji).font(.system(size: size * 0.55))
            } else {
                Circle()
                    .fill(Color(categoryHue: hue))
                    .frame(width: size * 0.3, height: size * 0.3)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
