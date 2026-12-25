import Foundation
import SwiftData
import WidgetKit
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Keeps everything outside the app (widgets, Live Activity) in step with the running timer.
enum TimerSync {
    /// Call after anything that changes the running timer or today's entries:
    /// saves so widgets read fresh data, reloads them, and updates the Live Activity.
    static func timerChanged(in context: ModelContext) async {
        try? context.save()
        WidgetCenter.shared.reloadAllTimelines()
        let running = TimeLog.runningEntries(in: context).max { $0.start < $1.start }
        await LiveTimer.show(running)
    }
}

#if canImport(ActivityKit)
/// What the Live Activity shows: the running activity and when it started.
/// The timer itself ticks on its own, so the state only changes on start/stop.
nonisolated struct TimerActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        var name: String
        var emoji: String
        var hue: Double
        var start: Date
    }
}

/// Starts, updates and ends the one Live Activity for the running timer.
enum LiveTimer {
    static func show(_ entry: TimeEntry?) async {
        let activities = Activity<TimerActivityAttributes>.activities

        guard let entry else {
            for activity in activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            return
        }

        let state = TimerActivityAttributes.ContentState(
            name: entry.category?.name ?? String(localized: "Untitled"),
            emoji: entry.category?.emoji ?? "",
            hue: entry.category?.hue ?? 0,
            start: entry.start
        )
        let content = ActivityContent(state: state, staleDate: nil)

        if let current = activities.first {
            if current.content.state != state {
                await current.update(content)
            }
            // Normally there's only one; clean up any left over from a crash.
            for extra in activities.dropFirst() {
                await extra.end(nil, dismissalPolicy: .immediate)
            }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            _ = try? Activity.request(attributes: TimerActivityAttributes(), content: content)
        }
    }
}
#else
enum LiveTimer {
    static func show(_ entry: TimeEntry?) async {}
}
#endif
