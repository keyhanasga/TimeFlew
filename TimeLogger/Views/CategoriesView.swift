import SwiftUI
import SwiftData

/// Every activity, to rename, recolor, re-emoji or delete. Deleting keeps the history.
struct CategoriesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query(filter: #Predicate<LogCategory> { !$0.isArchived }, sort: \LogCategory.name)
    private var categories: [LogCategory]

    @State private var editing: LogCategory?
    @State private var creating = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Activities")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.black))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 32, height: 32)
                        .background(Theme.ink.opacity(0.08), in: .circle)
                }
                .buttonStyle(BouncyButtonStyle())
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 22)
            .padding(.top, 24)
            .padding(.bottom, 12)

            if categories.isEmpty {
                newButton.padding(.horizontal, 16)
                ContentUnavailableView(
                    "No activities yet",
                    systemImage: "sparkles",
                    description: Text("Add one here, or start something and it shows up here.")
                )
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        newButton
                        ForEach(categories, id: \.persistentModelID) { category in
                            Button { editing = category } label: {
                                CategoryRow(category: category)
                            }
                            .buttonStyle(BouncyButtonStyle(pressedScale: 0.97))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .fontDesign(.rounded)
        .presentationCornerRadius(36)
        .presentationBackground(Theme.background)
        .sheet(item: $editing) { CategoryEditorView(category: $0) }
        .sheet(isPresented: $creating) { CategoryEditorView(category: nil) }
    }

    /// Defines a new activity without starting it.
    private var newButton: some View {
        Button { creating = true } label: {
            Label("New Activity", systemImage: "plus")
                .font(Theme.rounded(.body, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                // Outlined like the "New Activity" chip on the main screen.
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Theme.ink, lineWidth: 2)
                )
                .contentShape(.rect)
        }
        .buttonStyle(BouncyButtonStyle(pressedScale: 0.97))
    }
}

/// An activity in the list: its badge, its name and how much it was used this past week.
private struct CategoryRow: View {
    let category: LogCategory

    /// Time over the last 7 days, as a hint of which activities are still in use.
    private var lastWeek: String {
        let since = Date.now.addingTimeInterval(-7 * 24 * 3600)
        let entries: [TimeEntry] = category.entries ?? []
        let total = entries.reduce(0.0) { sum, entry in
            // Only the part of each session that falls inside the week.
            sum + max(0, (entry.end ?? .now).timeIntervalSince(max(entry.start, since)))
        }
        return total > 0
            ? String(localized: "\(total.shortDuration) in the past week")
            : String(localized: "Not used in the past week")
    }

    var body: some View {
        HStack(spacing: 14) {
            EmojiBadge(category: category, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(category.name)
                    .font(Theme.rounded(.body, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(lastWeek)
                    .font(Theme.rounded(.subheadline, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .background(Theme.card, in: .rect(cornerRadius: 24, style: .continuous))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Edits one activity: name, emoji and color, or deletes it while keeping its history.
/// With no activity, defines a new one (without starting it).
struct CategoryEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query private var allCategories: [LogCategory]

    /// The activity being edited; nil while defining a new one.
    private let category: LogCategory?
    @FocusState private var nameFocused: Bool

    @State private var name: String
    @State private var emoji: String
    @State private var hue: Double
    @State private var confirmingDelete = false
    @FocusState private var emojiFocused: Bool

    init(category: LogCategory?) {
        self.category = category
        _name = State(initialValue: category?.name ?? "")
        _emoji = State(initialValue: category?.emoji ?? "")
        // A new one starts on the color most unlike the others, as when starting something new.
        _hue = State(initialValue: category?.hue ?? 0)
    }

    private var isNew: Bool { category == nil }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Another activity already using the typed name, if any. A deleted one doesn't count
    /// when defining a new activity: saving brings it back instead.
    private var clash: LogCategory? {
        let key = SuggestionEngine.normalize(trimmedName)
        return allCategories.first { other in
            other.persistentModelID != category?.persistentModelID
                && !(isNew && other.isArchived)
                && SuggestionEngine.normalize(other.name) == key
        }
    }

    private var canSave: Bool { !trimmedName.isEmpty && clash == nil }

    var body: some View {
        VStack(spacing: 12) {
            nameCard
            palette
            if let clash {
                Text("“\(clash.name)” already exists.")
                    .font(Theme.rounded(.subheadline, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
            Spacer(minLength: 0)
            buttons
        }
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .padding(.bottom, 12)
        .background(Theme.background.ignoresSafeArea())
        .fontDesign(.rounded)
        .presentationDetents([.height(500)])
        .presentationCornerRadius(36)
        .presentationBackground(Theme.background)
        .animation(.snappy, value: hue)
        .animation(.snappy, value: clash == nil)
        .onAppear {
            if isNew {
                hue = CategoryPalette.nextHue(avoiding: allCategories.filter { !$0.isArchived }.map(\.hue))
                nameFocused = true
            }
        }
        .confirmationDialog(
            "Delete “\(category?.name ?? "")”?",
            isPresented: $confirmingDelete,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive, action: delete)
        } message: {
            Text("It won’t be suggested anymore. Time already logged stays in your history.")
        }
    }

    // MARK: - Pieces

    /// The activity's color with its emoji and name, both editable.
    private var nameCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(isNew ? "New Activity" : "Activity")
                    .textCase(.uppercase)
                    .kerning(1.1)
                    .opacity(0.8)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.black))
                        .frame(width: 32, height: 32)
                        .background(.white.opacity(0.25), in: .circle)
                }
                .buttonStyle(BouncyButtonStyle())
                .accessibilityLabel("Close")
            }
            .font(Theme.rounded(.caption, weight: .heavy))

            HStack(spacing: 12) {
                // One emoji; typing another replaces it. Left empty, one is picked automatically.
                TextField("Emoji", text: $emoji, prompt: Text(Image(systemName: "face.dashed")).foregroundStyle(Color(textOnCategoryHue: hue).opacity(0.5)))
                    .font(.system(size: 30))
                    .multilineTextAlignment(.center)
                    .focused($emojiFocused)
                    .frame(width: 56, height: 56)
                    // The same tile as the running card's emoji.
                    .background(
                        Color(textOnCategoryHue: hue).opacity(0.14),
                        in: .rect(cornerRadius: 56 * 0.3, style: .continuous)
                    )
                    .onChange(of: emoji) { _, new in
                        let picked = new.reversed().lazy.compactMap { CategoryEmoji.validated(String($0)) }.first ?? ""
                        if picked != new { emoji = picked }
                    }
                    .accessibilityLabel("Emoji")

                TextField("Name", text: $name, prompt: Text("Name it…").foregroundStyle(Color(textOnCategoryHue: hue).opacity(0.5)))
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .tint(Color(textOnCategoryHue: hue))
            }
        }
        .foregroundStyle(Color(textOnCategoryHue: hue))
        .padding(.horizontal, 22)
        .padding(.top, 16)
        .padding(.bottom, 22)
        .background(Color(categoryHue: hue), in: .rect(cornerRadius: 30, style: .continuous))
    }

    /// The activity colors, three rows of six.
    private var palette: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 12) {
            ForEach(CategoryPalette.hues, id: \.self) { option in
                let selected = CategoryPalette.distance(option, hue) < 0.01
                Button { hue = option } label: {
                    Circle()
                        .fill(Color(categoryHue: option))
                        .frame(width: 40, height: 40)
                        .overlay {
                            if selected {
                                Image(systemName: "checkmark")
                                    .font(.subheadline.weight(.black))
                                    .foregroundStyle(Color(textOnCategoryHue: option))
                            }
                        }
                        .padding(3)
                        .overlay(Circle().strokeBorder(Theme.ink, lineWidth: selected ? 2.5 : 0))
                }
                .buttonStyle(BouncyButtonStyle())
                .accessibilityLabel("Color \(CategoryPalette.hues.firstIndex(of: option).map { $0 + 1 } ?? 0)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(16)
        .background(Theme.card, in: .rect(cornerRadius: 30, style: .continuous))
    }

    private var buttons: some View {
        VStack(spacing: 8) {
            Button(action: save) {
                Text("Save")
                    .font(Theme.rounded(.title3, weight: .heavy))
                    .foregroundStyle(Theme.onInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .background(Theme.ink, in: .capsule)
                    .opacity(canSave ? 1 : 0.35)
            }
            .buttonStyle(BouncyButtonStyle(pressedScale: 0.96))
            .disabled(!canSave)

            if !isNew {
                Button(role: .destructive) { confirmingDelete = true } label: {
                    Text("Delete")
                        .font(Theme.rounded(.subheadline, weight: .bold))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Actions

    private func save() {
        guard canSave else { return }
        // A new name makes a new activity (or brings back a deleted one of that name).
        guard let target = category ?? TimeLog.category(named: trimmedName, in: context) else { return }
        target.name = trimmedName.capitalizingFirstLetter
        target.emoji = emoji
        target.hue = hue
        refreshOutsideTheApp()
        dismiss()
    }

    private func delete() {
        guard let category else { return }
        TimeLog.archive(category, in: context)
        refreshOutsideTheApp()
        dismiss()
    }

    /// Widgets and the Live Activity show names, emoji and colors too.
    private func refreshOutsideTheApp() {
        Task { await TimerSync.timerChanged(in: context) }
    }
}

#Preview("List") {
    CategoriesView()
        .modelContainer(PreviewData.container)
}

#Preview("New") {
    CategoryEditorView(category: nil)
        .modelContainer(PreviewData.container)
}

#Preview("Editor") {
    let container = PreviewData.container
    let category = (try? container.mainContext.fetch(FetchDescriptor<LogCategory>()))?.first
    if let category {
        CategoryEditorView(category: category)
            .modelContainer(container)
    }
}
