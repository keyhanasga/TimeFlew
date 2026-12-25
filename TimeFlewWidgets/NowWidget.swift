import AppIntents
import SwiftUI
import WidgetKit

/// The Home Screen widget. Small: the running timer with a stop button, or today's
/// summary. Medium and large add one-tap start pills.
struct NowWidget: Widget {
    let kind = "NowWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TimerProvider()) { entry in
            NowWidgetView(entry: entry)
        }
        .configurationDisplayName("Time Flew")
        .description("What's running, where today went, and one tap to start something.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct NowWidgetView: View {
    let entry: TimerEntry
    @Environment(\.widgetFamily) private var family

    private var snapshot: WidgetSnapshot { entry.snapshot }

    var body: some View {
        content
            .fontDesign(.rounded)
            .containerBackground(for: .widget) { background }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .systemSmall:
            if let running = snapshot.running {
                RunningCardContent(running: running, compact: true)
            } else {
                TodaySummary(snapshot: snapshot, date: entry.date, showsIdleNote: true)
            }
        case .systemMedium:
            HStack(spacing: 12) {
                if let running = snapshot.running {
                    RunningCard(running: running)
                } else {
                    TodaySummary(snapshot: snapshot, date: entry.date, showsIdleNote: true)
                }
                PillColumn(pills: Array(snapshot.pills.prefix(3)))
                    .frame(width: 128)
            }
        default:
            VStack(alignment: .leading, spacing: 14) {
                if let running = snapshot.running {
                    RunningCard(running: running)
                } else {
                    IdleCard()
                }
                TodaySummary(snapshot: snapshot, date: entry.date, showsIdleNote: false)
                    .fixedSize(horizontal: false, vertical: true)
                PillFlow(pills: snapshot.pills)
            }
        }
    }

    /// The small widget becomes the running card itself; the bigger ones sit on the app background.
    private var background: Color {
        if family == .systemSmall, let running = snapshot.running {
            return Color(categoryHue: running.hue)
        }
        return Theme.background
    }
}

// MARK: - Running

/// The running activity on its own colored card (medium and large widgets).
private struct RunningCard: View {
    let running: WidgetSnapshot.Running

    var body: some View {
        RunningCardContent(running: running, compact: false)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(categoryHue: running.hue), in: .rect(cornerRadius: 24))
    }
}

/// Like the app's hero card: "Now", the activity, a live timer and a stop button.
struct RunningCardContent: View {
    let running: WidgetSnapshot.Running
    var compact = false

    private var textColor: Color { Color(textOnCategoryHue: running.hue) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                NowLabel()
                Spacer(minLength: 0)
                if !running.emoji.isEmpty {
                    Text(running.emoji)
                        .font(.system(size: compact ? 30 : 34))
                        .rotationEffect(.degrees(-10))
                        .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                }
            }
            Spacer(minLength: 2)
            Text(running.name)
                .font(.system(size: compact ? 18 : 20, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            HStack(alignment: .center, spacing: 6) {
                // Ticks on its own between timeline refreshes.
                Text(running.start, style: .timer)
                    .font(.system(size: compact ? 24 : 30, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                StopButton(hue: running.hue, size: compact ? 38 : 42)
            }
        }
        .foregroundStyle(textColor)
    }
}

struct NowLabel: View {
    var body: some View {
        HStack(spacing: 4) {
            Circle().frame(width: 6, height: 6)
            Text("Now")
                .textCase(.uppercase)
                .kerning(1)
        }
        .font(.system(size: 11, weight: .heavy, design: .rounded))
        .opacity(0.85)
    }
}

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

// MARK: - Idle

/// The large widget's card while nothing runs.
private struct IdleCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Nothing running")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .textCase(.uppercase)
                .kerning(1)
                .foregroundStyle(.secondary)
            Text("What’s next?")
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .background(Theme.card, in: .rect(cornerRadius: 24))
    }
}

/// "Today", the total so far, and the colored bar of where it went.
struct TodaySummary: View {
    let snapshot: WidgetSnapshot
    let date: Date
    var showsIdleNote = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Today")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(.secondary)
            Text(snapshot.total(at: date).shortDuration)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if showsIdleNote { Spacer(minLength: 0) }
            WidgetDayBar(segments: snapshot.segments(at: date))
            if showsIdleNote {
                Text("Nothing running")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: showsIdleNote ? .infinity : nil, alignment: .topLeading)
    }
}

/// A thin stacked bar of today's time per activity color (an empty track before anything is logged).
struct WidgetDayBar: View {
    let segments: [(hue: Double, duration: TimeInterval)]

    var body: some View {
        GeometryReader { proxy in
            let total = max(1, segments.reduce(0) { $0 + $1.duration })
            let spacing: CGFloat = 3
            let usable = proxy.size.width - spacing * CGFloat(max(0, segments.count - 1))
            HStack(spacing: spacing) {
                if segments.isEmpty {
                    Capsule().fill(.secondary.opacity(0.25))
                }
                ForEach(segments, id: \.hue) { segment in
                    Capsule()
                        .fill(Color(categoryHue: segment.hue))
                        .frame(width: max(4, usable * segment.duration / total))
                }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

// MARK: - Pills

/// A colored activity pill that starts its timer right from the widget.
struct StartPill: View {
    let pill: WidgetSnapshot.Pill
    var fillsWidth = false

    var body: some View {
        Button(intent: StartActivityIntent(name: pill.name)) {
            Text(pill.title)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Color(textOnCategoryHue: pill.hue))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: fillsWidth ? .infinity : nil, alignment: .leading)
                .background(Color(categoryHue: pill.hue), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Start \(pill.name)")
    }
}

/// Up to three pills stacked (medium widget).
private struct PillColumn: View {
    let pills: [WidgetSnapshot.Pill]

    var body: some View {
        if pills.isEmpty {
            NoPillsHint()
        } else {
            VStack(spacing: 8) {
                ForEach(pills) { StartPill(pill: $0, fillsWidth: true) }
            }
            .frame(maxHeight: .infinity)
        }
    }
}

/// Pills wrapping like words (large widget).
private struct PillFlow: View {
    let pills: [WidgetSnapshot.Pill]

    var body: some View {
        if pills.isEmpty {
            NoPillsHint()
        } else {
            FlowLayout(spacing: 8) {
                ForEach(pills) { StartPill(pill: $0) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }
}

/// Before anything has been logged there's nothing to suggest yet.
private struct NoPillsHint: View {
    var body: some View {
        Text("Start something in the app and it shows up here.")
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview("Small", as: .systemSmall) {
    NowWidget()
} timeline: {
    TimerEntry(date: .now, snapshot: .sampleRunning)
    TimerEntry(date: .now, snapshot: .sampleIdle)
}

#Preview("Medium", as: .systemMedium) {
    NowWidget()
} timeline: {
    TimerEntry(date: .now, snapshot: .sampleRunning)
    TimerEntry(date: .now, snapshot: .sampleIdle)
}

#Preview("Large", as: .systemLarge) {
    NowWidget()
} timeline: {
    TimerEntry(date: .now, snapshot: .sampleRunning)
    TimerEntry(date: .now, snapshot: .sampleIdle)
}
