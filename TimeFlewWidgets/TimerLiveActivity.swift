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
            LiveTimerView(state: context.state)
                .activityBackgroundTint(Color(categoryHue: context.state.hue))
                .activitySystemActionForegroundColor(Color(textOnCategoryHue: context.state.hue))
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
                Group {
                    if state.isRunning {
                        Clock(state: state)
                    } else {
                        Image(systemName: "pause.fill")
                    }
                }
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .frame(width: state.isRunning ? 56 : nil)
                .foregroundStyle(color)
            } minimal: {
                Badge(state: state, size: 24)
            }
            .keylineTint(color)
        }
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

/// Stop while running; play (starting the same activity again) once stopped.
private struct ActionButton: View {
    let state: TimerActivityAttributes.ContentState
    var size: CGFloat
    var inverted = false

    var body: some View {
        if state.isRunning {
            StopButton(hue: state.hue, size: size, inverted: inverted)
        } else {
            let ring = Color(textOnCategoryHue: state.hue)
            let accent = Color(categoryHue: state.hue)
            Button(intent: StartActivityIntent(name: state.name)) {
                Image(systemName: "play.fill")
                    .font(.system(size: size * 0.36, weight: .black))
                    .foregroundStyle(inverted ? Color(white: 0.1) : accent)
                    .frame(width: size, height: size)
                    .background(inverted ? accent : ring, in: .circle)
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

                if state.isRunning {
                    // Only a counting clock gets the big type.
                    Clock(state: state)
                        .font(.system(size: 38, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if state.finishedToday > 0 {
                        Text("+ \(state.finishedToday.shortDuration) earlier today")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .opacity(0.75)
                            .lineLimit(1)
                    }
                } else {
                    Label("Stopped · \(state.finishedToday.shortDuration) today", systemImage: "pause.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .opacity(0.8)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ActionButton(state: state, size: 60)
        }
        // Same height running or stopped, so the button stays put between taps.
        .frame(minHeight: 92)
        .foregroundStyle(Color(textOnCategoryHue: state.hue))
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        // Also painted directly: the background tint alone can come out translucent.
        .background(Color(categoryHue: state.hue))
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
        isRunning: false, finishedToday: 2_700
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
}
