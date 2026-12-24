import SwiftUI

/// The fixed set of hues categories can use, plus the logic that picks a distinct
/// hue automatically for new categories.
enum CategoryPalette {
    /// 12 evenly spaced hues around the color wheel.
    static let hues: [Double] = (0..<12).map { Double($0) / 12 }

    /// Hand-tuned saturation/brightness per palette slot, so greens and cyans
    /// look as friendly as the reds and blues instead of neon.
    private static let tones: [(saturation: Double, brightness: Double)] = [
        (0.70, 0.93), // red
        (0.75, 0.97), // orange
        (0.68, 0.97), // yellow
        (0.62, 0.80), // lime
        (0.58, 0.72), // green
        (0.66, 0.70), // teal
        (0.70, 0.76), // cyan
        (0.68, 0.92), // azure
        (0.60, 0.92), // blue
        (0.56, 0.88), // violet
        (0.52, 0.88), // magenta
        (0.52, 0.96), // pink
    ]

    static func tone(for hue: Double) -> (saturation: Double, brightness: Double) {
        let normalized = hue - floor(hue)
        let index = Int((normalized * Double(hues.count)).rounded()) % hues.count
        return tones[index]
    }

    /// Picks the palette hue that is furthest from every hue already in use,
    /// so new categories look as different as possible from existing ones.
    static func nextHue(avoiding used: [Double]) -> Double {
        guard !used.isEmpty else { return hues[0] }
        return hues.max { a, b in
            minDistance(from: a, to: used) < minDistance(from: b, to: used)
        } ?? hues[0]
    }

    /// Distance between two hues around the wheel, in `0...0.5`.
    static func distance(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 1)
        return min(d, 1 - d)
    }

    /// Whether text on this hue should be dark (true for yellows, limes, cyans)
    /// rather than white, based on the color's relative luminance.
    static func prefersDarkText(hue: Double) -> Bool {
        let tone = tone(for: hue)
        let (r, g, b) = rgb(hue: hue, saturation: tone.saturation, brightness: tone.brightness)
        let luminance = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        return luminance > 0.4
    }

    private static func minDistance(from hue: Double, to used: [Double]) -> Double {
        used.map { distance(hue, $0) }.min() ?? 1
    }

    private static func linear(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    private static func rgb(hue: Double, saturation s: Double, brightness v: Double) -> (Double, Double, Double) {
        let h = (hue.truncatingRemainder(dividingBy: 1)) * 6
        let c = v * s
        let x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1))
        let m = v - c
        let (r, g, b): (Double, Double, Double) = switch Int(h) {
        case 0: (c, x, 0)
        case 1: (x, c, 0)
        case 2: (0, c, x)
        case 3: (0, x, c)
        case 4: (x, 0, c)
        default: (c, 0, x)
        }
        return (r + m, g + m, b + m)
    }
}

extension Color {
    init(categoryHue hue: Double) {
        let tone = CategoryPalette.tone(for: hue)
        self.init(hue: hue, saturation: tone.saturation, brightness: tone.brightness)
    }

    /// Readable text color for content placed on a category color.
    init(textOnCategoryHue hue: Double) {
        self = CategoryPalette.prefersDarkText(hue: hue) ? Color(white: 0.1) : .white
    }
}

extension LogCategory {
    var color: Color { Color(categoryHue: hue) }
    var textColor: Color { Color(textOnCategoryHue: hue) }
}
