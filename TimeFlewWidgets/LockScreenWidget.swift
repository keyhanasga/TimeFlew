import SwiftUI
import WidgetKit

/// Small Lock Screen widgets: the running timer, or today's total while nothing runs.
struct LockScreenWidget: Widget {
    let kind = "LockScreenWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TimerProvider()) { entry in
            LockScreenWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Time Flew")
        .description("The running timer, or today's total.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct LockScreenWidgetView: View {
    let entry: TimerEntry
    @Environment(\.widgetFamily) private var family

    private var running: WidgetSnapshot.Running? { entry.snapshot.running }
    private var total: TimeInterval { entry.snapshot.total(at: entry.date) }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryInline: inline
        default: rectangular
        }
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                if let running {
                    Text(running.emoji.isEmpty ? "⏱" : running.emoji)
                        .font(.system(size: 16))
                    Text(running.start, style: .timer)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.5)
                } else {
                    Text("Today")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .textCase(.uppercase)
                    Text(compact(total))
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .minimumScaleFactor(0.5)
                }
            }
            .padding(4)
        }
        .widgetAccentable()
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let running {
                Text(running.title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .lineLimit(1)
                Text(running.start, style: .timer)
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .widgetAccentable()
            } else {
                Text("Today")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                Text(total.shortDuration)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .widgetAccentable()
                Text("Nothing running")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var inline: some View {
        if let running {
            Text("\(running.title) \(Text(running.start, style: .timer))")
        } else {
            Text("Today \(total.shortDuration)")
        }
    }

    /// "2h 40m": the circle has no room for "2 hr 40 min".
    private func compact(_ duration: TimeInterval) -> String {
        Duration.seconds(duration.rounded(.down))
            .formatted(.units(allowed: [.hours, .minutes], width: .narrow, maximumUnitCount: 2))
    }
}

#Preview("Circular", as: .accessoryCircular) {
    LockScreenWidget()
} timeline: {
    TimerEntry(date: .now, snapshot: .sampleRunning)
    TimerEntry(date: .now, snapshot: .sampleIdle)
}

#Preview("Rectangular", as: .accessoryRectangular) {
    LockScreenWidget()
} timeline: {
    TimerEntry(date: .now, snapshot: .sampleRunning)
    TimerEntry(date: .now, snapshot: .sampleIdle)
}

#Preview("Inline", as: .accessoryInline) {
    LockScreenWidget()
} timeline: {
    TimerEntry(date: .now, snapshot: .sampleRunning)
    TimerEntry(date: .now, snapshot: .sampleIdle)
}
