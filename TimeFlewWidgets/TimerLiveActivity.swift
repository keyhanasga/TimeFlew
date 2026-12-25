import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The running timer on the Lock Screen and in the Dynamic Island, with a stop button.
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
                    StopButton(hue: state.hue, size: 52, inverted: true)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 0) {
                        Text(state.name)
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                        Text(timerInterval: state.start...Date.distantFuture, countsDown: false)
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .multilineTextAlignment(.center)
                            .foregroundStyle(color)
                    }
                }
            } compactLeading: {
                Badge(state: state, size: 24)
            } compactTrailing: {
                Text(timerInterval: state.start...Date.distantFuture, countsDown: false)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 56)
                    .foregroundStyle(color)
            } minimal: {
                Badge(state: state, size: 24)
            }
            .keylineTint(color)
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

/// The Lock Screen presentation: a mini version of the app's running card.
private struct LiveTimerView: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    NowLabel()
                    if !state.emoji.isEmpty {
                        Text(state.emoji).font(.system(size: 15))
                    }
                }
                Text(state.name)
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(timerInterval: state.start...Date.distantFuture, countsDown: false)
                    .font(.system(size: 38, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            StopButton(hue: state.hue, size: 60)
        }
        .foregroundStyle(Color(textOnCategoryHue: state.hue))
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        // Also painted directly: the background tint alone can come out translucent.
        .background(Color(categoryHue: state.hue))
    }
}

extension TimerActivityAttributes.ContentState {
    static let sample = TimerActivityAttributes.ContentState(
        name: "Coffee", emoji: "☕️", hue: 1.0 / 12, start: .now.addingTimeInterval(-1_200)
    )
    static let sampleNoEmoji = TimerActivityAttributes.ContentState(
        name: "Deep work", emoji: "", hue: 9.0 / 12, start: .now.addingTimeInterval(-5_400)
    )
}

#Preview("Lock Screen", as: .content, using: TimerActivityAttributes()) {
    TimerLiveActivity()
} contentStates: {
    TimerActivityAttributes.ContentState.sample
    TimerActivityAttributes.ContentState.sampleNoEmoji
}

#Preview("Island expanded", as: .dynamicIsland(.expanded), using: TimerActivityAttributes()) {
    TimerLiveActivity()
} contentStates: {
    TimerActivityAttributes.ContentState.sample
}

#Preview("Island compact", as: .dynamicIsland(.compact), using: TimerActivityAttributes()) {
    TimerLiveActivity()
} contentStates: {
    TimerActivityAttributes.ContentState.sample
}
