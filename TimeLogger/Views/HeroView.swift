import SwiftUI
import SwiftData

/// The big card near the top of the screen. While a timer runs it fills with the
/// activity's color and shows a huge timer and stop button; otherwise it invites
/// you to start something.
struct HeroView: View {
    let running: TimeEntry?
    let namespace: Namespace.ID
    let onStop: () -> Void
    /// Desk-clock look for when the card has a whole half of the screen to itself
    /// (iPhone Duo partly folded like a laptop): a huge centered timer.
    var showcase = false

    private let shape = RoundedRectangle(cornerRadius: 40, style: .continuous)

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let running {
                let hue = running.category?.hue
                shape
                    .fill(hue.map { Color(categoryHue: $0) } ?? .gray)
                    .matchedGeometryEffect(id: heroID(running), in: namespace)
                let textColor = hue.map { Color(textOnCategoryHue: $0) } ?? .white
                Group {
                    if showcase {
                        showcaseContent(running, textColor: textColor)
                    } else {
                        runningContent(running, textColor: textColor)
                    }
                }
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
            HStack(alignment: .top) {
                nowLabel
                Spacer(minLength: 0)
                // The emoji sits on its own as a big sticker in the empty corner,
                // instead of crowding the name.
                emojiSticker(entry, size: 64)
            }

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

    /// The desk-clock layout: activity name and a huge timer in the middle, stop at the corner.
    private func showcaseContent(_ entry: TimeEntry, textColor: Color) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                nowLabel
                Spacer()
                stopButton(textColor: textColor, fill: entry.category?.color ?? .gray, size: 64)
            }
            Spacer(minLength: 0)
            emojiSticker(entry, size: 56)
                .padding(.bottom, 4)
            Text(entry.category?.name ?? "Untitled")
                .font(.system(size: 40, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(entry.start, style: .timer)
                .font(.system(size: 160, weight: .heavy, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.3)
            Spacer(minLength: 0)
            // Balances the top row so the clock sits in the visual center.
            Color.clear.frame(height: 40)
        }
        .foregroundStyle(textColor)
        .padding(24)
    }

    /// The activity's emoji, big and slightly tilted like a sticker; nothing when there's none.
    @ViewBuilder
    private func emojiSticker(_ entry: TimeEntry, size: CGFloat) -> some View {
        if let emoji = entry.category?.emoji, !emoji.isEmpty {
            Text(emoji)
                .font(.system(size: size))
                .rotationEffect(.degrees(-10))
                .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                .transition(.scale.combined(with: .opacity))
                .accessibilityHidden(true)
        }
    }

    private var nowLabel: some View {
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
    }

    private func stopButton(textColor: Color, fill: Color, size: CGFloat = 84) -> some View {
        Button(action: onStop) {
            ZStack {
                Circle().fill(textColor)
                RoundedRectangle(cornerRadius: size / 10.5, style: .continuous)
                    .fill(fill)
                    .frame(width: size / 3, height: size / 3)
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.15), radius: 10, y: 5)
        }
        .buttonStyle(BouncyButtonStyle(pressedScale: 0.85))
        .accessibilityLabel("Stop")
    }

    // MARK: Idle

    private var idleContent: some View {
        VStack(alignment: showcase ? .center : .leading, spacing: 6) {
            Spacer(minLength: 0)
            Text("Nothing running")
                .font(Theme.rounded(.subheadline, weight: .heavy))
                .textCase(.uppercase)
                .kerning(1.2)
                .foregroundStyle(.secondary)
            Text("What’s next?")
                .font(.system(size: showcase ? 72 : 44, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if showcase { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, alignment: showcase ? .center : .leading)
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }
}
