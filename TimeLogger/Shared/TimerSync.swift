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

        // The Live Activity shows the running activity, or after stopping, the last one
        // today so it can be picked back up from the Lock Screen.
        let startOfDay = Calendar.current.startOfDay(for: .now)
        let today = (try? context.fetch(FetchDescriptor<TimeEntry>(
            predicate: #Predicate { $0.start >= startOfDay || $0.end == nil }
        ))) ?? []
        let running = today.filter(\.isRunning).max { $0.start < $1.start }
        let shown = running ?? today.filter { !$0.isRunning }.max { ($0.end ?? $0.start) < ($1.end ?? $1.start) }
        let finishedToday = today
            .filter { !$0.isRunning && $0.category?.persistentModelID == shown?.category?.persistentModelID }
            .reduce(0) { $0 + $1.duration() }
        await LiveTimer.show(shown, isRunning: running != nil, finishedToday: finishedToday)
    }
}

#if canImport(ActivityKit)
/// What the Live Activity shows: the running activity and when its session started, or
/// after stopping, the last activity with a play button. The timer ticks on its own, so
/// the state only changes on start/stop.
nonisolated struct TimerActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        var name: String
        var emoji: String
        var hue: Double
        /// When the current session started (while running).
        var start: Date
        var isRunning: Bool
        /// Today's time in the activity's finished sessions (not counting a running one).
        var finishedToday: TimeInterval
        /// Whether the stopped state has its own close button: on a Mac, where the menu bar
        /// has no other way to dismiss it. Optional so states saved by earlier versions decode.
        var showsClose: Bool? = nil
    }
}

/// Starts, updates and ends the one Live Activity.
enum LiveTimer {
    /// Shows `entry`'s activity: running, or stopped and ready to resume. A stopped state only
    /// updates a Live Activity that's still up; if the user dismissed it, it comes back the
    /// next time something starts. With no entry, it ends.
    static func show(_ entry: TimeEntry?, isRunning: Bool, finishedToday: TimeInterval) async {
        // Dismissed or ended ones can't be updated; leave them to the system.
        let activities = Activity<TimerActivityAttributes>.activities.filter {
            $0.activityState == .active || $0.activityState == .stale
        }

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
            start: entry.start,
            isRunning: isRunning,
            finishedToday: finishedToday,
            showsClose: ProcessInfo.processInfo.isiOSAppOnMac
        )
        // A stopped activity only makes sense today; after midnight it's marked stale.
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now))
        let content = ActivityContent(state: state, staleDate: isRunning ? nil : midnight)

        if let current = activities.first {
            if current.content.state != state {
                await current.update(content)
            }
            // Normally there's only one; clean up any left over from a crash.
            for extra in activities.dropFirst() {
                await extra.end(nil, dismissalPolicy: .immediate)
            }
        } else if isRunning, ActivityAuthorizationInfo().areActivitiesEnabled {
            _ = try? Activity.request(attributes: TimerActivityAttributes(), content: content)
        }
    }

    /// Takes the Live Activity away (it comes back the next time something starts).
    static func close() async {
        for activity in Activity<TimerActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
#else
enum LiveTimer {
    static func show(_ entry: TimeEntry?, isRunning: Bool, finishedToday: TimeInterval) async {}
    static func close() async {}
}
#endif
