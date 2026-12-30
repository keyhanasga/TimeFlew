import Foundation
import SwiftData

/// In-memory sample data for SwiftUI previews.
enum PreviewData {
    static let container = makeContainer(withRunningTimer: true)
    static let idleContainer = makeContainer(withRunningTimer: false)

    /// Right after onboarding: a few activities picked, nothing logged yet.
    static let newUserContainer = onboarded([("Work", "💼"), ("Exercise", "🏃"), ("Reading", "📖"), ("Break", "☕️")])

    /// Right after onboarding with just two activities, which fit on one line.
    static let twoActivitiesContainer = onboarded([("Chores", "🧹"), ("Family", "👨‍👩‍👧")])

    private static func onboarded(_ activities: [(String, String)]) -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        do {
            let container = try ModelContainer(for: LogCategory.self, TimeEntry.self, configurations: config)
            for (name, emoji) in activities {
                TimeLog.category(named: name, in: container.mainContext)?.emoji = emoji
            }
            return container
        } catch {
            fatalError("Failed to create preview container: \(error)")
        }
    }

    static func makeContainer(withRunningTimer: Bool) -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        do {
            let container = try ModelContainer(for: LogCategory.self, TimeEntry.self, configurations: config)
            let context = container.mainContext
            let now = Date.now
            let samples: [(String, Double, Double)] = [
                ("Work", 26, 24), ("Lunch", 24, 23.5), ("Gym", 48, 47), ("Reading", 30, 29),
                ("Email", 50, 49.5), ("Walk", 52, 51), ("Cooking", 54, 53),
            ]
            for (name, hoursAgoStart, hoursAgoEnd) in samples {
                guard let category = TimeLog.category(named: name, in: context) else { continue }
                context.insert(TimeEntry(
                    category: category,
                    start: now.addingTimeInterval(-hoursAgoStart * 3600),
                    end: now.addingTimeInterval(-hoursAgoEnd * 3600)
                ))
            }
            if let work = TimeLog.category(named: "Work", in: context) {
                context.insert(TimeEntry(category: work, start: now.addingTimeInterval(-3 * 3600), end: now.addingTimeInterval(-2400)))
            }
            if withRunningTimer, let coffee = TimeLog.category(named: "Coffee", in: context) {
                // Preset, so the card shows an emoji even where the on-device model isn't available.
                coffee.emoji = "☕️"
                context.insert(TimeEntry(category: coffee, start: now.addingTimeInterval(-1200), note: "With Sam"))
            }
            return container
        } catch {
            fatalError("Failed to create preview container: \(error)")
        }
    }
}
