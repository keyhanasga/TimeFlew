import SwiftUI

/// The fixed set of hues categories can use, plus the logic that picks a distinct
/// hue automatically for new categories.
enum CategoryPalette {
    /// One palette color. Categories store only `id` (a position on the color wheel, kept
    /// for older data and sync), while the color drawn can be tuned freely.
    struct Swatch {
        let id: Double
        let hue: Double
        let saturation: Double
        let brightness: Double

        init(_ id: Double, hue: Double? = nil, _ saturation: Double, _ brightness: Double) {
            self.id = id
            self.hue = hue ?? id
            self.saturation = saturation
            self.brightness = brightness
        }
    }

    /// The 18 colors, in wheel order: the original twelve on whole twelfths, with six deeper
    /// shades on the half steps between them. Tones are hand-tuned so greens and cyans look
    /// as friendly as the reds and blues instead of neon.
    static let swatches: [Swatch] = [
        Swatch(0, 0.70, 0.93),                        // red
        Swatch(0.5 / 12, hue: 16 / 360, 0.68, 0.72),  // terracotta
        Swatch(1 / 12, 0.75, 0.97),                   // orange
        // Was a pale yellow, which washed out on the light background.
        Swatch(2 / 12, hue: 42 / 360, 0.85, 0.90),    // gold
        Swatch(3 / 12, 0.62, 0.80),                   // lime
        Swatch(3.5 / 12, hue: 80 / 360, 0.55, 0.58),  // moss
        Swatch(4 / 12, 0.58, 0.72),                   // green
        Swatch(5 / 12, 0.66, 0.70),                   // teal
        Swatch(5.5 / 12, hue: 172 / 360, 0.78, 0.52), // pine
        Swatch(6 / 12, 0.70, 0.76),                   // cyan
        Swatch(7 / 12, 0.68, 0.92),                   // azure
        Swatch(7.5 / 12, hue: 222 / 360, 0.68, 0.56), // navy
        Swatch(8 / 12, 0.60, 0.92),                   // blue
        Swatch(9 / 12, 0.56, 0.88),                   // violet
        Swatch(9.5 / 12, hue: 290 / 360, 0.55, 0.55), // plum
        Swatch(10 / 12, 0.52, 0.88),                  // magenta
        Swatch(10.5 / 12, hue: 335 / 360, 0.74, 0.76), // berry
        Swatch(11 / 12, 0.52, 0.96),                  // pink
    ]

    /// The stored values of every palette color.
    static let hues: [Double] = swatches.map(\.id)

    /// The palette color closest to a stored value.
    static func swatch(for hue: Double) -> Swatch {
        swatches.min { distance($0.id, hue) < distance($1.id, hue) } ?? swatches[0]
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
        let swatch = swatch(for: hue)
        let (r, g, b) = rgb(hue: swatch.hue, saturation: swatch.saturation, brightness: swatch.brightness)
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
        let swatch = CategoryPalette.swatch(for: hue)
        self.init(hue: swatch.hue, saturation: swatch.saturation, brightness: swatch.brightness)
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
