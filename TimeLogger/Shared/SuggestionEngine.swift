import Foundation

/// One past use of a category, stripped down to what ranking needs.
/// Generic over the key so the engine can be tested without SwiftData.
struct UsageRecord<Key: Hashable> {
    let key: Key
    let start: Date
    let end: Date?
}

/// Ranks categories so the one you most likely want is first.
///
/// The score combines:
/// - **Just switched away**: the category whose entry ended most recently gets a
///   large boost, so after switching from "Work" to "Lunch", "Work" is first.
/// - **Recency**: how recently it was used at all.
/// - **Frequency**: how often it's used, with old usage fading out (2-week half-life).
/// - **Time of day**: how often it's used around this time, with a bonus for the same weekday.
enum SuggestionEngine {
    static let halfLifeDays = 14.0
    static let timeOfDayWindowHours = 2.0
    static let justSwitchedWindow: TimeInterval = 12 * 3600

    static func scores<Key: Hashable>(
        for records: [UsageRecord<Key>],
        now: Date,
        calendar: Calendar = .current
    ) -> [Key: Double] {
        var frequency: [Key: Double] = [:]
        var timeOfDay: [Key: Double] = [:]
        var lastUsed: [Key: Date] = [:]

        let nowMinute = minuteOfDay(now, calendar)
        let nowWeekday = calendar.component(.weekday, from: now)

        for record in records {
            let ageDays = max(0, now.timeIntervalSince(record.start)) / 86_400
            let decay = pow(0.5, ageDays / halfLifeDays)
            frequency[record.key, default: 0] += decay

            // Circular distance in hours between the entry's start and now.
            let diff = abs(minuteOfDay(record.start, calendar) - nowMinute)
            let hours = Double(min(diff, 1440 - diff)) / 60
            if hours < timeOfDayWindowHours {
                let sameWeekday = calendar.component(.weekday, from: record.start) == nowWeekday
                let closeness = 1 - hours / timeOfDayWindowHours
                timeOfDay[record.key, default: 0] += decay * closeness * (sameWeekday ? 1.5 : 1)
            }

            let used = record.end ?? now
            if used > lastUsed[record.key] ?? .distantPast {
                lastUsed[record.key] = used
            }
        }

        let maxFrequency = frequency.values.max() ?? 1
        let maxTimeOfDay = timeOfDay.values.max() ?? 1

        // The category you most recently stopped (e.g. switched away from).
        let justSwitched = records
            .filter { $0.end != nil }
            .max { ($0.end ?? .distantPast) < ($1.end ?? .distantPast) }
            .flatMap { record -> Key? in
                guard let end = record.end, now.timeIntervalSince(end) < justSwitchedWindow else { return nil }
                return record.key
            }

        var result: [Key: Double] = [:]
        for (key, freq) in frequency {
            let hoursSince = max(0, now.timeIntervalSince(lastUsed[key] ?? .distantPast)) / 3600
            var score = freq / maxFrequency
                + 1.5 * (timeOfDay[key] ?? 0) / maxTimeOfDay
                + exp(-hoursSince / 12)
            if key == justSwitched { score += 5 }
            result[key] = score
        }
        return result
    }

    /// How well a category name matches what's typed. Lower is better, `nil` means no match.
    /// 0 = exact, 1 = starts with, 2 = a word starts with, 3 = contains.
    static func matchRank(name: String, query: String) -> Int? {
        let n = normalize(name)
        let q = normalize(query)
        guard !q.isEmpty else { return 3 }
        if n == q { return 0 }
        if n.hasPrefix(q) { return 1 }
        let words = n.split { !$0.isLetter && !$0.isNumber }
        if words.contains(where: { $0.hasPrefix(q) }) { return 2 }
        if n.contains(q) { return 3 }
        return nil
    }

    /// Case- and accent-insensitive form used for matching and de-duplicating names.
    static func normalize(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }

    private static func minuteOfDay(_ date: Date, _ calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}
