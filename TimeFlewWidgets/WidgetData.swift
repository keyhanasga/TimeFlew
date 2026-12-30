import SwiftData
import SwiftUI
import WidgetKit

/// Everything the widgets show, read from the shared store in one go.
/// Plain values only, so a timeline entry never touches SwiftData objects.
nonisolated struct WidgetSnapshot: Sendable {
    nonisolated struct Running: Sendable {
        var name: String
        var emoji: String
        var hue: Double
        var start: Date

        var title: String { emoji.isEmpty ? name : "\(emoji) \(name)" }
    }

    /// One finished session today, for the day timeline.
    nonisolated struct Session: Sendable {
        var hue: Double
        var start: Date
        var end: Date
    }

    var running: Running?
    /// Today's finished time, per activity color.
    var finished: [Double: TimeInterval]
    /// Today's finished sessions, oldest first (clipped to today).
    var sessions: [Session] = []

    /// Today's total at `date`, counting the running timer up to then.
    func total(at date: Date) -> TimeInterval {
        finished.values.reduce(0, +) + runningDuration(at: date)
    }

    private func runningDuration(at date: Date) -> TimeInterval {
        guard let running else { return 0 }
        // Only the part of the running timer that falls on today counts.
        let startOfDay = Calendar.current.startOfDay(for: date)
        return max(0, date.timeIntervalSince(max(running.start, startOfDay)))
    }
}

extension WidgetSnapshot {
    /// Reads the current state with a fresh context, so changes the app saved since the
    /// last refresh are always picked up.
    @MainActor
    static func load(now: Date = .now) -> WidgetSnapshot {
        let context = ModelContext(AppStore.container)
        // Only today matters, plus a timer that may have started before midnight.
        let cutoff = Calendar.current.startOfDay(for: now)
        let entries = (try? context.fetch(FetchDescriptor<TimeEntry>(
            predicate: #Predicate { $0.start >= cutoff || $0.end == nil },
            sortBy: [SortDescriptor(\.start, order: .reverse)]
        ))) ?? []

        let runningEntry = entries.first { $0.isRunning }
        let running = runningEntry.map { entry in
            Running(
                name: entry.category?.name ?? String(localized: "Untitled"),
                emoji: entry.category?.emoji ?? "",
                hue: entry.category?.hue ?? 0,
                start: entry.start
            )
        }

        var finished: [Double: TimeInterval] = [:]
        var sessions: [Session] = []
        for entry in entries where !entry.isRunning && Calendar.current.isDate(entry.start, inSameDayAs: now) {
            let hue = entry.category?.hue ?? 0
            finished[hue, default: 0] += entry.duration(at: now)
            if let end = entry.end {
                sessions.append(Session(hue: hue, start: max(entry.start, cutoff), end: end))
            }
        }

        return WidgetSnapshot(
            running: running,
            finished: finished,
            sessions: sessions.sorted { $0.start < $1.start }
        )
    }

    /// Made-up data for the widget gallery and previews: a morning of work, email and gym,
    /// and coffee for the last 20 minutes.
    nonisolated static var sampleRunning: WidgetSnapshot {
        let now = Date.now
        func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }
        return WidgetSnapshot(
            running: Running(name: "Coffee", emoji: "☕️", hue: 1.0 / 12, start: ago(20)),
            finished: [0: 8_400, 7.0 / 12: 2_700, 4.0 / 12: 1_800],
            sessions: [
                Session(hue: 0, start: ago(300), end: ago(220)),
                Session(hue: 7.0 / 12, start: ago(210), end: ago(165)),
                Session(hue: 0, start: ago(160), end: ago(100)),
                Session(hue: 4.0 / 12, start: ago(70), end: ago(40)),
            ]
        )
    }

    nonisolated static var sampleIdle: WidgetSnapshot {
        var snapshot = sampleRunning
        snapshot.running = nil
        return snapshot
    }
}

nonisolated struct TimerEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

/// Shared by the Home Screen and Lock Screen widgets.
nonisolated struct TimerProvider: TimelineProvider {
    func placeholder(in context: Context) -> TimerEntry {
        TimerEntry(date: .now, snapshot: .sampleRunning)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (TimerEntry) -> Void) {
        if context.isPreview {
            completion(TimerEntry(date: .now, snapshot: .sampleRunning))
            return
        }
        Task { @MainActor in
            completion(TimerEntry(date: .now, snapshot: WidgetSnapshot.load()))
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<TimerEntry>) -> Void) {
        Task { @MainActor in
            let now = Date.now
            let snapshot = WidgetSnapshot.load(now: now)
            let calendar = Calendar.current
            let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now

            // The live timer ticks by itself, but today's total and the timeline only change
            // with new entries, so while something runs refresh them every 5 minutes.
            // Everything starts over at midnight. Starting or stopping reloads right away.
            // Idle, it still moves along hourly so the timeline's "now" stays roughly right.
            var dates = [now]
            let step: TimeInterval = snapshot.running != nil ? 300 : 3600
            for index in 1...24 {
                let date = now.addingTimeInterval(Double(index) * step)
                guard date < midnight else { break }
                dates.append(date)
            }
            let entries = dates.map { TimerEntry(date: $0, snapshot: snapshot) }
            let next = min(midnight, now.addingTimeInterval(24 * step))
            completion(Timeline(entries: entries, policy: .after(next)))
        }
    }
}
