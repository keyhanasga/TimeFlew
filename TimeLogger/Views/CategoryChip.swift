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

/// The pill that starts something not in the suggestions; same size as `CategoryPill`.
struct NewActivityChip: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("New Activity", systemImage: "plus")
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .font(Theme.rounded(.body, weight: .bold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                // Outlined, unlike the filled activity pills: it makes something new.
                .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 2))
                .contentShape(.capsule)
        }
        .buttonStyle(BouncyButtonStyle())
        .accessibilityLabel("New activity")
    }
}

/// A round chip beside "New Activity" that opens the list of activities to edit.
struct EditActivitiesChip: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape.fill")
                .font(Theme.rounded(.body, weight: .bold))
                .foregroundStyle(.secondary)
                // As tall as the pills beside it.
                .padding(10)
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
