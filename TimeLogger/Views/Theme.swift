import SwiftUI
import UIKit

/// App-wide colors and fonts for the "bright & soft" look.
enum Theme {
    /// Warm off-white in light mode, warm near-black in dark mode.
    static let background = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1)
            : UIColor(red: 0.97, green: 0.96, blue: 0.94, alpha: 1)
    })

    /// Raised surfaces (input field, idle hero, rows).
    static let card = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.15, green: 0.15, blue: 0.16, alpha: 1)
            : .white
    })

    /// Primary text and the bold "go" button.
    static let ink = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.97, green: 0.96, blue: 0.94, alpha: 1)
            : UIColor(red: 0.11, green: 0.11, blue: 0.13, alpha: 1)
    })

    /// Text drawn on top of `ink`.
    static let onInk = background

    static func rounded(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

/// Springy press feedback for big tappable things.
struct BouncyButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.92

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

/// Lays children out on two lines (or one, when `singleLine`), for a strip that scrolls
/// sideways. Children keep their order, reading the first line then the second, which is
/// split off where the two lines come out closest in length.
struct TwoLineLayout: Layout {
    var spacing: CGFloat = 8
    /// Keeps everything on one line.
    var singleLine = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = arrange(subviews)
        let width = lines.map(\.width).max() ?? 0
        let height = lines.filter { !$0.indices.isEmpty }.map(\.height)
        return CGSize(width: width, height: height.reduce(0, +) + spacing * CGFloat(max(0, height.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in arrange(subviews) where !line.indices.isEmpty {
            var x = bounds.minX
            for index in line.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += line.height + spacing
        }
    }

    private struct Line {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews) -> [Line] {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        guard !sizes.isEmpty else { return [] }
        func width(_ range: Range<Int>) -> CGFloat {
            range.isEmpty ? 0 : sizes[range].reduce(0) { $0 + $1.width } + spacing * CGFloat(range.count - 1)
        }
        let all = 0..<sizes.count
        if singleLine {
            return [Line(indices: Array(all), width: width(all), height: sizes.map(\.height).max() ?? 0)]
        }
        // The first line takes children 0..<split; pick the split with the shortest longer line.
        // Ties keep the first line the longer one.
        let split = (1...max(1, sizes.count)).min { a, b in
            max(width(0..<a), width(a..<sizes.count)) < max(width(0..<b), width(b..<sizes.count))
        } ?? sizes.count
        return [0..<min(split, sizes.count), min(split, sizes.count)..<sizes.count].map { range in
            Line(
                indices: Array(range),
                width: width(range),
                height: sizes[range].map(\.height).max() ?? 0
            )
        }
    }
}

/// Lays children out left-to-right, wrapping onto new lines like words in a paragraph.
struct FlowLayout: Layout {
    var spacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews: subviews, width: proposal.width ?? .infinity)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(subviews: subviews, width: bounds.width)
        for row in rows {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row {
        var indices: [Int] = []
        var y: CGFloat = 0
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(subviews: Subviews, width maxWidth: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            var row = rows[rows.count - 1]
            if !row.indices.isEmpty && row.width + spacing + size.width > maxWidth {
                let nextY = row.y + row.height + spacing
                rows.append(Row(y: nextY))
                row = rows[rows.count - 1]
            }
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows.filter { !$0.indices.isEmpty }
    }
}
