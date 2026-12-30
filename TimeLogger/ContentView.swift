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
    @State private var showCategories = false
    /// The current top safe-area inset; it changes with the display and orientation.
    @State private var topInset: CGFloat = 0
    /// The current bottom safe-area inset; zero on the Mac, where there's no home indicator.
    @State private var bottomInset: CGFloat = 0
    /// The hinge area while iPhone Duo is partly folded; nil when flat or closed.
    /// Taller than wide when folded like a book, wider than tall when folded like a laptop.
    @State private var fold: CGRect?
    /// The window's size, for choosing between one column and two pages.
    @State private var size: CGSize = .zero
    /// Today's cards showing their sessions; kept here so it survives fold changes.
    @State private var expandedActivities: Set<AnyHashable> = []
    @FocusState private var fieldFocused: Bool
    /// Whether the "New" chip is open as a name field.
    @State private var isAddingNew = false
    /// Set once the welcome has been shown (or wasn't needed), so it never comes back.
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var showOnboarding = false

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
        if trimmedQuery.isEmpty {
            // Today's activities already have their own cards, with play buttons.
            let today = Set(todayEntries.compactMap { $0.category?.persistentModelID })
            ranked.removeAll { today.contains($0.persistentModelID) }
        }
        // The best few, enough for two scrolling lines; typing in "New" searches them all.
        return Array(ranked.prefix(trimmedQuery.isEmpty ? 10 : 8))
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

    /// Space above the header. Some screens (e.g. iPhone Duo's outer display, camera on
    /// the side) have almost no top safe area, so keep a minimum distance from the edge.
    private var topPadding: CGFloat { max(8, 28 - topInset) }

    /// Space below the start panel. Phones already keep it above the home indicator; windows
    /// with no bottom safe area (the Mac) would otherwise have it sitting on the edge.
    private var bottomPadding: CGFloat { max(8, 20 - bottomInset) }

    var body: some View {
        Group {
            if let fold, fold.width >= fold.height {
                // iPhone Duo folded like a laptop: today above the fold, starting below it.
                VStack(spacing: 0) {
                    today().frame(height: fold.minY)
                    Color.clear.frame(height: fold.height)
                    starter.frame(maxHeight: .infinity, alignment: .bottom)
                }
            } else if let pages {
                // Past days on the left page, today and starting on the right. One view for
                // both book-folded and fully open, so unfolding slides the split over smoothly.
                twoPages(leftWidth: pages.leftWidth, gap: pages.gap)
            } else {
                VStack(spacing: 0) {
                    today()
                    starter
                }
                // Easier to read than lines stretching across a wide screen.
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .background {
            // Measured on a background that always fills the screen, so changing the
            // layout around the fold can't change the measurement (and loop).
            Color.clear.onGeometryChange(for: CGRect?.self) { proxy in
                // The fold of iPhone Duo while it's partly open. Earlier systems have no foldables.
                guard #available(iOS 27.1, *) else { return nil }
                return proxy.reservedRegions(kind: .division).first?.frame
            } action: { newFold in
                withAnimation(.snappy) { fold = newFold }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .fontDesign(.rounded)
        .animation(.snappy, value: fieldFocused)
        .task { TimeLog.capitalizeExistingNames(in: context) }
        .task {
            // The welcome is for brand-new users only; anyone with data (including from
            // another device) goes straight to the app.
            guard !hasSeenOnboarding else { return }
            if categories.isEmpty && entries.isEmpty {
                showOnboarding = true
            } else {
                hasSeenOnboarding = true
            }
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView {
                hasSeenOnboarding = true
                showOnboarding = false
            }
        }
        .task(id: running?.persistentModelID) {
            // Widgets and the Live Activity follow the running timer (also checked at launch,
            // which updates or ends a Live Activity left behind if the app was closed).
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
        .sheet(item: $editing) { EntryEditorView(entry: $0) }
        .sheet(isPresented: $showCategories) {
            CategoriesView()
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showHistory) {
            HistorySheet(onRestart: start)
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(36)
        }
        .sensoryFeedback(.start, trigger: running?.persistentModelID) { _, new in new != nil }
        .sensoryFeedback(.stop, trigger: running?.persistentModelID) { _, new in new == nil }
    }

    // MARK: - Today

    /// Today's total and color bar, then one card per activity: the running one live,
    /// the others ready to pick back up.
    private func today(showsHistoryButton: Bool = true) -> some View {
        VStack(spacing: 0) {
            TodayHeader(
                entries: todayEntries,
                showsStrip: false,
                showsHistoryButton: showsHistoryButton,
                resumableID: nil,
                onOpenHistory: { showHistory = true },
                onSelect: { editing = $0 },
                onResume: { _ in }
            )
            .padding(.top, topPadding)

            DayBar(entries: todayEntries)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .opacity(todayEntries.isEmpty ? 0 : 1)

            TodayFocusView(
                entries: todayEntries,
                onResume: start,
                onStop: stop,
                onEdit: { editing = $0 },
                onDelete: { entry in TimeLog.delete(entry, in: context) },
                expanded: $expandedActivities,
                neverLogged: entries.isEmpty,
                hasActivities: !suggestions.isEmpty
            )
            .scrollDismissesKeyboard(.immediately)
        }
        .contentShape(.rect)
        // Tapping anywhere above the panel closes the keyboard (and an empty "New" field).
        .simultaneousGesture(TapGesture().onEnded { fieldFocused = false }, isEnabled: fieldFocused)
    }

    /// A wide, landscape-shaped window with room for history beside today, as on a fully
    /// open iPhone Duo or iPad in landscape. The Mac keeps its single Today column.
    private var isWide: Bool {
        size.width >= 800 && size.width > size.height && !ProcessInfo.processInfo.isiOSAppOnMac
    }

    /// Where the two pages split: at the hinge when iPhone Duo is folded like a book; when
    /// it's fully open (or another wide window), today gets the bigger share, about 60%.
    /// Nil for a single column.
    private var pages: (leftWidth: CGFloat, gap: CGFloat)? {
        if let fold, fold.height > fold.width {
            return (fold.minX, fold.width)
        }
        return isWide ? ((size.width - 20) * 0.4, 20) : nil
    }

    /// History on the left, today and the start panel on the right.
    private func twoPages(leftWidth: CGFloat, gap: CGFloat) -> some View {
        HStack(spacing: 0) {
            historyPane
                // Matches the right page's inner margin, so the gutter is even on both sides.
                .padding(.trailing, 20)
                .frame(width: leftWidth)
            Color.clear.frame(width: gap)
            VStack(spacing: 0) {
                today(showsHistoryButton: false)
                starter
            }
        }
    }

    /// Earlier days, for the left page of iPhone Duo folded like a book (today is on the right).
    private var historyPane: some View {
        // No title of its own: the day headers are enough, and Today stays the one big title.
        HistoryList(
            entries: entries.filter { !$0.isRunning && !Calendar.current.isDateInToday($0.start) },
            onEdit: { editing = $0 },
            onRestart: start,
            onDelete: { entry in withAnimation { TimeLog.delete(entry, in: context) } },
            plain: true,
            // Only earlier days live on this page, so it's empty on the first day of use.
            emptyTitle: "Earlier Days Go Here",
            emptyMessage: "Tomorrow, today moves over to this side.",
            emptySymbol: "calendar"
        )
        .padding(.top, topPadding)
    }

    /// One panel for starting something: suggestions and a "New" chip that opens a name field.
    private var starter: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Left out when empty, so it doesn't leave a double gap above the field.
            if !suggestions.isEmpty || !isAddingNew {
                pills
            }

            if isAddingNew {
                inputRow
                    .padding(.horizontal, 14)
                    .transition(.scale(scale: 0.9, anchor: .topLeading).combined(with: .opacity))
            }
        }
        // No horizontal padding: the pills scroll right up to the panel's edges.
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: .rect(cornerRadius: 30, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 14, y: 4)
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, bottomPadding)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: isAddingNew)
        .onChange(of: fieldFocused) { _, focused in
            // Leaving an empty field folds it back into the chip.
            if !focused && trimmedQuery.isEmpty { isAddingNew = false }
        }
    }

    // MARK: - Pills

    /// The activities, then the + for a new one, then the settings button. One line when they
    /// fit; otherwise two lines that scroll sideways together.
    private var pills: some View {
        ScrollView(.horizontal) {
            // A couple of activities sit on one line; from three on, they share two.
            TwoLineLayout(spacing: 8, singleLine: suggestions.count < 3) { pillItems }
                // Room for the pills' press bounce, which the scroll view would clip.
                .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, 14, for: .scrollContent)
        // Pills fade out at the panel's edges instead of being cut off sharply.
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 14)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 14)
            }
        }
        .padding(.vertical, -4)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: suggestions.map(\.persistentModelID))
    }

    @ViewBuilder
    private var pillItems: some View {
        ForEach(suggestions, id: \.persistentModelID) { category in
            CategoryPill(name: category.name, hue: category.hue, emoji: category.emoji) {
                start(category)
            }
            .transition(.scale.combined(with: .opacity))
        }
        if !isAddingNew {
            NewActivityChip { isAddingNew = true }
                .transition(.scale.combined(with: .opacity))
            // All activities, to rename, recolor or delete.
            if categories.contains(where: { !$0.isArchived }) {
                EditActivitiesChip { showCategories = true }
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }

    // MARK: - Input

    /// The "New" chip opened up: a name field with its start button inside.
    private var inputRow: some View {
        HStack(spacing: 8) {
            TextField(
                "What are you doing?",
                text: $query,
                prompt: Text("Name it…").foregroundStyle(.secondary)
            )
            .font(Theme.rounded(.body, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .focused($fieldFocused)
            .submitLabel(.go)
            .onSubmit(startFromQuery)
            .padding(.leading, 18)
            .onAppear { fieldFocused = true }

            Button(action: startFromQuery) {
                Image(systemName: "play.fill")
                    .font(.body.weight(.black))
                    .foregroundStyle(Color(textOnCategoryHue: goHue))
                    .frame(width: 40, height: 40)
                    .background(Color(categoryHue: goHue), in: .circle)
            }
            .buttonStyle(BouncyButtonStyle(pressedScale: 0.85))
            .disabled(trimmedQuery.isEmpty)
            .opacity(trimmedQuery.isEmpty ? 0.35 : 1)
            .accessibilityLabel(trimmedQuery.isEmpty ? String(localized: "Start") : String(localized: "Start \(trimmedQuery)"))
        }
        .padding(4)
        .background(Theme.background, in: .capsule)
        .animation(.snappy, value: goHue)
    }

    // MARK: - Actions

    private func start(_ category: LogCategory) {
        withAnimation(bounce) {
            TimeLog.start(category, in: context)
            query = ""
            isAddingNew = false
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
            TimeLog.stopRunning(in: context)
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

#Preview("First log") {
    ContentView()
        .modelContainer(PreviewData.newUserContainer)
}

#Preview("Two activities") {
    ContentView()
        .modelContainer(PreviewData.twoActivitiesContainer)
}
