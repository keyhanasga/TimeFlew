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
    /// Just started: the running card offers to move its start back; nil when not on offer.
    var startedEarlier: StartedEarlier? = nil

    /// "Started earlier?" on the running card, which brings out a −5 min button by the timer.
    struct StartedEarlier {
        /// The −5 min button is out.
        var isAdjusting: Bool
        /// How far the start has been moved back so far.
        var minutes: Int
        /// Another full 5 minutes still fits before the previous activity (or midnight).
        var canStepBack = true
        var onOpen: () -> Void
        var onStepBack: () -> Void
        var onUndo: () -> Void
        /// Keeps the new start and sets the clock ticking again, without waiting.
        var onDone: () -> Void
    }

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
                        startedEarlier: activity.running == nil ? nil : startedEarlier,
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
    let startedEarlier: TodayFocusView.StartedEarlier?
    let onToggle: () -> Void
    let onResume: () -> Void
    let onStop: () -> Void
    let onEdit: (TimeEntry) -> Void
    let onDelete: (TimeEntry) -> Void

    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    /// The pieces both layouts share. Each one slides and resizes to its new place when the
    /// card switches between running and stopped, rather than the whole card redrawing.
    private enum Part: Hashable { case badge, name, status, time, button }
    @Namespace private var parts
    /// The height of the buttons beside the running clock, following Dynamic Type.
    @ScaledMetric(relativeTo: .subheadline) private var controlHeight: CGFloat = 38

    var body: some View {
        let running = activity.running
        let isRunning = running != nil
        let hue = activity.category?.hue ?? 0
        let color = Color(categoryHue: hue)
        let ink = isRunning ? Color(textOnCategoryHue: hue) : Theme.ink

        VStack(spacing: 0) {
            Group {
                if let running {
                    runningLayout(running, ink: ink, color: color)
                } else {
                    stoppedRow(ink: ink, hue: hue, color: color)
                }
            }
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

    /// The running card, about twice as tall as the others: name and stop on top, then a big
    /// ticking clock with room beside it for moving the start back.
    private func runningLayout(_ running: TimeEntry, ink: Color, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                EmojiBadge(category: activity.category, size: 44, tile: ink.opacity(0.14))
                    .matchedGeometryEffect(id: Part.badge, in: parts)
                VStack(alignment: .leading, spacing: 2) {
                    name(.title2, weight: .heavy)
                    status(isRunning: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
                // Turns into play while the clock is paused for moving the start back.
                playStopButton(isRunning: true, ink: ink, color: color, hue: activity.category?.hue ?? 0)
            }

            // The clock on the right, under the stop button. To its left: the buttons for
            // moving its start back right after starting, then today's earlier time once
            // they've gone.
            HStack(alignment: .center, spacing: 12) {
                HStack(spacing: 0) {
                    if let startedEarlier {
                        Spacer(minLength: 0)
                        startedEarlierControls(startedEarlier, ink: ink)
                    } else {
                        earlierToday
                            .transition(.opacity)
                        Spacer(minLength: 0)
                    }
                }
                // As tall either way, so the card doesn't change height when they swap.
                .frame(minHeight: controlHeight)

                // One container, so the paused and ticking clocks share a single matched place.
                ZStack(alignment: .trailing) {
                    if let startedEarlier, startedEarlier.isAdjusting {
                        // While moving the start back, the clock holds still and shows just how
                        // far: 0:00, 5:00, 10:00… It ticks on from the new start once done.
                        Text(Self.clock(minutes: startedEarlier.minutes))
                            .contentTransition(.numericText(value: Double(startedEarlier.minutes)))
                    } else {
                        // This session; earlier ones are summed up beside "NOW".
                        Text(timerInterval: running.start...Date.distantFuture, countsDown: false)
                    }
                }
                    .font(Theme.rounded(.title, weight: .heavy).monospacedDigit())
                    .lineLimit(1)
                    // Gives way to the buttons beside it (an hour-long clock is wide).
                    .minimumScaleFactor(0.6)
                    .matchedGeometryEffect(id: Part.time, in: parts, properties: .position, anchor: .trailing)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 16)
    }

    /// Whole minutes as a clock reading, matching the ticking one: "5:00", "1:05:00".
    static func clock(minutes: Int) -> String {
        minutes >= 60
            ? String(format: "%d:%02d:00", minutes / 60, minutes % 60)
            : String(format: "%d:00", minutes)
    }

    /// A stopped card: one row with today's total and, when nothing runs, a play button.
    private func stoppedRow(ink: Color, hue: Double, color: Color) -> some View {
        HStack(spacing: 12) {
            EmojiBadge(category: activity.category, size: 44)
                .matchedGeometryEffect(id: Part.badge, in: parts)
            VStack(alignment: .leading, spacing: 2) {
                name()
                status(isRunning: false)
            }
            // Fills the room left by the time and button (no Spacer: it would add
            // the row's spacing twice and squeeze the name).
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            // Compact ("2h 20m") so the name and status keep their room.
            Text(activity.finishedTotal.compactDuration)
                // Same type as the name beside it.
                .font(Theme.rounded(.title3, weight: .bold).monospacedDigit())
                .lineLimit(1)
                .fixedSize()
                .matchedGeometryEffect(id: Part.time, in: parts, properties: .position, anchor: .trailing)

            if canResume {
                playStopButton(isRunning: false, ink: ink, color: color, hue: hue)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    private func name(_ style: Font.TextStyle = .title3, weight: Font.Weight = .bold) -> some View {
        Text(activity.category?.name ?? "Untitled")
            .font(Theme.rounded(style, weight: weight))
            // Long names wrap rather than get cut off on narrow phones.
            .lineLimit(2)
            .minimumScaleFactor(0.9)
            .fixedSize(horizontal: false, vertical: true)
            .matchedGeometryEffect(id: Part.name, in: parts, properties: .position, anchor: .leading)
    }

    /// "● NOW" while running; "3 sessions today ⌄" otherwise.
    private func status(isRunning: Bool) -> some View {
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
            } else {
                // Drops detail on narrow screens instead of truncating.
                ViewThatFits(in: .horizontal) {
                    Text(sessionCount)
                    Text(activity.entries.count == 1 ? "1 session" : "\(activity.entries.count) sessions")
                }
                if !activity.finished.isEmpty {
                    chevron
                }
            }
        }
        .font(Theme.rounded(.caption, weight: .medium))
        .lineLimit(1)
        .opacity(0.7)
        .matchedGeometryEffect(id: Part.status, in: parts, properties: .position, anchor: .leading)
    }

    /// On the running card's bottom row: what was already done today, before this session.
    @ViewBuilder
    private var earlierToday: some View {
        if activity.finishedTotal > 0 {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                // Shortened on narrow screens instead of wrapping.
                ViewThatFits(in: .horizontal) {
                    Text("\(activity.finishedTotal.shortDuration) earlier today")
                    Text("+\(activity.finishedTotal.compactDuration) earlier")
                    Text("+\(activity.finishedTotal.compactDuration)")
                }
                chevron
            }
            .font(Theme.rounded(.caption, weight: .medium))
            .lineLimit(1)
            .opacity(0.7)
        }
    }

    /// Shows the sessions can be opened; flips once they are.
    private var chevron: some View {
        Image(systemName: "chevron.down")
            .font(.system(size: 9, weight: .bold))
            .rotationEffect(.degrees(isExpanded ? 180 : 0))
            .accessibilityHidden(true)
    }

    /// The round button on the right: stop while running, play while the clock is paused for
    /// moving the start back (keeps counting) or once stopped (resumes). One view throughout,
    /// so its icon morphs and it slides between the two layouts.
    private func playStopButton(isRunning: Bool, ink: Color, color: Color, hue: Double) -> some View {
        let isPaused = isRunning && startedEarlier?.isAdjusting == true
        let action: () -> Void = isPaused ? (startedEarlier?.onDone ?? {}) : isRunning ? onStop : onResume
        let label = isPaused
            ? String(localized: "Done, keep counting")
            : isRunning ? String(localized: "Stop") : String(localized: "Resume \(activity.category?.name ?? "")")
        return Button(action: action) {
            Image(systemName: isRunning && !isPaused ? "stop.fill" : "play.fill")
                .font(.system(size: 16, weight: .black))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isRunning ? color : Color(textOnCategoryHue: hue))
                .frame(width: 44, height: 44)
                .background(isRunning ? ink : color, in: .circle)
        }
        .buttonStyle(BouncyButtonStyle(pressedScale: 0.85))
        .accessibilityLabel(label)
        .matchedGeometryEffect(id: Part.button, in: parts)
        .transition(.scale(scale: 0.4).combined(with: .opacity))
    }

    /// Beside the clock: "Started earlier?" brings out "−5 min", which moves the start back five
    /// minutes a tap; once it has moved, "Undo" puts everything back.
    @ViewBuilder
    private func startedEarlierControls(_ startedEarlier: TodayFocusView.StartedEarlier, ink: Color) -> some View {
        // `quiet` is for the offer itself: a hint, not a call to action, so it shouldn't
        // compete with the clock.
        let chip = { (label: Text, quiet: Bool, action: @escaping () -> Void) in
            Button(action: action) {
                label
                    .font(Theme.rounded(.subheadline, weight: quiet ? .semibold : .bold))
                    .opacity(quiet ? 0.75 : 1)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .overlay(Capsule().strokeBorder(ink.opacity(quiet ? 0.3 : 1), lineWidth: quiet ? 1 : 2))
                    .contentShape(.capsule)
            }
            .buttonStyle(BouncyButtonStyle(pressedScale: 0.85))
            .fixedSize()
            .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
        }
        if !startedEarlier.isAdjusting {
            chip(Text("Started earlier?"), true, startedEarlier.onOpen)
        } else {
            HStack(spacing: 8) {
                // Undo on the far left, so −5 min stays put beside the clock once it appears.
                if startedEarlier.minutes > 0 {
                    chip(Text("\(Image(systemName: "arrow.uturn.backward")) Undo"), false, startedEarlier.onUndo)
                        .accessibilityLabel("Undo, start \(startedEarlier.minutes) minutes later again")
                }
                chip(Text("−5 min"), false, startedEarlier.onStepBack)
                    // Greyed out once 5 more minutes would reach past the previous activity.
                    .disabled(!startedEarlier.canStepBack)
                    .opacity(startedEarlier.canStepBack ? 1 : 0.35)
                    .accessibilityLabel("Started 5 more minutes earlier")
            }
        }
    }

    /// "3 sessions today", or "1 session today".
    private var sessionCount: String {
        let count = activity.entries.count
        return count == 1
            ? String(localized: "1 session today")
            : String(localized: "\(count) sessions today")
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

#Preview("Running") {
    @Previewable @State var expanded: Set<AnyHashable> = []
    let container = PreviewData.container
    let today = ((try? container.mainContext.fetch(FetchDescriptor<TimeEntry>())) ?? [])
        .filter { Calendar.current.isDateInToday($0.start) }
    TodayFocusView(
        entries: today,
        onResume: { _ in },
        onStop: {},
        onEdit: { _ in },
        onDelete: { _ in },
        expanded: $expanded
    )
    .background(Theme.background)
    .modelContainer(container)
}

#Preview("Just started") {
    @Previewable @State var expanded: Set<AnyHashable> = []
    @Previewable @State var adjusting = false
    @Previewable @State var minutes = 0
    let container = PreviewData.container
    let today = ((try? container.mainContext.fetch(FetchDescriptor<TimeEntry>())) ?? [])
        .filter { Calendar.current.isDateInToday($0.start) }
    TodayFocusView(
        entries: today,
        onResume: { _ in },
        onStop: {},
        onEdit: { _ in },
        onDelete: { _ in },
        expanded: $expanded,
        startedEarlier: .init(isAdjusting: adjusting, minutes: minutes, onOpen: { adjusting = true },
                              onStepBack: { minutes += 5 }, onUndo: { minutes = 0 }, onDone: { adjusting = false })
    )
    .background(Theme.background)
    .modelContainer(container)
}

#Preview("Moving the start back") {
    @Previewable @State var expanded: Set<AnyHashable> = []
    @Previewable @State var minutes = 10
    let container = PreviewData.container
    let today = ((try? container.mainContext.fetch(FetchDescriptor<TimeEntry>())) ?? [])
        .filter { Calendar.current.isDateInToday($0.start) }
    TodayFocusView(
        entries: today,
        onResume: { _ in },
        onStop: {},
        onEdit: { _ in },
        onDelete: { _ in },
        expanded: $expanded,
        startedEarlier: .init(isAdjusting: true, minutes: minutes, onOpen: {},
                              onStepBack: { minutes += 5 }, onUndo: { minutes = 0 }, onDone: {})
    )
    .background(Theme.background)
    .modelContainer(container)
}
