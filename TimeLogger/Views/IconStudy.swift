#if DEBUG
import SwiftUI

/// App icon studies: "WTF" built from activity colors on the app's light background.
/// Drawn in a 1024×1024 space so any of them can be exported as the real icon.
enum IconStyle: String, CaseIterable, Identifiable {
    case blocks = "1 · Blocks"
    case slices = "2 · Slices"
    case cards = "3 · Cards"
    case pills = "4 · Pills"

    var id: String { rawValue }
}

struct IconArt: View {
    let style: IconStyle

    /// The app's light background.
    private let background = Color(red: 0.97, green: 0.96, blue: 0.94)
    /// Nine palette colors, in an order that keeps neighbors distinct. No yellow or lime:
    /// they vanish on the light background.
    private let colors: [Color] = [0, 7, 1, 9, 4, 11, 6, 0, 8].map { Color(categoryHue: Double($0) / 12) }

    private let stroke: CGFloat = 80

    var body: some View {
        Canvas { context, size in
            let scale = size.width / 1024
            context.scaleBy(x: scale, y: scale)
            context.fill(Path(CGRect(x: 0, y: 0, width: 1024, height: 1024)), with: .color(background))
            switch style {
            case .blocks: drawBlocks(in: context)
            case .slices: drawSlices(in: context)
            case .cards: drawCards(in: context)
            case .pills: drawPills(in: context)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    // MARK: Letter geometry

    /// One straight stroke of a letter.
    private struct Segment {
        var from: CGPoint
        var to: CGPoint
    }

    /// The boxes the three letters sit in, centered on the icon.
    private var boxes: (w: CGRect, t: CGRect, f: CGRect) {
        let height: CGFloat = 330
        let top = 512 - height / 2
        // The F is as wide as the T, so its middle bar has room to stand apart from the stem.
        let widths: [CGFloat] = [340, 215, 215]
        let gap: CGFloat = 44
        var x = (1024 - widths.reduce(0, +) - gap * 2) / 2
        var rects: [CGRect] = []
        for width in widths {
            rects.append(CGRect(x: x, y: top, width: width, height: height))
            x += width + gap
        }
        return (rects[0], rects[1], rects[2])
    }

    /// Maps unit coordinates inside `box` (inset so round caps stay inside it).
    private func point(_ box: CGRect, _ x: CGFloat, _ y: CGFloat) -> CGPoint {
        let inset = box.insetBy(dx: stroke / 2, dy: stroke / 2)
        return CGPoint(x: inset.minX + inset.width * x, y: inset.minY + inset.height * y)
    }

    /// Every stroke of "WTF", in drawing order. Strokes that meet another one at a corner
    /// (T and F) stop `gap` short of it, so each reads as its own block; the W's strokes meet
    /// at points, so they're pulled apart at those ends only.
    private func segments(gap: CGFloat) -> [Segment] {
        let (w, t, f) = boxes
        let wPoints = [(0.0, 0.0), (0.25, 1.0), (0.5, 0.12), (0.75, 1.0), (1.0, 0.0)]
            .map { point(w, $0.0, $0.1) }
        // How far a W stroke backs off at a shared point.
        // The W's strokes meet at sharp angles, so pulling them apart would eat them;
        // they overlap instead, each with a thin outline of background (see `drawStrokes`).
        let wTrim: CGFloat = 0
        func trimmed(_ a: CGPoint, _ b: CGPoint, start: Bool, end: Bool) -> Segment {
            let dx = b.x - a.x, dy = b.y - a.y
            let length = max(1, sqrt(dx * dx + dy * dy))
            let ux = dx / length, uy = dy / length
            let from = start ? CGPoint(x: a.x + ux * wTrim, y: a.y + uy * wTrim) : a
            let to = end ? CGPoint(x: b.x - ux * wTrim, y: b.y - uy * wTrim) : b
            return Segment(from: from, to: to)
        }
        // A stroke that starts against another one begins a full width plus the gap away.
        let clear = stroke + gap
        let tBar = point(t, 0, 0).y
        let fStem = point(f, 0, 0).x
        let fTop = point(f, 0, 0).y
        let fMid = point(f, 0, 0.5).y
        return [
            trimmed(wPoints[0], wPoints[1], start: false, end: true),
            trimmed(wPoints[1], wPoints[2], start: true, end: true),
            trimmed(wPoints[2], wPoints[3], start: true, end: true),
            trimmed(wPoints[3], wPoints[4], start: true, end: false),
            Segment(from: point(t, 0, 0), to: point(t, 1, 0)),
            Segment(from: CGPoint(x: point(t, 0.5, 0).x, y: tBar + clear), to: point(t, 0.5, 1)),
            Segment(from: point(f, 0, 0), to: point(f, 1, 0)),
            Segment(from: CGPoint(x: fStem, y: fTop + clear), to: point(f, 0, 1)),
            Segment(from: CGPoint(x: fStem + clear, y: fMid), to: point(f, 0.85, 0.5)),
        ]
    }

    /// The letters as plain strokes, for the solid styles.
    private var segments: [Segment] {
        let (w, t, f) = boxes
        let wPoints = [(0.0, 0.0), (0.25, 1.0), (0.5, 0.12), (0.75, 1.0), (1.0, 0.0)]
            .map { point(w, $0.0, $0.1) }
        return [
            Segment(from: wPoints[0], to: wPoints[1]),
            Segment(from: wPoints[1], to: wPoints[2]),
            Segment(from: wPoints[2], to: wPoints[3]),
            Segment(from: wPoints[3], to: wPoints[4]),
            Segment(from: point(t, 0.5, 0), to: point(t, 0.5, 1)),
            Segment(from: point(t, 0, 0), to: point(t, 1, 0)),
            Segment(from: point(f, 0, 0), to: point(f, 0, 1)),
            Segment(from: point(f, 0, 0), to: point(f, 1, 0)),
            Segment(from: point(f, 0, 0.5), to: point(f, 0.8, 0.5)),
        ]
    }

    private func path(_ segment: Segment) -> Path {
        Path { path in
            path.move(to: segment.from)
            path.addLine(to: segment.to)
        }
    }

    // MARK: Styles

    /// Each stroke is one activity's color; a thin cut of background separates strokes
    /// where they meet, like sessions on the timeline.
    private func drawBlocks(in context: GraphicsContext) {
        drawStrokes(segments(gap: 12), width: stroke, cut: 12, in: context)
    }

    /// Strokes in palette order. The first four (the W) overlap, so each gets an outline of
    /// background that separates it from the one beneath.
    private func drawStrokes(_ segments: [Segment], width: CGFloat, cut: CGFloat, in context: GraphicsContext) {
        for (index, segment) in segments.enumerated() {
            let line = path(segment)
            if index < 4 {
                context.stroke(line, with: .color(background), style: StrokeStyle(lineWidth: width + cut * 2, lineCap: .round))
            }
            context.stroke(line, with: .color(colors[index]), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
    }

    /// Solid letters, sliced into vertical bands of color like a day split into activities.
    private func drawSlices(in context: GraphicsContext) {
        var letters = Path()
        for segment in segments {
            letters.addPath(path(segment).strokedPath(StrokeStyle(lineWidth: stroke, lineCap: .round, lineJoin: .round)))
        }
        var clipped = context
        clipped.clip(to: letters)
        let (w, _, f) = boxes
        let bandWidth = (f.maxX - w.minX) / CGFloat(colors.count)
        for (index, color) in colors.enumerated() {
            let band = CGRect(x: w.minX + bandWidth * CGFloat(index), y: 0, width: bandWidth + 1, height: 1024)
            clipped.fill(Path(band), with: .color(color))
        }
    }

    /// One letter per activity card, overlapping like the cards in the app.
    private func drawCards(in context: GraphicsContext) {
        let cards: [(letter: String, hue: Double, x: CGFloat, angle: Double)] = [
            ("W", 0, 268, -8), ("T", 7.0 / 12, 512, 4), ("F", 4.0 / 12, 756, -5),
        ]
        let side: CGFloat = 290
        for card in cards {
            var layer = context
            layer.translateBy(x: card.x, y: 512)
            layer.rotate(by: .degrees(card.angle))
            let rect = CGRect(x: -side / 2, y: -side / 2, width: side, height: side)
            let shape = RoundedRectangle(cornerRadius: 72, style: .continuous).path(in: rect)
            var shadowed = layer
            shadowed.addFilter(.shadow(color: .black.opacity(0.15), radius: 24, y: 14))
            shadowed.fill(shape, with: .color(Color(categoryHue: card.hue)))
            layer.draw(
                Text(card.letter)
                    .font(.system(size: 210, weight: .black, design: .rounded))
                    .foregroundStyle(Color(textOnCategoryHue: card.hue)),
                at: .zero
            )
        }
    }

    /// Letters built from separate capsules, the shape of the activity chips.
    private func drawPills(in context: GraphicsContext) {
        drawStrokes(segments(gap: 34), width: 70, cut: 20, in: context)
    }
}

/// All the studies side by side, big and at Home Screen size.
struct IconStudySheet: View {
    var body: some View {
        VStack(spacing: 28) {
            LazyVGrid(columns: [GridItem(.fixed(300)), GridItem(.fixed(300))], spacing: 24) {
                ForEach(IconStyle.allCases) { style in
                    VStack(spacing: 8) {
                        IconArt(style: style)
                            .frame(width: 300, height: 300)
                            .clipShape(.rect(cornerRadius: 300 * 0.2237, style: .continuous))
                        Text(style.rawValue).font(.headline)
                    }
                }
            }
            HStack(spacing: 22) {
                ForEach(IconStyle.allCases) { style in
                    IconArt(style: style)
                        .frame(width: 60, height: 60)
                        .clipShape(.rect(cornerRadius: 60 * 0.2237, style: .continuous))
                }
            }
        }
        .padding(30)
        .background(Color(white: 0.55))
    }
}

#Preview("Icon studies", traits: .sizeThatFitsLayout) {
    IconStudySheet()
}
#endif
