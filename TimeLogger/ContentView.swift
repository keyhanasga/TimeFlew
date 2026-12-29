import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    @Query(sort: \TimeEntry.start, order: .reverse) private var entries: [TimeEntry]
    @Query(sort: \LogCategory.name) private var categories: [LogCategory]

    @State private var query = ""
    @State private var editing: TimeEntry?
    @State private var showHistory = false
    /// The entry that was just stopped and can be resumed from its chip for a few seconds.
    @State private var resumable: TimeEntry?
    /// The current top safe-area inset; it changes with the display and orientation.
    @State private var topInset: CGFloat = 0
    /// The current width of the screen or window; it changes when folding, rotating or resizing.
    @State private var width: CGFloat = 0
    /// The hinge area while iPhone Duo is partly folded; nil when flat or closed.
    /// Taller than wide when folded like a book, wider than tall when folded like a laptop.
    @State private var fold: CGRect?
    /// Height of the Today header, so the side pane can line up with the main column.
    @State private var headerHeight: CGFloat = HistoryButton.height
    @FocusState private var fieldFocused: Bool
    @Namespace private var heroNamespace

    /// Snappy spring with a little overshoot, used for starting and stopping.
    private let bounce = Animation.spring(response: 0.45, dampingFraction: 0.72)

    private var running: TimeEntry? { entries.first { $0.isRunning } }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var suggestions: [LogCategory] {
        var ranked = TimeLog.suggestions(
            categories: categories,
            entries: entries,
            query: query,
            excluding: running?.category
        )
        if isMac && trimmedQuery.isEmpty {
            // Today's activities already have their own rows (with play buttons) on the Mac.
            let today = Set(todayEntries.compactMap { $0.category?.persistentModelID })
            ranked.removeAll { today.contains($0.persistentModelID) }
        }
        return Array(ranked.prefix(8))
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

    /// Wide spaces (e.g. iPhone Duo unfolded) get a second pane listing today's entries.
    private var isWide: Bool { Self.isWide(width) }

    private static func isWide(_ width: CGFloat) -> Bool { width >= 600 }

    /// Space above the header. Some screens (e.g. iPhone Duo's outer display, camera on
    /// the side) have almost no top safe area, so keep a minimum distance from the edge.
    private var topPadding: CGFloat { max(8, 28 - topInset) }

    /// True while a fold runs across the screen (iPhone Duo partly open in portrait,
    /// like a laptop): the card becomes a desk clock above the fold, everything else below.
    private var isLaptop: Bool {
        guard isWide, let fold else { return false }
        return fold.width >= fold.height
    }

    /// The list of today's entries gets its own pane on wide screens, except in laptop mode.
    private var showsSidePane: Bool { isWide && !isLaptop }

    /// The app running on a Mac. Trying out a Today-first layout there before the other devices.
    private let isMac = ProcessInfo.processInfo.isiOSAppOnMac

    var body: some View {
        Group {
            if isMac {
                macLayout
            } else {
                // The main column keeps its identity when the side pane comes and goes.
                HStack(spacing: 0) {
                    if showsSidePane {
                        todayPane
                            // Folded like a book, each pane fills its side of the fold (50/50);
                            // otherwise the list takes a narrower column.
                            .frame(width: fold?.minX ?? min(440, width * 0.42))
                            .transition(.move(edge: .leading).combined(with: .opacity))
                        if let fold {
                            // Keep everything out of the hinge.
                            Color.clear.frame(width: fold.width)
                        }
                    }
                    mainColumn
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
        .onGeometryChange(for: CGRect?.self) { proxy in
            // The fold of iPhone Duo while it's partly open. Earlier systems have no foldables.
            guard #available(iOS 27.1, *) else { return nil }
            return proxy.reservedRegions(kind: .division).first?.frame
        } action: { newFold in
            withAnimation(.snappy) { fold = newFold }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
            // Animate only real switches (e.g. unfolding), not the first measurement at launch.
            let switches = width > 0 && Self.isWide(newWidth) != isWide
            if switches {
                withAnimation(.snappy) { width = newWidth }
            } else {
                width = newWidth
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .fontDesign(.rounded)
        .animation(.snappy, value: fieldFocused)
        .task { TimeLog.capitalizeExistingNames(in: context) }
        .task(id: running?.persistentModelID) {
            // Widgets and the Live Activity follow the running timer (also checked at launch,
            // which ends a Live Activity left behind if the app was closed).
            await TimerSync.timerChanged(in: context)
        }
        .onChange(of: scenePhase) { _, phase in
            // Edits, deletes and new emoji since the last start/stop show up in widgets.
            guard phase == .background else { return }
            Task { await TimerSync.timerChanged(in: context) }
        }
        .task(id: categories.filter(\.emoji.isEmpty).map(\.persistentModelID)) {
            // New activities get an emoji from the on-device model, where there is one.
            await CategoryEmoji.assignMissing(to: categories)
        }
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

    // MARK: - Today pane

    /// Today's finished entries, always visible next to the main column on wide screens.
    private var todayPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            HistoryButton { showHistory = true }
                .frame(height: headerHeight)
                .padding(.horizontal, 20)
            todayList
                // Starts level with the top of the hero card in the main column.
                .contentMargins(.top, 0, for: .scrollContent)
        }
        .padding(.top, topPadding)
    }

    private var todayList: some View {
        HistoryList(
            entries: todayEntries.filter { !$0.isRunning },
            onEdit: { editing = $0 },
            onRestart: start,
            onDelete: { entry in
                withAnimation { TimeLog.delete(entry, in: context) }
            },
            // The main column's header already shows today's title and total.
            showsDayHeaders: false,
            resumableID: resumable?.persistentModelID,
            onResume: resume
        )
    }

    // MARK: - Mac

    /// Today fills the window: one row per activity (the running one on top, live), then
    /// the suggestion pills and the text field to start something new.
    private var macLayout: some View {
        VStack(spacing: 0) {
            TodayHeader(
                entries: todayEntries,
                showsStrip: false,
                resumableID: nil,
                onOpenHistory: { showHistory = true },
                onSelect: { editing = $0 },
                onResume: resume
            )
            .padding(.top, 24)

            DayBar(entries: todayEntries)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .opacity(todayEntries.isEmpty ? 0 : 1)

            TodayFocusView(
                entries: todayEntries,
                onResume: start,
                onStop: stop,
                onEdit: { editing = $0 },
                onDelete: { entry in TimeLog.delete(entry, in: context) }
            )

            VStack(alignment: .leading, spacing: 14) {
                pills
                inputRow
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 20)
        }
        // Easier to read than lines stretching across a wide window.
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Main column

    private var mainColumn: some View {
        VStack(spacing: 0) {
            if isLaptop, let fold {
                // Laptop mode: the card fills everything above the fold, like a desk clock.
                HeroView(running: running, namespace: heroNamespace, onStop: stop, showcase: true)
                    .padding(.horizontal, 14)
                    .padding(.top, topPadding)
                    .padding(.bottom, 12)
                    .frame(height: fold.minY)
                // Keep everything out of the hinge.
                Color.clear.frame(height: fold.height)
            }

            TodayHeader(
                entries: todayEntries,
                // The side pane lists today's entries instead, when there is one.
                showsStrip: !fieldFocused && !showsSidePane,
                // With a side pane, the History button sits atop it.
                showsHistoryButton: !showsSidePane,
                resumableID: resumable?.persistentModelID,
                onOpenHistory: { showHistory = true },
                onSelect: { editing = $0 },
                onResume: resume
            )
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            // Below the fold there's no screen edge to keep away from.
            .padding(.top, isLaptop ? 12 : topPadding)

            if !isLaptop {
                HeroView(running: running, namespace: heroNamespace, onStop: stop)
                    .padding(.horizontal, 14)
                    .padding(.top, 14)
                    .frame(minHeight: 180, maxHeight: isWide ? 560 : 390)
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 14) {
                pills
                inputRow
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 12)
        }
    }

    // MARK: - Pills

    private var pills: some View {
        FlowLayout(spacing: 8) {
            ForEach(suggestions, id: \.persistentModelID) { category in
                CategoryPill(name: category.name, hue: category.hue, emoji: category.emoji) {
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
