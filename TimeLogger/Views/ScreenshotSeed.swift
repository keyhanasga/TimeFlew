#if DEBUG
import Foundation
import SwiftData

/// Fills the store with a believable day for App Store screenshots.
/// Debug builds only: launch with `-seedScreenshots YES` (e.g. `simctl launch … -seedScreenshots YES`).
/// It replaces everything in the store, so only use it on a simulator.
enum ScreenshotSeed {
    static var isRequested: Bool {
        UserDefaults.standard.bool(forKey: "seedScreenshots")
    }

    static func run(in context: ModelContext) {
        try? context.delete(model: TimeEntry.self)
        try? context.delete(model: LogCategory.self)

        let emoji = [
            "Design": "🎨", "Deep work": "💻", "Coffee": "☕️", "Email": "📧", "Lunch": "🥗",
            "Meetings": "🗣️", "Run": "🏃", "Gym": "🏋️", "Reading": "📚", "Guitar": "🎸", "Cooking": "🍳",
        ]
        func category(_ name: String) -> LogCategory? {
            let category = TimeLog.category(named: name, in: context)
            category?.emoji = emoji[name] ?? ""
            return category
        }

        let calendar = Calendar.current
        let now = Date.now
        let today = calendar.startOfDay(for: now)

        // Today, counted back from now so the day looks full at any time of day:
        // (name, minutes before the running timer started, duration in minutes).
        let todayEntries: [(String, Double, Double)] = [
            ("Meetings", 5, 40), ("Email", 50, 20), ("Deep work", 75, 95),
            ("Coffee", 175, 18), ("Run", 200, 32),
        ]
        let runningStart = now.addingTimeInterval(-47 * 60)
        for (name, gapEnd, minutes) in todayEntries {
            let end = runningStart.addingTimeInterval(-gapEnd * 60)
            context.insert(TimeEntry(category: category(name), start: end.addingTimeInterval(-minutes * 60), end: end))
        }

        // Earlier days at fixed times: (name, days ago, start hour, end hour)
        let finished: [(String, Int, Double, Double)] = [
            ("Coffee", 1, 8, 8.3), ("Deep work", 1, 9, 12.5), ("Lunch", 1, 12.5, 13.2),
            ("Design", 1, 13.5, 17), ("Gym", 1, 18, 19.2), ("Reading", 1, 21.5, 22.5),
            ("Coffee", 2, 8.2, 8.5), ("Email", 2, 8.5, 9.2), ("Meetings", 2, 9.5, 11),
            ("Design", 2, 11, 12.4), ("Cooking", 2, 18.5, 19.4), ("Guitar", 2, 20, 21),
            ("Run", 3, 7, 7.7), ("Deep work", 3, 9, 13), ("Reading", 3, 21, 22),
        ]
        for (name, daysAgo, startHour, endHour) in finished {
            guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: today) else { continue }
            let start = day.addingTimeInterval(startHour * 3600)
            let end = day.addingTimeInterval(endHour * 3600)
            context.insert(TimeEntry(category: category(name), start: start, end: end))
        }

        // Running for 47 minutes.
        context.insert(TimeEntry(category: category("Design"), start: runningStart))
        try? context.save()
    }
}
#endif
