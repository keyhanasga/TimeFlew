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

        // (name, days ago, start hour, end hour)
        let finished: [(String, Int, Double, Double)] = [
            ("Run", 0, 7, 7.6), ("Coffee", 0, 7.75, 8.1), ("Deep work", 0, 8.5, 11.25),
            ("Email", 0, 11.25, 11.7), ("Lunch", 0, 12, 12.8), ("Meetings", 0, 13, 14.2),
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
            // Today's entries must end before the running timer started.
            guard end < now.addingTimeInterval(-50 * 60) else { continue }
            context.insert(TimeEntry(category: category(name), start: start, end: end))
        }

        // Running for 47 minutes.
        context.insert(TimeEntry(category: category("Design"), start: now.addingTimeInterval(-47 * 60)))
        try? context.save()
    }
}
#endif
