import SwiftData
import SwiftUI

/// A filled, color-coded suggestion pill.
struct CategoryPill: View {
    enum Size { case regular, small }

    let name: String
    let hue: Double
    /// Shown before the name when there is one; VoiceOver reads only the name.
    var emoji: String = ""
    var size: Size = .regular
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(emoji.isEmpty ? name : "\(emoji) \(name)")
                .lineLimit(1)
                .font(Theme.rounded(size == .regular ? .body : .subheadline, weight: .bold))
                .foregroundStyle(Color(textOnCategoryHue: hue))
                .padding(.horizontal, size == .regular ? 16 : 14)
                .padding(.vertical, size == .regular ? 10 : 8)
                .background(Color(categoryHue: hue), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(BouncyButtonStyle())
        .accessibilityLabel(name)
    }
}

/// The round plus that starts something not in the suggestions; as tall as `CategoryPill`.
struct NewActivityChip: View {
    let action: () -> Void
    /// The height of a regular pill (a line of body text plus its padding), following Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 42

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(Theme.rounded(.body, weight: .heavy))
                .foregroundStyle(Theme.ink)
                // As tall as the pills beside it, and round.
                .frame(width: size, height: size)
                // The same soft circle as the settings button beside it.
                .background(Theme.ink.opacity(0.07), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(BouncyButtonStyle())
        .accessibilityLabel("New activity")
    }
}

/// A round chip beside "New Activity" that opens the list of activities to edit.
struct EditActivitiesChip: View {
    let action: () -> Void
    /// The same size as the + beside it: a regular pill's height, following Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 42

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape.fill")
                .font(Theme.rounded(.body, weight: .bold))
                .foregroundStyle(.secondary)
                // As tall as the pills beside it.
                .frame(width: size, height: size)
                .background(Theme.ink.opacity(0.07), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(BouncyButtonStyle())
        .accessibilityLabel("Edit activities")
    }
}

/// Compact horizontal row of suggestions, used inside the entry editor.
struct SuggestionRow: View {
    let suggestions: [LogCategory]
    let onPick: (LogCategory) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                // Explicit id: Xcode Cloud's toolchain doesn't see LogCategory as Identifiable here.
                ForEach(suggestions, id: \.persistentModelID) { category in
                    CategoryPill(name: category.name, hue: category.hue, emoji: category.emoji, size: .small) {
                        onPick(category)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
        .scrollIndicators(.hidden)
    }
}
