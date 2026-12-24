import SwiftUI
import SwiftData

/// The big card near the top of the screen. While a timer runs it fills with the
/// activity's color and shows a huge timer and stop button; otherwise it invites
/// you to start something.
struct HeroView: View {
    let running: TimeEntry?
    let namespace: Namespace.ID
    let onStop: () -> Void

    private let shape = RoundedRectangle(cornerRadius: 40, style: .continuous)

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let running {
                let hue = running.category?.hue
                shape
                    .fill(hue.map { Color(categoryHue: $0) } ?? .gray)
                    .matchedGeometryEffect(id: heroID(running), in: namespace)
                runningContent(running, textColor: hue.map { Color(textOnCategoryHue: $0) } ?? .white)
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .bottomLeading)))
            } else {
                shape
                    .fill(Theme.card)
                    .matchedGeometryEffect(id: "idle", in: namespace)
                    .shadow(color: .black.opacity(0.05), radius: 16, y: 6)
                idleContent
                    .transition(.opacity)
            }
        }
    }

    /// Matches the pill of the same activity so starting morphs pill → hero.
    private func heroID(_ entry: TimeEntry) -> AnyHashable {
        entry.category.map { AnyHashable($0.persistentModelID) } ?? AnyHashable("running")
    }

    // MARK: Running

    private func runningContent(_ entry: TimeEntry, textColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "circle.fill")
                    .font(.system(size: 9))
                    .symbolEffect(.pulse, options: .repeating)
                Text("Now")
                    .textCase(.uppercase)
                    .kerning(1.2)
            }
            .font(Theme.rounded(.subheadline, weight: .heavy))
            .opacity(0.85)

            Spacer(minLength: 8)

            Text(entry.category?.name ?? "Untitled")
                .font(.system(size: 40, weight: .heavy, design: .rounded))
                .lineLimit(2)
                .minimumScaleFactor(0.5)

            HStack(alignment: .center, spacing: 12) {
                // The live timer keeps a ticking clock (e.g. 1:24:07); everywhere
                // else durations use `shortDuration`.
                Text(entry.start, style: .timer)
                    .font(.system(size: 72, weight: .heavy, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                Spacer(minLength: 0)
                stopButton(textColor: textColor, fill: entry.category?.color ?? .gray)
            }
            .padding(.top, 2)
        }
        .foregroundStyle(textColor)
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 20)
    }

    private func stopButton(textColor: Color, fill: Color) -> some View {
        Button(action: onStop) {
            ZStack {
                Circle().fill(textColor)
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(fill)
                    .frame(width: 28, height: 28)
            }
            .frame(width: 84, height: 84)
            .shadow(color: .black.opacity(0.15), radius: 10, y: 5)
        }
        .buttonStyle(BouncyButtonStyle(pressedScale: 0.85))
        .accessibilityLabel("Stop")
    }

    // MARK: Idle

    private var idleContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer(minLength: 0)
            Text("Nothing running")
                .font(Theme.rounded(.subheadline, weight: .heavy))
                .textCase(.uppercase)
                .kerning(1.2)
                .foregroundStyle(.secondary)
            Text("What’s next?")
                .font(.system(size: 44, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }
}
