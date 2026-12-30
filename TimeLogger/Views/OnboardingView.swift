import SwiftData
import SwiftUI

/// First launch: one page on what the app does, then an optional quick pick of activities
/// for people who like to set things up first. Everything here can also be done later.
struct OnboardingView: View {
    let onFinish: () -> Void

    private enum Step { case welcome, activities }
    @State private var step = Step.welcome

    private let slide = Animation.spring(response: 0.5, dampingFraction: 0.86)

    var body: some View {
        ZStack {
            switch step {
            case .welcome:
                WelcomePage { withAnimation(slide) { step = .activities } }
                    .transition(.move(edge: .leading).combined(with: .opacity))
            case .activities:
                ActivitiesPage(onBack: { withAnimation(slide) { step = .welcome } }, onFinish: onFinish)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        // A readable column on iPad and the Mac.
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .fontDesign(.rounded)
    }
}

// MARK: - Welcome

private struct WelcomePage: View {
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Time Flew")
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.ink)
                    Text("A really simple way to see where your time goes.")
                        .font(Theme.rounded(.title3, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 6)

                    SampleDay()
                        .padding(.vertical, 36)

                    VStack(alignment: .leading, spacing: 24) {
                        Point(
                            symbol: "play.fill", hue: 0,
                            title: "Tap what you’re doing",
                            detail: "The clock starts. No forms, no projects."
                        )
                        Point(
                            symbol: "arrow.right.arrow.left", hue: 7.0 / 12,
                            title: "Switch in one tap",
                            detail: "Starting the next thing stops the last one."
                        )
                        Point(
                            symbol: "chart.bar.fill", hue: 4.0 / 12,
                            title: "See where it flew",
                            detail: "Your day in colors, in the app and on your Home Screen."
                        )
                    }
                }
                .padding(.top, 56)
                .padding(.horizontal, 28)
            }
            .scrollBounceBehavior(.basedOnSize)

            PrimaryButton(title: Text("Continue"), action: onContinue)
                .padding(.horizontal, 28)
                .padding(.bottom, 16)
        }
    }
}

/// A made-up day as colored blocks that pop in one after another, like the app's timeline.
private struct SampleDay: View {
    private let blocks: [(emoji: String, hue: Double, share: Double)] = [
        ("💻", 7.0 / 12, 3), ("☕️", 1.0 / 12, 1), ("📞", 9.0 / 12, 1.4),
        ("🏃", 4.0 / 12, 1.8), ("📖", 11.0 / 12, 1.3),
    ]
    @State private var shown = false

    var body: some View {
        GeometryReader { proxy in
            let spacing: CGFloat = 5
            let total = blocks.reduce(0) { $0 + $1.share }
            let usable = proxy.size.width - spacing * CGFloat(blocks.count - 1)
            HStack(spacing: spacing) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(categoryHue: block.hue))
                        .overlay { Text(block.emoji).font(.system(size: 22)) }
                        .frame(width: usable * block.share / total)
                        .scaleEffect(shown ? 1 : 0.4)
                        .opacity(shown ? 1 : 0)
                        .animation(
                            .spring(response: 0.5, dampingFraction: 0.6).delay(0.2 + Double(index) * 0.09),
                            value: shown
                        )
                }
            }
        }
        .frame(height: 58)
        .onAppear { shown = true }
        .accessibilityHidden(true)
    }
}

/// One line of the explanation: a colored badge, a bold title and a short detail.
private struct Point: View {
    let symbol: String
    let hue: Double
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .black))
                .foregroundStyle(Color(textOnCategoryHue: hue))
                .frame(width: 44, height: 44)
                .background(Color(categoryHue: hue), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.rounded(.headline, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(Theme.rounded(.subheadline, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Activities

/// Tap the things you spend time on; each one lights up in the color it will have.
/// Your own go in the field at the bottom. Nothing is required.
private struct ActivitiesPage: View {
    let onBack: () -> Void
    let onFinish: () -> Void

    @Environment(\.modelContext) private var context
    @Query private var existing: [LogCategory]

    private struct Choice: Identifiable, Hashable {
        var name: String
        var emoji: String
        var id: String { SuggestionEngine.normalize(name) }
    }

    @State private var choices = ActivitiesPage.presets
    /// Picked activities and the color each got when picked (kept, so colors don't shuffle).
    @State private var picked: [String: Double] = [:]
    /// Pick order, so activities are created in the order they were chosen.
    @State private var order: [String] = []
    @State private var custom = ""
    @FocusState private var fieldFocused: Bool

    private static var presets: [Choice] {
        [
            Choice(name: String(localized: "Work"), emoji: "💼"),
            Choice(name: String(localized: "Study"), emoji: "📚"),
            Choice(name: String(localized: "Meetings"), emoji: "👥"),
            Choice(name: String(localized: "Email"), emoji: "📧"),
            Choice(name: String(localized: "Exercise"), emoji: "🏃"),
            Choice(name: String(localized: "Reading"), emoji: "📖"),
            Choice(name: String(localized: "Cooking"), emoji: "🍳"),
            Choice(name: String(localized: "Commute"), emoji: "🚌"),
            Choice(name: String(localized: "Chores"), emoji: "🧹"),
            Choice(name: String(localized: "Family"), emoji: "👨‍👩‍👧"),
            Choice(name: String(localized: "Friends"), emoji: "🥳"),
            Choice(name: String(localized: "Gaming"), emoji: "🎮"),
            Choice(name: String(localized: "Break"), emoji: "☕️"),
            Choice(name: String(localized: "Hobby"), emoji: "🎨"),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 40, height: 40)
                    .background(Theme.card, in: .circle)
            }
            .buttonStyle(BouncyButtonStyle())
            .accessibilityLabel("Back")
            .padding(.horizontal, 28)
            .padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("What fills your days?")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.ink)
                    Text("Pick a few to start with. You can add more any time, right as you start them.")
                        .font(Theme.rounded(.body, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)

                    FlowLayout(spacing: 10) {
                        ForEach(choices) { choice in
                            pill(choice)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .padding(.top, 28)

                    addField
                        .padding(.top, 20)
                }
                .padding(.top, 20)
                .padding(.horizontal, 28)
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)

            PrimaryButton(
                title: order.isEmpty
                    ? Text("Skip for Now")
                    : Text("Add ^[\(order.count) Activity](inflect: true)"),
                action: finish
            )
            .padding(.horizontal, 28)
            .padding(.bottom, 16)
            .animation(.snappy, value: order.isEmpty)
        }
        .sensoryFeedback(.selection, trigger: order)
    }

    private func pill(_ choice: Choice) -> some View {
        let hue = picked[choice.id]
        return Button { toggle(choice) } label: {
            HStack(spacing: 6) {
                if !choice.emoji.isEmpty { Text(choice.emoji) }
                Text(choice.name).lineLimit(1)
                if hue != nil {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .black))
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .font(Theme.rounded(.body, weight: .bold))
            .foregroundStyle(hue.map { Color(textOnCategoryHue: $0) } ?? Theme.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background {
                if let hue {
                    Capsule().fill(Color(categoryHue: hue))
                } else {
                    Capsule().fill(Theme.card)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(BouncyButtonStyle())
        .accessibilityLabel(choice.name)
        .accessibilityAddTraits(hue != nil ? .isSelected : [])
    }

    /// "Something else…" with a plus: adds a picked pill of your own.
    private var addField: some View {
        HStack(spacing: 8) {
            TextField("Something else", text: $custom, prompt: Text("Something else…").foregroundStyle(.secondary))
                .font(Theme.rounded(.body, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .focused($fieldFocused)
                .submitLabel(.done)
                .onSubmit(addCustom)
                .padding(.leading, 18)

            Button(action: addCustom) {
                Image(systemName: "plus")
                    .font(.body.weight(.black))
                    .foregroundStyle(Theme.onInk)
                    .frame(width: 40, height: 40)
                    .background(Theme.ink, in: .circle)
            }
            .buttonStyle(BouncyButtonStyle(pressedScale: 0.85))
            .disabled(trimmedCustom.isEmpty)
            .opacity(trimmedCustom.isEmpty ? 0.3 : 1)
            .accessibilityLabel("Add")
        }
        .padding(4)
        .background(Theme.card, in: .capsule)
    }

    private var trimmedCustom: String {
        custom.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func toggle(_ choice: Choice) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
            if picked[choice.id] != nil {
                picked[choice.id] = nil
                order.removeAll { $0 == choice.id }
            } else {
                pick(choice)
            }
        }
    }

    /// Gives the activity the color it will be created with: the one furthest from colors
    /// already in use (existing activities and the ones picked here).
    private func pick(_ choice: Choice) {
        let used = existing.map(\.hue) + Array(picked.values)
        picked[choice.id] = CategoryPalette.nextHue(avoiding: used)
        order.append(choice.id)
    }

    private func addCustom() {
        let name = trimmedCustom.capitalizingFirstLetter
        guard !name.isEmpty else { return }
        let choice = Choice(name: name, emoji: "")
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
            // Typing one of the suggestions just picks it.
            if let match = choices.first(where: { $0.id == choice.id }) {
                if picked[match.id] == nil { pick(match) }
            } else {
                choices.append(choice)
                pick(choice)
            }
        }
        custom = ""
    }

    private func finish() {
        for id in order {
            guard let choice = choices.first(where: { $0.id == id }), let hue = picked[id] else { continue }
            let isNew = !existing.contains { SuggestionEngine.normalize($0.name) == id }
            guard let category = TimeLog.category(named: choice.name, in: context) else { continue }
            // An activity that already exists (e.g. synced from another device) keeps its look.
            if isNew {
                category.hue = hue
                // Your own get an emoji from the on-device model later, where there is one.
                category.emoji = choice.emoji
            }
        }
        onFinish()
    }
}

// MARK: - Shared

/// The big ink button at the bottom of each page.
private struct PrimaryButton: View {
    let title: Text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            title
                .font(Theme.rounded(.headline, weight: .heavy))
                .foregroundStyle(Theme.onInk)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Theme.ink, in: .capsule)
        }
        .buttonStyle(BouncyButtonStyle(pressedScale: 0.96))
    }
}

#Preview("Onboarding") {
    OnboardingView {}
        .modelContainer(for: [LogCategory.self, TimeEntry.self], inMemory: true)
}

#Preview("Activities") {
    ActivitiesPage(onBack: {}, onFinish: {})
        .background(Theme.background)
        .fontDesign(.rounded)
        .modelContainer(for: [LogCategory.self, TimeEntry.self], inMemory: true)
}
