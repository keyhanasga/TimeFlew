import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The timer on the Lock Screen and in the Dynamic Island. While running it ticks with a
/// stop button; after stopping it stays (until dismissed) with today's total and a play
/// button to pick the activity back up.
struct TimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            // Filled with the activity's color while running; once stopped, a plain card
            // like the app's stopped activities.
            let state = context.state
            FamilyAwareTimerView(state: state)
                .activityBackgroundTint(state.isRunning ? Color(categoryHue: state.hue) : Theme.card)
                .activitySystemActionForegroundColor(state.isRunning ? Color(textOnCategoryHue: state.hue) : Theme.ink)
        } dynamicIsland: { context in
            let state = context.state
            let color = Color(categoryHue: state.hue)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Badge(state: state, size: 52)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ActionButton(state: state, size: 52, inverted: true)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 0) {
                        Text(state.name)
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                        if state.isRunning {
                            Clock(state: state)
                                .font(.system(size: 30, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .multilineTextAlignment(.center)
                                .foregroundStyle(color)
                            if state.finishedToday > 0 {
                                Text("+ \(state.finishedToday.shortDuration) earlier today")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Text("Stopped · \(state.finishedToday.shortDuration) today")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } compactLeading: {
                Badge(state: state, size: 24)
            } compactTrailing: {
                CompactTrailing(state: state)
            } minimal: {
                Badge(state: state, size: 24)
            }
            .keylineTint(color)
        }
        // A layout of its own for Apple Watch's Smart Stack (and CarPlay). Its buttons run
        // on the iPhone, so the watch always shows exactly what the phone does.
        .supplementalActivityFamilies([.small])
    }
}

/// The Lock Screen card on iPhone; the compact watch card in the Smart Stack.
private struct FamilyAwareTimerView: View {
    let state: TimerActivityAttributes.ContentState
    @Environment(\.activityFamily) private var family

    var body: some View {
        switch family {
        case .small: WatchTimerView(state: state)
        default: LiveTimerView(state: state)
        }
    }
}

/// The watch's Smart Stack card: name on top, then the clock (or, once stopped, today's
/// total) beside a stop or play button. Filled with the activity's color while running.
private struct WatchTimerView: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(state.emoji.isEmpty ? state.name : "\(state.emoji) \(state.name)")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Clock(state: state)
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .opacity(state.isRunning ? 1 : 0.6)
                    if !state.isRunning {
                        Text("Stopped · today")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .opacity(0.75)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ActionButton(state: state, size: 40)
            }
        }
        .foregroundStyle(state.isRunning ? Color(textOnCategoryHue: state.hue) : Theme.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Also painted directly: the background tint alone can come out translucent.
        .background(state.isRunning ? Color(categoryHue: state.hue) : Theme.card)
    }
}

/// The session's ticking clock while running; today's total once stopped.
private struct Clock: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        if state.isRunning {
            Text(timerInterval: state.start...Date.distantFuture, countsDown: false)
        } else {
            Text(state.finishedToday.shortDuration)
        }
    }
}

/// The clock beside the Dynamic Island. Where the island is narrow (iPhone Duo's upright
/// island, landscape, several Live Activities) a clock would be cut off, so hours and
/// minutes stack instead.
private struct CompactTrailing: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        // Earlier systems have no narrow islands to worry about.
        if #available(iOS 27.0, *) {
            LimitedWidthAware {
                CompactClock(state: state)
            } limited: {
                StackedClock(state: state)
            }
        } else {
            CompactClock(state: state)
        }
    }
}

/// Picks between the full-width and the narrow version of a view.
@available(iOS 27.0, *)
private struct LimitedWidthAware<Full: View, Limited: View>: View {
    @ViewBuilder let full: Full
    @ViewBuilder let limited: Limited
    @Environment(\.isDynamicIslandLimitedInWidth) private var isLimitedInWidth

    var body: some View {
        if isLimitedInWidth { limited } else { full }
    }
}

/// Hours over minutes, for the narrow island:
///
///     01
///     ─
///     05
///
/// The system's live clock text only comes whole ("47:05", "01:05:05"), so each line shows
/// the same live clock through a window cropped to its part. Once stopped, today's total
/// in the same shape.
private struct StackedClock: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        VStack(spacing: 1) {
            if state.isRunning {
                hours
                divider
                minutes
            } else {
                let total = Int(state.finishedToday) / 60
                Text(verbatim: String(format: "%02d", total / 60))
                divider
                Text(verbatim: String(format: "%02d", total % 60))
            }
        }
        .font(.system(size: 13, weight: .heavy, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(Color(categoryHue: state.hue))
        .opacity(state.isRunning ? 1 : 0.6)
    }

    private var divider: some View {
        Capsule().frame(width: 12, height: 1.5).opacity(0.5)
    }

    /// The hours: whatever comes before ":mm:ss".
    private var hours: some View { window(hiding: ":00:00") }

    /// The minutes: the digits before ":ss".
    private var minutes: some View { window(hiding: ":00") }

    /// The live timer, right-aligned so the part before `hiding` lands in a two-digit
    /// window, and cropped to it. The timer doesn't pad ("5:12", "1:05:12"), so it runs
    /// from 100 hours earlier: "105:12" → "100:05:12", where the hours and minutes always
    /// come as two digits ("00", "05") and are still the session's own.
    private func window(hiding: String) -> some View {
        let paddedStart = state.start.addingTimeInterval(-100 * 3_600)
        return Text(verbatim: "00")
            .hidden()
            .overlay(alignment: Alignment(horizontal: .cropEdge, vertical: .center)) {
                ZStack(alignment: .trailing) {
                    // A live timer reserves more room than it draws, so it's pinned to the
                    // right of a frame rather than sized to fit.
                    Text(timerInterval: paddedStart...Date.distantFuture, countsDown: false)
                        .lineLimit(1)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 120, alignment: .trailing)
                    Text(verbatim: hiding)
                        .hidden()
                        .alignmentGuide(.cropEdge) { $0[.leading] }
                }
            }
            .clipped()
    }
}

private extension HorizontalAlignment {
    /// Where the visible part of a cropped timer ends.
    enum CropEdge: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.trailing] }
    }
    static let cropEdge = HorizontalAlignment(CropEdge.self)
}

private struct CompactClock: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        Group {
            if state.isRunning {
                Clock(state: state)
            } else {
                // Today's total, dimmed: same width as the clock, so the Mac menu bar
                // item doesn't shrink to a sliver when stopped.
                Text(state.finishedToday.compactDuration)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .opacity(0.6)
            }
        }
        .font(.system(size: 15, weight: .bold, design: .rounded))
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .frame(width: 56, alignment: .trailing)
        .foregroundStyle(Color(categoryHue: state.hue))
    }
}

/// Stop while running; play (starting the same activity again) once stopped.
private struct ActionButton: View {
    let state: TimerActivityAttributes.ContentState
    var size: CGFloat
    var inverted = false

    var body: some View {
        if state.isRunning {
            StopButton(hue: state.hue, size: size, inverted: inverted)
        } else {
            // The activity's color, like the play buttons on the app's cards.
            let accent = Color(categoryHue: state.hue)
            Button(intent: StartActivityIntent(name: state.name)) {
                Image(systemName: "play.fill")
                    .font(.system(size: size * 0.36, weight: .black))
                    .foregroundStyle(inverted ? Color(white: 0.1) : Color(textOnCategoryHue: state.hue))
                    .frame(width: size, height: size)
                    .background(accent, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Resume \(state.name)")
        }
    }
}

/// The activity's emoji, or a dot in its color when it has none.
private struct Badge: View {
    let state: TimerActivityAttributes.ContentState
    let size: CGFloat

    var body: some View {
        if state.emoji.isEmpty {
            Circle()
                .fill(Color(categoryHue: state.hue))
                .frame(width: size * 0.5, height: size * 0.5)
                .frame(width: size, height: size)
        } else {
            Text(state.emoji)
                .font(.system(size: size * 0.75))
                .frame(width: size, height: size)
        }
    }
}

/// The Lock Screen presentation: a mini version of the app's activity card.
private struct LiveTimerView: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                // What it is: emoji and name.
                Text(state.emoji.isEmpty ? state.name : "\(state.emoji) \(state.name)")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                // The same three lines running or stopped, so the view keeps its size: once
                // stopped, the clock freezes on today's total, dimmed.
                Group {
                    if state.isRunning {
                        Clock(state: state)
                    } else {
                        // A paused timer rather than plain text: a timer reserves room to keep
                        // counting, and the Mac sizes the panel to it, so this matches the
                        // running width.
                        let origin = Date(timeIntervalSinceReferenceDate: 0)
                        Text(
                            timerInterval: origin...Date.distantFuture,
                            pauseTime: origin.addingTimeInterval(state.finishedToday),
                            countsDown: false
                        )
                        .opacity(0.6)
                    }
                }
                .font(.system(size: 38, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)

                Group {
                    if state.isRunning {
                        if state.finishedToday > 0 {
                            Text("+ \(state.finishedToday.shortDuration) earlier today")
                        }
                    } else {
                        Label("Stopped · today", systemImage: "pause.fill")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .opacity(0.75)
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                if !state.isRunning, state.showsClose == true {
                    // A quieter sibling of the play button.
                    Button(intent: CloseLiveActivityIntent()) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .black))
                            .foregroundStyle(Theme.ink.opacity(0.6))
                            .frame(width: 40, height: 40)
                            .background(Theme.ink.opacity(0.1), in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }
                ActionButton(state: state, size: 60)
            }
        }
        // Same height running or stopped, so the button stays put between taps.
        .frame(minHeight: 92)
        .foregroundStyle(state.isRunning ? Color(textOnCategoryHue: state.hue) : Theme.ink)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        // Also painted directly: the background tint alone can come out translucent.
        .background(state.isRunning ? Color(categoryHue: state.hue) : Theme.card)
    }
}

extension TimerActivityAttributes.ContentState {
    static let sample = TimerActivityAttributes.ContentState(
        name: "Coffee", emoji: "☕️", hue: 1.0 / 12, start: .now.addingTimeInterval(-1_200),
        isRunning: true, finishedToday: 1_500
    )
    static let sampleNoEmoji = TimerActivityAttributes.ContentState(
        name: "Deep work", emoji: "", hue: 9.0 / 12, start: .now.addingTimeInterval(-5_400),
        isRunning: true, finishedToday: 0
    )
    static let sampleStopped = TimerActivityAttributes.ContentState(
        name: "Coffee", emoji: "☕️", hue: 1.0 / 12, start: .now.addingTimeInterval(-3_600),
        isRunning: false, finishedToday: 2_700, showsClose: true
    )
}

#Preview("Lock Screen", as: .content, using: TimerActivityAttributes()) {
    TimerLiveActivity()
} contentStates: {
    TimerActivityAttributes.ContentState.sample
    TimerActivityAttributes.ContentState.sampleStopped
    TimerActivityAttributes.ContentState.sampleNoEmoji
}

#Preview("Island expanded", as: .dynamicIsland(.expanded), using: TimerActivityAttributes()) {
    TimerLiveActivity()
} contentStates: {
    TimerActivityAttributes.ContentState.sample
    TimerActivityAttributes.ContentState.sampleStopped
}

#Preview("Island compact", as: .dynamicIsland(.compact), using: TimerActivityAttributes()) {
    TimerLiveActivity()
} contentStates: {
    TimerActivityAttributes.ContentState.sample
    TimerActivityAttributes.ContentState.sampleStopped
    TimerActivityAttributes.ContentState.sampleNoEmoji
}
