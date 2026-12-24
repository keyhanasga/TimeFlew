import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var context

    @Query(sort: \TimeEntry.start, order: .reverse) private var entries: [TimeEntry]
    @Query(sort: \LogCategory.name) private var categories: [LogCategory]

    @State private var query = ""
    @State private var editing: TimeEntry?
    @State private var showHistory = false
    /// The entry that was just stopped and can be resumed from its chip for a few seconds.
    @State private var resumable: TimeEntry?
    @FocusState private var fieldFocused: Bool
    @Namespace private var heroNamespace

    /// Snappy spring with a little overshoot, used for starting and stopping.
    private let bounce = Animation.spring(response: 0.45, dampingFraction: 0.72)

    private var running: TimeEntry? { entries.first { $0.isRunning } }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var suggestions: [LogCategory] {
        Array(
            TimeLog.suggestions(
                categories: categories,
                entries: entries,
                query: query,
                excluding: running?.category
            )
            .prefix(8)
        )
    }

    /// Color for the go button: the matching activity's color, or the one a new activity would get.
    private var goHue: Double {
        let key = SuggestionEngine.normalize(trimmedQuery)
        return categories.first { SuggestionEngine.normalize($0.name) == key }?.hue
            ?? CategoryPalette.nextHue(avoiding: categories.map(\.hue))
    }

    private var todayEntries: [TimeEntry] {
        entries.filter { Calendar.current.isDateInToday($0.start) }
    }

    var body: some View {
        VStack(spacing: 0) {
            TodayHeader(
                entries: todayEntries,
                showsStrip: !fieldFocused,
                resumableID: resumable?.persistentModelID,
                onOpenHistory: { showHistory = true },
                onSelect: { editing = $0 },
                onResume: resume
            )
            .padding(.top, 8)

            HeroView(running: running, namespace: heroNamespace, onStop: stop)
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .frame(minHeight: 180, maxHeight: 390)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 14) {
                pills
                inputRow
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 12)
        }
        .background(Theme.background.ignoresSafeArea())
        .fontDesign(.rounded)
        .animation(.snappy, value: fieldFocused)
        .task { TimeLog.capitalizeExistingNames(in: context) }
        .task(id: resumable?.persistentModelID) {
            // The resume option quietly goes away after a few seconds.
            guard resumable != nil else { return }
            try? await Task.sleep(for: .seconds(TimeLog.resumeWindow))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { resumable = nil }
        }
        .sheet(item: $editing) { EntryEditorView(entry: $0) }
        .sheet(isPresented: $showHistory) {
            HistorySheet(onRestart: start)
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(36)
        }
        .sensoryFeedback(.start, trigger: running?.persistentModelID) { _, new in new != nil }
        .sensoryFeedback(.stop, trigger: running?.persistentModelID) { _, new in new == nil }
    }

    // MARK: - Pills

    private var pills: some View {
        FlowLayout(spacing: 8) {
            ForEach(suggestions) { category in
                CategoryPill(name: category.name, hue: category.hue) {
                    start(category)
                }
                .matchedGeometryEffect(id: category.persistentModelID, in: heroNamespace)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: suggestions.map(\.persistentModelID))
    }

    // MARK: - Input

    private var inputRow: some View {
        HStack(spacing: 10) {
            TextField(
                "What are you doing?",
                text: $query,
                prompt: Text("Type to start something…").foregroundStyle(.secondary)
            )
            .font(Theme.rounded(.title3, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .focused($fieldFocused)
            .submitLabel(.go)
            .onSubmit(startFromQuery)
            .padding(.horizontal, 22)
            .frame(height: 62)
            .background(Theme.card, in: .capsule)
            .shadow(color: .black.opacity(0.06), radius: 12, y: 4)

            if !trimmedQuery.isEmpty {
                Button(action: startFromQuery) {
                    Image(systemName: "play.fill")
                        .font(.title2.weight(.black))
                        .foregroundStyle(Color(textOnCategoryHue: goHue))
                        .frame(width: 62, height: 62)
                        .background(Color(categoryHue: goHue), in: .circle)
                        .shadow(color: Color(categoryHue: goHue).opacity(0.4), radius: 10, y: 4)
                }
                .buttonStyle(BouncyButtonStyle(pressedScale: 0.85))
                .accessibilityLabel("Start \(trimmedQuery)")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: trimmedQuery.isEmpty)
    }

    // MARK: - Actions

    private func start(_ category: LogCategory) {
        withAnimation(bounce) {
            TimeLog.start(category, in: context)
            query = ""
            resumable = nil
        }
        fieldFocused = false
    }

    /// Uses an existing activity if the name matches (ignoring case), otherwise creates one.
    private func startFromQuery() {
        guard let category = TimeLog.category(named: trimmedQuery, in: context) else { return }
        start(category)
    }

    private func stop() {
        withAnimation(bounce) {
            let stopped = running
            TimeLog.stopRunning(in: context)
            resumable = stopped
        }
    }

    /// Brings the just-stopped entry back to running, as if it was never stopped.
    private func resume(_ entry: TimeEntry) {
        withAnimation(bounce) {
            TimeLog.resume(entry, in: context)
            resumable = nil
        }
    }
}

#Preview("Running") {
    ContentView()
        .modelContainer(PreviewData.container)
}

#Preview("Idle") {
    ContentView()
        .modelContainer(PreviewData.idleContainer)
}
