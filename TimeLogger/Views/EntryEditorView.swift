import SwiftUI
import SwiftData

/// Sheet for editing a finished entry: just what it was and how long it took.
/// The start time stays put; changing the duration moves the end.
struct EntryEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \LogCategory.name) private var categories: [LogCategory]
    @Query(sort: \TimeEntry.start, order: .reverse) private var entries: [TimeEntry]

    private let entry: TimeEntry
    private let initialHours: Int
    private let initialMinutes: Int

    @State private var name: String
    @State private var hours: Int
    @State private var minutes: Int
    @FocusState private var nameFocused: Bool
    /// Mirrors `nameFocused` so the chips can animate in and out; focus changes
    /// themselves don't run inside an animation transaction.
    @State private var showsSuggestions = false

    init(entry: TimeEntry) {
        self.entry = entry
        let totalMinutes = Int(entry.duration() / 60)
        initialHours = min(totalMinutes / 60, 23)
        initialMinutes = totalMinutes % 60
        _name = State(initialValue: entry.category?.name ?? "")
        _hours = State(initialValue: initialHours)
        _minutes = State(initialValue: initialMinutes)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var durationChanged: Bool {
        hours != initialHours || minutes != initialMinutes
    }

    private var canSave: Bool {
        !trimmedName.isEmpty && (!durationChanged || hours * 60 + minutes > 0)
    }

    /// Color of the activity the name currently points to (or the one a new name would get).
    private var hue: Double {
        let key = SuggestionEngine.normalize(trimmedName)
        return categories.first { SuggestionEngine.normalize($0.name) == key }?.hue
            ?? CategoryPalette.nextHue(avoiding: categories.map(\.hue))
    }

    private var suggestions: [LogCategory] {
        let key = SuggestionEngine.normalize(trimmedName)
        return Array(
            TimeLog.suggestions(categories: categories, entries: entries, query: nameFocused ? name : "")
                .filter { SuggestionEngine.normalize($0.name) != key }
                .prefix(8)
        )
    }

    var body: some View {
        VStack(spacing: 12) {
            // Suggestions only appear while the name is being edited, above the name.
            if showsSuggestions && !suggestions.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(suggestions, id: \.persistentModelID) { category in
                            CategoryPill(name: category.name, hue: category.hue, emoji: category.emoji, size: .small) {
                                withAnimation(.snappy) { name = category.name }
                                nameFocused = false
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
                .transition(.offset(y: -16).combined(with: .opacity).combined(with: .scale(scale: 0.95, anchor: .top)))
            }

            nameCard
                .padding(.horizontal, 16)

            durationWheel
                .padding(.horizontal, 16)

            Spacer(minLength: 0)

            buttons
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
        .padding(.top, 20)
        .background(Theme.background.ignoresSafeArea())
        .fontDesign(.rounded)
        .presentationDetents([.height(560)])
        .presentationCornerRadius(36)
        .presentationBackground(Theme.background)
        .animation(.snappy, value: hue)
        .onChange(of: nameFocused) { _, focused in
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                showsSuggestions = focused
            }
        }
    }

    // MARK: - Pieces

    /// Big colored card with the editable name, in the activity's color.
    private var nameCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(entry.start.formatted(.dateTime.weekday(.wide).hour().minute()))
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

            TextField("Activity", text: $name)
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .focused($nameFocused)
                .submitLabel(.done)
                .tint(Color(textOnCategoryHue: hue))
        }
        .foregroundStyle(Color(textOnCategoryHue: hue))
        .padding(.horizontal, 22)
        .padding(.top, 16)
        .padding(.bottom, 22)
        .background(Color(categoryHue: hue), in: .rect(cornerRadius: 30, style: .continuous))
    }

    /// Standard iOS wheels for hours and minutes, on a white card.
    private var durationWheel: some View {
        HStack(spacing: 0) {
            Picker("Hours", selection: $hours) {
                ForEach(0..<24, id: \.self) { Text("\($0) hr").tag($0) }
            }
            Picker("Minutes", selection: $minutes) {
                ForEach(0..<60, id: \.self) { Text("\($0) min").tag($0) }
            }
        }
        .pickerStyle(.wheel)
        .font(Theme.rounded(.title3, weight: .bold))
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Theme.card, in: .rect(cornerRadius: 30, style: .continuous))
        .accessibilityLabel("Duration")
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

            Button(role: .destructive) {
                TimeLog.delete(entry, in: context)
                dismiss()
            } label: {
                Text("Delete")
                    .font(Theme.rounded(.subheadline, weight: .bold))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    // The whole row is the button, not just the word.
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Save

    private func save() {
        guard let category = TimeLog.category(named: trimmedName, in: context) else { return }
        let previous = entry.category
        entry.category = category
        // Only touch the end when the duration was actually changed, so untouched
        // entries keep their exact seconds.
        if durationChanged {
            entry.end = entry.start.addingTimeInterval(TimeInterval((hours * 60 + minutes) * 60))
        }
        // Renaming may leave the old name unused; drop it so it stops being suggested.
        if let previous, previous.persistentModelID != category.persistentModelID {
            TimeLog.removeIfUnused(previous, ignoring: entry, in: context)
        }
        dismiss()
    }
}

#Preview {
    let container = PreviewData.idleContainer
    let entry = (try? container.mainContext.fetch(FetchDescriptor<TimeEntry>()))?.first
    if let entry {
        EntryEditorView(entry: entry)
            .modelContainer(container)
    }
}
