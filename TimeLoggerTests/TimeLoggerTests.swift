import Foundation
import SwiftData
import Testing
@testable import TimeLogger

struct SuggestionEngineTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func hoursAgo(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }

    @Test func matchRankPrefersExactThenPrefixThenWordThenContains() {
        #expect(SuggestionEngine.matchRank(name: "Gym", query: "gym") == 0)
        #expect(SuggestionEngine.matchRank(name: "Gym", query: "gy") == 1)
        #expect(SuggestionEngine.matchRank(name: "Deep work", query: "wo") == 2)
        #expect(SuggestionEngine.matchRank(name: "Homework", query: "work") == 3)
        #expect(SuggestionEngine.matchRank(name: "Gym", query: "run") == nil)
        #expect(SuggestionEngine.matchRank(name: "Café", query: "cafe") == 0)
    }

    @Test func justSwitchedCategoryRanksFirst() {
        // "Work" is used far more, but "Lunch" was just stopped.
        var records = (1...20).map { day in
            UsageRecord(key: "Work", start: hoursAgo(Double(day) * 24 + 5), end: hoursAgo(Double(day) * 24 + 1))
        }
        records.append(UsageRecord(key: "Lunch", start: hoursAgo(1.5), end: hoursAgo(0.5)))

        let scores = SuggestionEngine.scores(for: records, now: now, calendar: calendar)
        #expect((scores["Lunch"] ?? 0) > (scores["Work"] ?? 0))
    }

    @Test func timeOfDayHabitBeatsEquallyFrequentCategory() {
        // Both used once a day for a week; "Gym" always at this time of day, "Reading" 12h off.
        // Neither was stopped recently, so only frequency, time of day and recency matter.
        var records: [UsageRecord<String>] = []
        for day in 1...7 {
            let base = Double(day) * 24
            records.append(UsageRecord(key: "Gym", start: hoursAgo(base), end: hoursAgo(base - 1)))
            records.append(UsageRecord(key: "Reading", start: hoursAgo(base + 12), end: hoursAgo(base + 11)))
        }
        let scores = SuggestionEngine.scores(for: records, now: now.addingTimeInterval(13 * 3600 + 24 * 3600), calendar: calendar)
        let later = SuggestionEngine.scores(for: records, now: now.addingTimeInterval(24 * 3600), calendar: calendar)
        #expect((later["Gym"] ?? 0) > (later["Reading"] ?? 0))
        #expect((scores["Reading"] ?? 0) > (scores["Gym"] ?? 0))
    }
}

struct DurationFormatTests {
    static let cases: [(Double, String)] = [
        (0, "0 min"), (1, "<1 min"), (59, "<1 min"), (60, "1 min"), (2700, "45 min"),
        (3599, "59 min"), (3600, "1 hr"), (4500, "1 hr 15 min"), (7200, "2 hr"),
    ]

    @Test(arguments: cases)
    func formats(seconds: Double, expected: String) {
        #expect(seconds.shortDuration == expected)
    }
}

struct CategoryPaletteTests {
    @Test func picksHueFarFromUsedOnes() {
        let first = CategoryPalette.nextHue(avoiding: [])
        let second = CategoryPalette.nextHue(avoiding: [first])
        #expect(CategoryPalette.distance(first, second) == 0.5)
    }
}

@MainActor
struct TimeLogTests {
    private func makeContext() throws -> ModelContext {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: LogCategory.self, TimeEntry.self, configurations: config)
        return ModelContext(container)
    }

    @Test func categoryLookupIgnoresCaseAndReusesExisting() throws {
        let context = try makeContext()
        let a = TimeLog.category(named: "Reading", in: context)
        let b = TimeLog.category(named: "  reading ", in: context)
        #expect(a != nil)
        #expect(a?.persistentModelID == b?.persistentModelID)
        #expect(TimeLog.category(named: "deep work", in: context)?.name == "Deep work")
        #expect(TimeLog.category(named: "   ", in: context) == nil)
    }

    @Test func startingNewTimerStopsRunningOne() throws {
        let context = try makeContext()
        let work = try #require(TimeLog.category(named: "Work", in: context))
        let lunch = try #require(TimeLog.category(named: "Lunch", in: context))

        let t0 = Date.now.addingTimeInterval(-3600)
        let first = TimeLog.start(work, at: t0, in: context)
        TimeLog.start(lunch, at: t0.addingTimeInterval(1800), in: context)

        #expect(first.end == t0.addingTimeInterval(1800))
        let running = TimeLog.runningEntries(in: context)
        #expect(running.count == 1)
        #expect(running.first?.category?.name == "Lunch")
    }

    @Test func resumeBringsStoppedEntryBackToRunning() throws {
        let context = try makeContext()
        let work = try #require(TimeLog.category(named: "Work", in: context))
        let t0 = Date.now.addingTimeInterval(-600)
        let entry = TimeLog.start(work, at: t0, in: context)
        TimeLog.stop(entry, in: context)
        #expect(!entry.isRunning)

        TimeLog.resume(entry, in: context)
        #expect(entry.isRunning)
        #expect(entry.start == t0)
        #expect(TimeLog.runningEntries(in: context).count == 1)
    }

    @Test func shortTimersAreKept() throws {
        let context = try makeContext()
        let work = try #require(TimeLog.category(named: "Work", in: context))
        let t0 = Date.now
        TimeLog.start(work, at: t0, in: context)
        TimeLog.stopRunning(at: t0.addingTimeInterval(3), in: context)
        let all = try context.fetch(FetchDescriptor<TimeEntry>())
        #expect(all.count == 1)
    }

    @Test func consecutiveSameActivityEntriesMergeIntoRuns() throws {
        let context = try makeContext()
        let work = try #require(TimeLog.category(named: "Work", in: context))
        let lunch = try #require(TimeLog.category(named: "Lunch", in: context))
        let t0 = Date.now.addingTimeInterval(-6 * 3600)
        func at(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }
        // Work 0–60, Work 80–120 (gap of 20), Lunch 120–150, Work 150–180
        let entries = [
            TimeEntry(category: work, start: at(0), end: at(60)),
            TimeEntry(category: work, start: at(80), end: at(120)),
            TimeEntry(category: lunch, start: at(120), end: at(150)),
            TimeEntry(category: work, start: at(150), end: at(180)),
        ]
        entries.forEach(context.insert)

        let runs = LogRun.group(entries.shuffled())
        #expect(runs.map { $0.category?.name } == ["Work", "Lunch", "Work"])
        let merged = try #require(runs.last)
        #expect(merged.entries.count == 2)
        #expect(merged.start == at(0))
        #expect(merged.end == at(120))
        #expect(merged.duration() == 100 * 60) // gap not counted
    }

    @Test func deletingActivityKeepsItsHistoryUntilNameIsUsedAgain() throws {
        let context = try makeContext()
        let gym = try #require(TimeLog.category(named: "Gym", in: context))
        let t0 = Date.now.addingTimeInterval(-3600)
        let entry = TimeLog.start(gym, at: t0, in: context)
        try context.save()

        TimeLog.archive(gym, in: context)
        try context.save()
        #expect(!entry.isRunning)
        #expect(entry.category?.name == "Gym")
        let ranked = TimeLog.suggestions(
            categories: try context.fetch(FetchDescriptor<LogCategory>()),
            entries: [entry],
            query: ""
        )
        #expect(ranked.isEmpty)

        let back = TimeLog.category(named: "gym", in: context)
        #expect(back?.persistentModelID == gym.persistentModelID)
        #expect(gym.isArchived == false)
    }

    @Test func deletingUnusedActivityRemovesIt() throws {
        let context = try makeContext()
        let typo = try #require(TimeLog.category(named: "Wrok", in: context))
        try context.save()
        TimeLog.archive(typo, in: context)
        try context.save()
        #expect(try context.fetch(FetchDescriptor<LogCategory>()).isEmpty)
    }

    @Test func backdatingMovesTheSwitchPoint() throws {
        let context = try makeContext()
        let work = try #require(TimeLog.category(named: "Work", in: context))
        let lunch = try #require(TimeLog.category(named: "Lunch", in: context))
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!
        let workEntry = TimeLog.start(work, at: noon.addingTimeInterval(-3600), in: context)
        let lunchEntry = TimeLog.start(lunch, at: noon, in: context)

        TimeLog.backdate(lunchEntry, by: 600, in: context)
        TimeLog.backdate(lunchEntry, by: 300, in: context)

        #expect(lunchEntry.start == noon.addingTimeInterval(-900))
        #expect(workEntry.end == lunchEntry.start)
    }

    @Test func backdatingPastTheSwitchedFromEntryRemovesIt() throws {
        let context = try makeContext()
        let work = try #require(TimeLog.category(named: "Work", in: context))
        let lunch = try #require(TimeLog.category(named: "Lunch", in: context))
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!
        let workEntry = TimeLog.start(work, at: noon.addingTimeInterval(-180), in: context)
        let lunchEntry = TimeLog.start(lunch, at: noon, in: context)
        try context.save()

        TimeLog.backdate(lunchEntry, by: 1800, in: context)
        TimeLog.removeEmpty([workEntry], in: context)
        try context.save()

        // Only as far back as Work started; Work had no time left, so it's gone.
        #expect(lunchEntry.start == noon.addingTimeInterval(-180))
        #expect(try context.fetch(FetchDescriptor<TimeEntry>()).count == 1)
    }

    @Test func backdatingFillsTheGapThenTrimsTheEntryBefore() throws {
        let context = try makeContext()
        let work = try #require(TimeLog.category(named: "Work", in: context))
        let gym = try #require(TimeLog.category(named: "Gym", in: context))
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!
        // Stopped 10 minutes before starting Gym.
        let workEntry = TimeEntry(category: work, start: noon.addingTimeInterval(-3600), end: noon.addingTimeInterval(-600))
        context.insert(workEntry)
        let gymEntry = TimeLog.start(gym, at: noon, in: context)

        // Within the gap: Work is untouched.
        TimeLog.backdate(gymEntry, by: 300, in: context)
        #expect(gymEntry.start == noon.addingTimeInterval(-300))
        #expect(workEntry.end == noon.addingTimeInterval(-600))

        // Past it: Work ends when Gym starts.
        TimeLog.backdate(gymEntry, by: 1500, in: context)
        #expect(gymEntry.start == noon.addingTimeInterval(-1800))
        #expect(workEntry.end == noon.addingTimeInterval(-1800))
    }

    @Test func backdatingSwallowsAMisTap() throws {
        let context = try makeContext()
        let work = try #require(TimeLog.category(named: "Work", in: context))
        let gym = try #require(TimeLog.category(named: "Gym", in: context))
        let lunch = try #require(TimeLog.category(named: "Lunch", in: context))
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!
        let workEntry = TimeLog.start(work, at: noon.addingTimeInterval(-3600), in: context)
        let misTap = TimeLog.start(gym, at: noon.addingTimeInterval(-5), in: context)  // Oops.
        let lunchEntry = TimeLog.start(lunch, at: noon, in: context)
        try context.save()

        #expect(TimeLog.earliestStart(for: lunchEntry, in: context) == workEntry.start)
        TimeLog.backdate(lunchEntry, by: 600, in: context)
        TimeLog.removeEmpty([misTap, workEntry], in: context)
        try context.save()

        #expect(lunchEntry.start == noon.addingTimeInterval(-600))
        #expect(workEntry.end == lunchEntry.start)
        #expect(try context.fetch(FetchDescriptor<TimeEntry>()).count == 2)
    }

    @Test func backdatingStopsAtMidnight() throws {
        let context = try makeContext()
        let gym = try #require(TimeLog.category(named: "Gym", in: context))
        let midnight = Calendar.current.startOfDay(for: .now)
        let early = TimeLog.start(gym, at: midnight.addingTimeInterval(120), in: context)
        TimeLog.backdate(early, by: 600, in: context)
        #expect(early.start == midnight)
    }

    @Test func deletingLastEntryKeepsCategory() throws {
        let context = try makeContext()
        let work = try #require(TimeLog.category(named: "Work", in: context))
        let t0 = Date.now.addingTimeInterval(-600)
        let entry = TimeEntry(category: work, start: t0, end: t0.addingTimeInterval(60))
        context.insert(entry)
        try context.save()

        TimeLog.delete(entry, in: context)
        try context.save()

        #expect(try context.fetch(FetchDescriptor<TimeEntry>()).isEmpty)
        let names = try context.fetch(FetchDescriptor<LogCategory>()).map(\.name)
        #expect(names == ["Work"])
    }
}

struct CategoryEmojiTests {
    @Test func keepsOnlyASingleLeadingEmoji() {
        #expect(CategoryEmoji.validated("📚") == "📚")
        #expect(CategoryEmoji.validated(" 🏋️ ") == "🏋️")
        #expect(CategoryEmoji.validated("🏋️‍♂️ gym") == "🏋️‍♂️")
        #expect(CategoryEmoji.validated("1️⃣") == "1️⃣")
    }

    @Test func rejectsTextDigitsAndEmptyAnswers() {
        #expect(CategoryEmoji.validated("") == nil)
        #expect(CategoryEmoji.validated("Gym") == nil)
        #expect(CategoryEmoji.validated("7") == nil)
        #expect(CategoryEmoji.validated("#") == nil)
    }
}
