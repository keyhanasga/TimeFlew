import SwiftUI
import SwiftData

/// The full history sheet.
struct HistorySheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \TimeEntry.start, order: .reverse) private var entries: [TimeEntry]
    @State private var editing: TimeEntry?

    let onRestart: (LogCategory) -> Void

    var body: some View {
        NavigationStack {
            HistoryList(
                entries: entries.filter { !$0.isRunning },
                onEdit: { editing = $0 },
                onRestart: { category in
                    dismiss()
                    onRestart(category)
                },
                onDelete: { entry in
                    withAnimation { TimeLog.delete(entry, in: context) }
                },
                // The same quiet rows as beside Today on wide screens.
                plain: true
            )
            .navigationTitle("History")
            .toolbar {
                // A plain trailing item: `.confirmationAction` would make it a prominent
                // button tinted with the default (blue) accent color.
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", systemImage: "chevron.down") { dismiss() }
                        .tint(Theme.ink)
                }
            }
        }
        .sheet(item: $editing) { EntryEditorView(entry: $0) }
    }
}

/// A thin stacked bar showing how a set of entries splits across categories.
struct DayBar: View {
    let entries: [TimeEntry]
    var now: Date = .now

    private var segments: [(hue: Double, duration: TimeInterval)] {
        var totals: [Double: TimeInterval] = [:]
        for entry in entries {
            totals[entry.category?.hue ?? 0, default: 0] += entry.duration(at: now)
        }
        return totals.map { (hue: $0.key, duration: $0.value) }.sorted { $0.duration > $1.duration }
    }

    var body: some View {
        let segments = segments
        let total = max(1, segments.reduce(0) { $0 + $1.duration })
        GeometryReader { proxy in
            let spacing: CGFloat = 3
            let minimum: CGFloat = 4
            // Every segment gets its minimum first and shares out the rest, so tiny
            // segments stay visible without pushing the bar past its width.
            let count = CGFloat(segments.count)
            let usable = max(0, proxy.size.width - spacing * max(0, count - 1) - minimum * count)
            HStack(spacing: spacing) {
                ForEach(segments, id: \.hue) { segment in
                    Capsule()
                        .fill(Color(categoryHue: segment.hue))
                        .frame(width: minimum + usable * segment.duration / total)
                }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// Finished entries grouped by day, newest first, with a total per day.
struct HistoryList: View {
    let entries: [TimeEntry]
    let onEdit: (TimeEntry) -> Void
    let onRestart: (LogCategory) -> Void
    let onDelete: (TimeEntry) -> Void
    /// Whether each day gets a title, total and bar (off when something else already shows them).
    var showsDayHeaders = true
    /// The just-stopped entry that can still be resumed, if any.
    var resumableID: PersistentIdentifier? = nil
    var onResume: (TimeEntry) -> Void = { _ in }
    /// The quieter look: rows without card backgrounds, and each day's time grouped by
    /// activity, most time first.
    var plain = false
    /// Shown when there's nothing to list. Defaults to the message for a brand-new log.
    var emptyTitle: LocalizedStringKey = "Nothing Logged Yet"
    var emptyMessage: LocalizedStringKey = "Pick something on the main screen to start."
    var emptySymbol = "clock"

    /// Merged runs the user has expanded to see their individual parts.
    @State private var expanded: Set<PersistentIdentifier> = []

    private struct Day: Identifiable {
        let date: Date
        let entries: [TimeEntry]
        var id: Date { date }
        var total: TimeInterval { entries.reduce(0) { $0 + $1.duration() } }
    }

    private var days: [Day] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.start) }
        return grouped
            .map { Day(date: $0.key, entries: $0.value.sorted { $0.start > $1.start }) }
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        List {
            ForEach(days) { day in
                Section {
                    ForEach(runs(for: day)) { run in
                        runRow(run)
                            .listRowBackground(rowBackground)
                            .listRowSeparator(.hidden)
                            .listRowInsets(rowInsets)
                        if run.isMerged && expanded.contains(run.id) {
                            ForEach(run.entries.reversed(), id: \.persistentModelID) { entry in
                                partRow(entry)
                                    .listRowBackground(rowBackground)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(rowInsets)
                            }
                        }
                    }
                } header: {
                    if showsDayHeaders { dayHeader(day) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        // Rows sit close together; their own content sets the height.
        .environment(\.defaultMinListRowHeight, 0)
        // A clear gap between days, while rows within a day stay close.
        .listSectionSpacing(24)
        .background(Theme.background)
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: resumableID)
        .overlay {
            if entries.isEmpty {
                ContentUnavailableView(
                    emptyTitle,
                    systemImage: emptySymbol,
                    description: Text(emptyMessage)
                )
            }
        }
    }

    private var rowBackground: Color { plain ? .clear : Theme.card }

    /// Tighter than the list's default, so the rows read as one list.
    private let rowInsets = EdgeInsets(top: 5, leading: 20, bottom: 5, trailing: 20)

    /// The day's rows: back-to-back runs, newest first; or in the plain look, one row per
    /// activity with all its sessions, most time first.
    private func runs(for day: Day) -> [LogRun] {
        guard plain else { return LogRun.group(day.entries) }
        return Dictionary(grouping: day.entries) { $0.category?.persistentModelID }
            .values
            .map { LogRun(entries: $0.sorted { $0.start < $1.start }) }
            .sorted { $0.duration() > $1.duration() }
    }

    private func dayHeader(_ day: Day) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(dayTitle(day.date))
                Spacer()
                Text(day.total.shortDuration)
                    .monospacedDigit()
            }
            .font(Theme.rounded(.title3, weight: .heavy))
            .foregroundStyle(Theme.ink)
            DayBar(entries: day.entries)
        }
        .textCase(nil)
        .padding(.bottom, 6)
    }

    /// One row per run. A single entry opens the editor; a merged run expands to show its parts.
    private func runRow(_ run: LogRun) -> some View {
        HStack(spacing: 10) {
            runButton(run)

            // Right after stopping, a small Resume button appears for a few seconds.
            if run.latest.persistentModelID == resumableID {
                Button { onResume(run.latest) } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 9, weight: .black))
                        Text("Resume")
                    }
                    .font(Theme.rounded(.caption, weight: .heavy))
                    .foregroundStyle(Theme.onInk)
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(Theme.ink, in: .capsule)
                }
                .buttonStyle(BouncyButtonStyle())
                .accessibilityLabel("Resume \(run.category?.name ?? "")")
                .transition(.scale(scale: 0.5, anchor: .trailing).combined(with: .opacity))
            }
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash", role: .destructive) {
                run.entries.forEach(onDelete)
            }
        }
        .swipeActions(edge: .leading) {
            if let category = run.category {
                Button("Start", systemImage: "play.fill") {
                    onRestart(category)
                }
                .tint(category.color)
            }
        }
        .contextMenu {
            if let category = run.category {
                Button("Start “\(category.name)” Again", systemImage: "play.fill") {
                    onRestart(category)
                }
            }
            Button("Delete", systemImage: "trash", role: .destructive) {
                run.entries.forEach(onDelete)
            }
        }
    }

    private func runButton(_ run: LogRun) -> some View {
        let notes = run.entries.map(\.note).filter { !$0.isEmpty }.joined(separator: " · ")
        return Button {
            if run.isMerged {
                withAnimation(.snappy) {
                    if expanded.contains(run.id) { expanded.remove(run.id) } else { expanded.insert(run.id) }
                }
            } else {
                onEdit(run.latest)
            }
        } label: {
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(run.category?.color ?? .gray)
                    .frame(width: 6, height: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(run.category?.displayName ?? "Untitled")
                        .font(Theme.rounded(.headline, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    HStack(spacing: 6) {
                        if plain && run.isMerged {
                            Text("\(run.entries.count) sessions")
                        } else {
                            Text(timeRange(start: run.start, end: run.end))
                        }
                        if run.isMerged {
                            if !plain { Text("· \(run.entries.count) parts") }
                            Image(systemName: "chevron.down")
                                .rotationEffect(.degrees(expanded.contains(run.id) ? 180 : 0))
                        }
                    }
                    .font(Theme.rounded(.caption, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    if !notes.isEmpty {
                        Text(notes)
                            .font(Theme.rounded(.caption, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer()
                Text(run.duration().shortDuration)
                    .font(Theme.rounded(.headline, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .fixedSize()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// An indented row for one part of an expanded merged run.
    private func partRow(_ entry: TimeEntry) -> some View {
        Button {
            onEdit(entry)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(timeRange(start: entry.start, end: entry.end))
                        .font(Theme.rounded(.subheadline, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    if !entry.note.isEmpty {
                        Text(entry.note)
                            .font(Theme.rounded(.caption, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer()
                Text(entry.duration().shortDuration)
                    .font(Theme.rounded(.subheadline, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.leading, 20)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash", role: .destructive) {
                onDelete(entry)
            }
        }
    }

    private func timeRange(start: Date, end: Date?) -> String {
        let startText = start.formatted(date: .omitted, time: .shortened)
        guard let end else { return startText }
        return "\(startText) – \(end.formatted(date: .omitted, time: .shortened))"
    }

    private func dayTitle(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return String(localized: "Today") }
        if calendar.isDateInYesterday(date) { return String(localized: "Yesterday") }
        return date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }
}
