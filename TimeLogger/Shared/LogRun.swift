import Foundation
import SwiftData

/// Back-to-back entries of the same activity, shown as one item.
/// The entries stay separate in storage; this only groups them for display
/// (and later for analytics). Gaps between the parts are not counted.
struct LogRun: Identifiable {
    /// Oldest first. Never empty.
    let entries: [TimeEntry]

    /// The first part's ID, so the run keeps its identity when more parts are added.
    var id: PersistentIdentifier { entries[0].persistentModelID }
    var latest: TimeEntry { entries[entries.count - 1] }
    var category: LogCategory? { latest.category }
    var start: Date { entries[0].start }
    var end: Date? { latest.end }
    var isMerged: Bool { entries.count > 1 }

    /// Sum of the parts' durations (gaps excluded).
    func duration(at now: Date = .now) -> TimeInterval {
        entries.reduce(0) { $0 + $1.duration(at: now) }
    }

    func contains(_ id: PersistentIdentifier?) -> Bool {
        guard let id else { return false }
        return entries.contains { $0.persistentModelID == id }
    }

    /// Groups entries into runs of consecutive same-activity entries.
    /// Accepts entries in any order; returns runs newest first.
    static func group(_ entries: [TimeEntry]) -> [LogRun] {
        var runs: [[TimeEntry]] = []
        for entry in entries.sorted(by: { $0.start < $1.start }) {
            if let lastRun = runs.last,
               let previous = lastRun.last?.category?.persistentModelID,
               previous == entry.category?.persistentModelID {
                runs[runs.count - 1].append(entry)
            } else {
                runs.append([entry])
            }
        }
        return runs.reversed().map(LogRun.init)
    }
}
