import Foundation
import SwiftData

extension String {
    /// "gym" → "Gym", "deep work" → "Deep work". Leaves the rest of the text as typed.
    var capitalizingFirstLetter: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}

/// All the actions that change logged time. Shared so a future Watch or Mac app
/// behaves the same way as the iPhone app.
enum TimeLog {
    /// How long after stopping a timer it can still be resumed with one tap.
    static let resumeWindow: TimeInterval = 5

    /// Returns the category with this name (ignoring case and accents), creating it
    /// with an automatically chosen color if it doesn't exist. Returns `nil` for blank names.
    @discardableResult
    static func category(named rawName: String, in context: ModelContext) -> LogCategory? {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }

        let all = (try? context.fetch(FetchDescriptor<LogCategory>())) ?? []
        let key = SuggestionEngine.normalize(name)
        if let existing = all.first(where: { SuggestionEngine.normalize($0.name) == key }) {
            // Using a deleted activity's name again brings it back, history and all.
            existing.isArchived = false
            return existing
        }

        let category = LogCategory(
            name: name.capitalizingFirstLetter,
            hue: CategoryPalette.nextHue(avoiding: all.map(\.hue))
        )
        context.insert(category)
        return category
    }

    /// Capitalizes names saved before capitalization was applied on creation. Cheap and idempotent.
    static func capitalizeExistingNames(in context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<LogCategory>())) ?? []
        for category in all where category.name != category.name.capitalizingFirstLetter {
            category.name = category.name.capitalizingFirstLetter
        }
    }

    /// Starts a timer for `category`, stopping whatever was running first.
    @discardableResult
    static func start(_ category: LogCategory, at date: Date = .now, in context: ModelContext) -> TimeEntry {
        stopRunning(at: date, in: context)
        let entry = TimeEntry(category: category, start: date)
        context.insert(entry)
        return entry
    }

    /// Stops every running timer (normally there's at most one, but sync can produce more).
    static func stopRunning(at date: Date = .now, in context: ModelContext) {
        for entry in runningEntries(in: context) {
            stop(entry, at: date, in: context)
        }
    }

    static func stop(_ entry: TimeEntry, at date: Date = .now, in context: ModelContext) {
        entry.end = date
    }

    /// Puts a just-stopped entry back into the running state, as if it was never stopped.
    static func resume(_ entry: TimeEntry, in context: ModelContext) {
        stopRunning(in: context)
        entry.end = nil
    }

    /// Finished entries that started before `entry`, latest-ending first.
    static func earlier(than entry: TimeEntry, in context: ModelContext) -> [TimeEntry] {
        // Filtered here rather than in a predicate, so just-made, unsaved changes count too.
        ((try? context.fetch(FetchDescriptor<TimeEntry>())) ?? [])
            .filter { $0 !== entry && !$0.isDeleted && $0.end != nil && $0.start < entry.start }
            .sorted { ($0.end ?? .distantPast) > ($1.end ?? .distantPast) }
    }

    /// How far back `entry` can start: no earlier than midnight, nor than the start of the
    /// last real entry before it (whose end gets pushed back along the way). Entries of under
    /// a minute in between, usually a mis-tap, don't stop it; they get swallowed.
    static func earliestStart(for entry: TimeEntry, in context: ModelContext) -> Date {
        let midnight = Calendar.current.startOfDay(for: entry.start)
        let lastReal = earlier(than: entry, in: context).first { $0.duration() >= 60 }
        return max(midnight, lastReal?.start ?? midnight)
    }

    /// Moves `entry`'s start back by `interval` (as far as `earliestStart` allows). Any gap
    /// before it fills first; past that, earlier entries end sooner, so nothing overlaps.
    /// One left with no time at all stays (so it can be undone) until `removeEmpty` clears it.
    static func backdate(_ entry: TimeEntry, by interval: TimeInterval, in context: ModelContext) {
        let newStart = max(entry.start.addingTimeInterval(-interval), earliestStart(for: entry, in: context))
        guard newStart < entry.start else { return }
        for other in earlier(than: entry, in: context) {
            guard let end = other.end, end > newStart else { break }
            other.end = max(newStart, other.start)
        }
        entry.start = newStart
    }

    /// Deletes those of `entries` left with no time at all, e.g. by `backdate`.
    static func removeEmpty(_ entries: [TimeEntry], in context: ModelContext) {
        for entry in entries where !entry.isDeleted {
            if let end = entry.end, end <= entry.start {
                context.delete(entry)
            }
        }
    }

    /// Deletes an entry. Its activity stays, even with nothing logged under it;
    /// activities are only removed from the Activities screen.
    static func delete(_ entry: TimeEntry, in context: ModelContext) {
        context.delete(entry)
    }

    /// Takes an activity out of the lists without touching its history (stopping it first
    /// if it's running). Nothing logged under it is lost.
    static func archive(_ category: LogCategory, in context: ModelContext) {
        for entry in runningEntries(in: context)
        where entry.category?.persistentModelID == category.persistentModelID {
            stop(entry, in: context)
        }
        if (category.entries ?? []).isEmpty {
            // No history to keep.
            context.delete(category)
        } else {
            category.isArchived = true
        }
    }

    static func runningEntries(in context: ModelContext) -> [TimeEntry] {
        let descriptor = FetchDescriptor<TimeEntry>(predicate: #Predicate { $0.end == nil })
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Categories ranked for the suggestion chips, filtered by what's typed.
    /// The currently running category is left out since it's already on screen.
    static func suggestions(
        categories: [LogCategory],
        entries: [TimeEntry],
        query: String,
        excluding running: LogCategory? = nil,
        now: Date = .now
    ) -> [LogCategory] {
        let records = entries.compactMap { entry -> UsageRecord<PersistentIdentifier>? in
            guard let category = entry.category else { return nil }
            return UsageRecord(key: category.persistentModelID, start: entry.start, end: entry.end)
        }
        let scores = SuggestionEngine.scores(for: records, now: now)

        let candidates = categories.compactMap { category -> (LogCategory, Int, Double)? in
            guard !category.isArchived,
                  category.persistentModelID != running?.persistentModelID,
                  let rank = SuggestionEngine.matchRank(name: category.name, query: query)
            else { return nil }
            return (category, rank, scores[category.persistentModelID] ?? 0)
        }

        return candidates
            .sorted { a, b in
                if a.1 != b.1 { return a.1 < b.1 }
                if a.2 != b.2 { return a.2 > b.2 }
                return a.0.name.localizedStandardCompare(b.0.name) == .orderedAscending
            }
            .map(\.0)
    }
}
