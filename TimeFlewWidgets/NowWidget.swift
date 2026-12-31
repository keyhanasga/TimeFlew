import AppIntents
import SwiftUI
import WidgetKit

/// The Home Screen widget: what's running (or today's total) on top, and the day so far
/// as a timeline underneath. The layout is the same however many things were done today.
struct NowWidget: Widget {
    let kind = "NowWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TimerProvider()) { entry in
            NowWidgetView(entry: entry)
        }
        .configurationDisplayName("Time Flew")
        .description("What's running and how your day went.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct NowWidgetView: View {
    let entry: TimerEntry
    @Environment(\.widgetFamily) private var family

    private var snapshot: WidgetSnapshot { entry.snapshot }
    private var isSmall: Bool { family == .systemSmall }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let running = snapshot.running {
                if isSmall {
                    RunningCard(running: running)
                } else {
                    RunningCapsule(running: running)
                }
            } else {
                TodayHeadline(total: snapshot.total(at: entry.date), large: !isSmall)
            }
            Spacer(minLength: 8)
            // While something runs, the total moves down here (there's no room for it in the small widget).
            DayTimeline(
                snapshot: snapshot,
                date: entry.date,
                showsTotal: snapshot.running != nil && !isSmall,
                barHeight: isSmall ? 12 : 16
            )
        }
        .fontDesign(.rounded)
        .containerBackground(for: .widget) { Theme.background }
    }
}

// MARK: - Top

/// Medium widget: the running activity as a capsule, its badge and stop button sitting
/// concentric in the rounded ends.
private struct RunningCapsule: View {
    let running: WidgetSnapshot.Running

    var body: some View {
        let ink = Color(textOnCategoryHue: running.hue)
        let knob: CGFloat = 44
        let inset: CGFloat = 8
        HStack(spacing: 10) {
            EmojiCircle(emoji: running.emoji, hue: running.hue, size: knob, tile: ink.opacity(0.14))
            VStack(alignment: .leading, spacing: 1) {
                Text(running.name)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                NowLabel()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Live text reserves a wide frame in widgets; pin it to a fixed, right-aligned width.
            Text(timerInterval: running.start...Date.distantFuture, countsDown: false)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .frame(width: 76, alignment: .trailing)
            StopButton(hue: running.hue, size: knob)
        }
        .foregroundStyle(ink)
        .padding(inset)
        .background(Color(categoryHue: running.hue), in: .capsule)
    }
}

/// Small widget: the running activity on a card, name on top and the clock with a stop
/// button below. The corners curve around the stop button.
private struct RunningCard: View {
    let running: WidgetSnapshot.Running

    var body: some View {
        let ink = Color(textOnCategoryHue: running.hue)
        let knob: CGFloat = 36
        let inset: CGFloat = 8
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                if !running.emoji.isEmpty {
                    Text(running.emoji).font(.system(size: 16))
                }
                Text(running.name)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 6)
            .padding(.top, 4)
            HStack(spacing: 4) {
                // Ticks on its own between timeline refreshes.
                Text(running.start, style: .timer)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 6)
                StopButton(hue: running.hue, size: knob)
            }
        }
        .foregroundStyle(ink)
        .padding(inset)
        .background(
            Color(categoryHue: running.hue),
            in: .rect(cornerRadius: knob / 2 + inset, style: .continuous)
        )
    }
}

/// "Now" with a dot, under the running activity's name.
struct NowLabel: View {
    var body: some View {
        HStack(spacing: 4) {
            Circle().frame(width: 6, height: 6)
            Text("Now")
                .textCase(.uppercase)
                .kerning(1)
        }
        .font(.system(size: 11, weight: .heavy, design: .rounded))
        .opacity(0.8)
    }
}

/// While nothing runs: "Today" and the total so far.
private struct TodayHeadline: View {
    let total: TimeInterval
    let large: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Today")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(.secondary)
            Text(total.shortDuration)
                .font(.system(size: large ? 30 : 26, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

/// The activity's emoji on a soft circle, or a dot in its color when it has none.
private struct EmojiCircle: View {
    let emoji: String
    let hue: Double
    let size: CGFloat
    var tile: Color? = nil

    var body: some View {
        ZStack {
            Circle().fill(tile ?? Color(categoryHue: hue).opacity(0.18))
            if emoji.isEmpty {
                Circle().fill(Color(categoryHue: hue)).frame(width: size * 0.3, height: size * 0.3)
            } else {
                Text(emoji).font(.system(size: size * 0.53))
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Timeline

/// Today as a bar from morning to evening: a colored block for each session where it
/// happened, the running one growing up to a "now" tick. One session or twenty, it's
/// the same bar.
struct DayTimeline: View {
    let snapshot: WidgetSnapshot
    let date: Date
    var showsTotal = false
    var barHeight: CGFloat = 16

    private struct Block {
        var hue: Double
        var start: Date
        var end: Date
    }

    var body: some View {
        let window = window
        VStack(alignment: .leading, spacing: 5) {
            if showsTotal {
                HStack(spacing: 5) {
                    Text("Today").foregroundStyle(.secondary)
                    Text(snapshot.total(at: date).shortDuration).foregroundStyle(Theme.ink)
                }
                .font(.system(size: 13, weight: .bold, design: .rounded))
            }
            GeometryReader { proxy in
                let width = proxy.size.width
                let span = window.end.timeIntervalSince(window.start)
                let x = { (time: Date) -> CGFloat in
                    width * min(1, max(0, time.timeIntervalSince(window.start) / span))
                }
                ZStack(alignment: .leading) {
                    Rectangle().fill(Theme.ink.opacity(0.07))
                    ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                        let start = x(block.start)
                        Rectangle()
                            .fill(Color(categoryHue: block.hue))
                            .frame(width: max(3, x(block.end) - start))
                            .offset(x: start)
                    }
                }
                .clipShape(.capsule)
                // The "now" tick pokes out above and below the bar.
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(Theme.ink)
                        .frame(width: 2.5, height: barHeight + 8)
                        .offset(x: min(width - 2.5, max(0, x(date) - 1.25)))
                }
            }
            .frame(height: barHeight)
            HStack {
                Text(window.start, format: .dateTime.hour())
                Spacer()
                Text(window.end, format: .dateTime.hour())
            }
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Today, \(snapshot.total(at: date).shortDuration)")
    }

    /// Finished sessions plus the running one up to now.
    private var blocks: [Block] {
        var blocks = snapshot.sessions.map { Block(hue: $0.hue, start: $0.start, end: $0.end) }
        if let running = snapshot.running {
            let startOfDay = Calendar.current.startOfDay(for: date)
            blocks.append(Block(hue: running.hue, start: max(running.start, startOfDay), end: date))
        }
        return blocks
    }

    /// Whole hours fitted to today's sessions: from the hour the first one started (7:34 → 7:00)
    /// to an hour or so past the last one's end, rounded to the nearest hour plus one
    /// (18:25 → 19:00, 19:43 → 21:00). 6:00 to 18:00 while nothing is logged yet.
    private var window: (start: Date, end: Date) {
        Self.window(for: blocks.map { ($0.start, $0.end) }, on: date)
    }

    static func window(for sessions: [(start: Date, end: Date)], on date: Date) -> (start: Date, end: Date) {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: date)
        let hour = { (hours: Double) in startOfDay.addingTimeInterval(hours * 3600) }
        guard let earliest = sessions.map(\.start).min(),
              let latest = sessions.map(\.end).max()
        else { return (hour(6), hour(18)) }

        let first = calendar.dateInterval(of: .hour, for: max(earliest, startOfDay))?.start ?? startOfDay
        let latestHours = latest.timeIntervalSince(startOfDay) / 3600
        let last = hour(min(24, (latestHours - 0.5).rounded(.up) + 1))
        // At least an hour wide, e.g. right after starting at 23:50.
        return (first, max(last, first.addingTimeInterval(3600)))
    }
}

// MARK: - Stop

/// The app's round stop button: a circle in the text color with a square in the activity color.
struct StopButton: View {
    let hue: Double
    var size: CGFloat = 42
    /// Swaps the colors, for dark backgrounds like the Dynamic Island.
    var inverted = false

    var body: some View {
        let ring = Color(textOnCategoryHue: hue)
        let accent = Color(categoryHue: hue)
        Button(intent: StopTimerIntent()) {
            ZStack {
                Circle().fill(inverted ? accent : ring)
                RoundedRectangle(cornerRadius: size / 10.5, style: .continuous)
                    .fill(inverted ? Color(white: 0.1) : accent)
                    .frame(width: size / 3, height: size / 3)
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Stop")
    }
}

#Preview("Small", as: .systemSmall) {
    NowWidget()
} timeline: {
    TimerEntry(date: .now, snapshot: .sampleRunning)
    TimerEntry(date: .now, snapshot: .sampleIdle)
    TimerEntry(date: .now, snapshot: WidgetSnapshot(running: nil, finished: [:]))
}

#Preview("Medium", as: .systemMedium) {
    NowWidget()
} timeline: {
    TimerEntry(date: .now, snapshot: .sampleRunning)
    TimerEntry(date: .now, snapshot: .sampleIdle)
    // Just one thing today: the same layout, one block.
    TimerEntry(date: .now, snapshot: WidgetSnapshot(
        running: WidgetSnapshot.sampleRunning.running,
        finished: [:]
    ))
    TimerEntry(date: .now, snapshot: WidgetSnapshot(running: nil, finished: [:]))
}
