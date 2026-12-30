import Foundation
import SwiftData

// Shared, platform-agnostic data model.
// CloudKit sync rules for SwiftData: every property needs a default value or must be
// optional, relationships must be optional, and unique constraints aren't allowed.

/// A category of time ("Work", "Gym", "Reading"). Created on the fly the first
/// time someone types a new name.
@Model
final class LogCategory {
    var name: String = ""
    /// Hue in `0..<1`. Stored as a plain number so any platform can render it.
    var hue: Double = 0
    /// A single emoji picked by the on-device model; empty when none was picked
    /// (e.g. on devices without Apple Intelligence).
    var emoji: String = ""
    var createdAt: Date = Date.now
    /// Deleted from the activities list: no longer suggested, but kept (with its name and
    /// color) so the history logged under it stays intact. Using the name again brings it back.
    var isArchived: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \TimeEntry.category)
    var entries: [TimeEntry]? = []

    init(name: String, hue: Double) {
        self.name = name
        self.hue = hue
        self.createdAt = .now
    }

    /// The name as shown on screen: "🏋️ Gym", or just "Gym" without an emoji.
    /// Use `name` for matching, editing and accessibility labels.
    var displayName: String {
        emoji.isEmpty ? name : "\(emoji) \(name)"
    }
}

/// One block of time. An entry with no `end` is the running timer.
@Model
final class TimeEntry {
    var start: Date = Date.now
    var end: Date?
    var note: String = ""
    var category: LogCategory?

    init(category: LogCategory?, start: Date, end: Date? = nil, note: String = "") {
        self.category = category
        self.start = start
        self.end = end
        self.note = note
    }

    var isRunning: Bool { end == nil }

    func duration(at now: Date = .now) -> TimeInterval {
        max(0, (end ?? now).timeIntervalSince(start))
    }
}
