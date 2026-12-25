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

    nonisolated struct Pill: Sendable, Identifiable {
        var name: String
        var emoji: String
        var hue: Double
        var id: String { name }

        var title: String { emoji.isEmpty ? name : "\(emoji) \(name)" }
    }

    var running: Running?
    /// Today's finished time, per activity color.
    var finished: [Double: TimeInterval]
    /// Top suggestions to start with one tap (the running activity left out).
    var pills: [Pill]

    /// Today's total at `date`, counting the running timer up to then.
    func total(at date: Date) -> TimeInterval {
        finished.values.reduce(0, +) + runningDuration(at: date)
    }

    /// Today's time per color at `date`, biggest first, for the day bar.
    func segments(at date: Date) -> [(hue: Double, duration: TimeInterval)] {
        var totals = finished
        if let running {
            totals[running.hue, default: 0] += runningDuration(at: date)
        }
        return totals
            .map { (hue: $0.key, duration: $0.value) }
            .filter { $0.duration > 0 }
            .sorted { $0.duration > $1.duration }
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
        // A couple of months of history is plenty for ranking suggestions.
        let cutoff = Calendar.current.date(byAdding: .day, value: -60, to: now) ?? now
        let entries = (try? context.fetch(FetchDescriptor<TimeEntry>(
            predicate: #Predicate { $0.start >= cutoff || $0.end == nil },
            sortBy: [SortDescriptor(\.start, order: .reverse)]
        ))) ?? []
        let categories = (try? context.fetch(FetchDescriptor<LogCategory>())) ?? []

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
        for entry in entries where !entry.isRunning && Calendar.current.isDate(entry.start, inSameDayAs: now) {
            finished[entry.category?.hue ?? 0, default: 0] += entry.duration(at: now)
        }

        let pills = TimeLog.suggestions(
            categories: categories,
            entries: entries,
            query: "",
            excluding: runningEntry?.category,
            now: now
        )
        .prefix(6)
        .map { Pill(name: $0.name, emoji: $0.emoji, hue: $0.hue) }

        return WidgetSnapshot(running: running, finished: finished, pills: Array(pills))
    }

    /// Made-up data for the widget gallery and previews.
    nonisolated static let sampleRunning = WidgetSnapshot(
        running: Running(name: "Coffee", emoji: "☕️", hue: 1.0 / 12, start: .now.addingTimeInterval(-1_200)),
        finished: [0: 8_400, 7.0 / 12: 2_700, 4.0 / 12: 1_800],
        pills: [
            Pill(name: "Work", emoji: "💻", hue: 0),
            Pill(name: "Gym", emoji: "🏋️", hue: 4.0 / 12),
            Pill(name: "Reading", emoji: "📚", hue: 9.0 / 12),
            Pill(name: "Email", emoji: "📧", hue: 7.0 / 12),
            Pill(name: "Walk", emoji: "🚶", hue: 10.0 / 12),
            Pill(name: "Cooking", emoji: "🍳", hue: 2.0 / 12),
        ]
    )

    nonisolated static let sampleIdle = WidgetSnapshot(
        running: nil,
        finished: sampleRunning.finished,
        pills: [Pill(name: "Coffee", emoji: "☕️", hue: 1.0 / 12)] + sampleRunning.pills.prefix(5)
    )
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

            // The live timer ticks by itself, but today's total and the day bar only change
            // with new entries, so while something runs refresh them every 5 minutes.
            // Everything starts over at midnight. Starting or stopping reloads right away.
            var dates = [now]
            if snapshot.running != nil {
                for step in 1...24 {
                    let date = now.addingTimeInterval(Double(step) * 300)
                    guard date < midnight else { break }
                    dates.append(date)
                }
            }
            let entries = dates.map { TimerEntry(date: $0, snapshot: snapshot) }
            let next = snapshot.running == nil ? midnight : min(midnight, now.addingTimeInterval(2 * 3600))
            completion(Timeline(entries: entries, policy: .after(next)))
        }
    }
}
