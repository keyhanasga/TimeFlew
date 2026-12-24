import SwiftUI

/// A filled, color-coded suggestion pill.
struct CategoryPill: View {
    enum Size { case regular, small }

    let name: String
    let hue: Double
    var size: Size = .regular
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(name)
                .lineLimit(1)
                .font(Theme.rounded(size == .regular ? .body : .subheadline, weight: .bold))
                .foregroundStyle(Color(textOnCategoryHue: hue))
                .padding(.horizontal, size == .regular ? 16 : 14)
                .padding(.vertical, size == .regular ? 10 : 8)
                .background(Color(categoryHue: hue), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(BouncyButtonStyle())
    }
}

/// Compact horizontal row of suggestions, used inside the entry editor.
struct SuggestionRow: View {
    let suggestions: [LogCategory]
    let onPick: (LogCategory) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(suggestions) { category in
                    CategoryPill(name: category.name, hue: category.hue, size: .small) {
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
