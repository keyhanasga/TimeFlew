import Foundation
import SwiftData
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Picks an emoji for each activity with the on-device model (Apple Intelligence).
/// Everything stays on the device. Where the model isn't available, activities
/// simply go without an emoji.
enum CategoryEmoji {
    /// Gives an emoji to every category that doesn't have one yet, one at a time.
    /// Stops early if the model isn't available or the task is cancelled.
    static func assignMissing(to categories: [LogCategory]) async {
        for category in categories where category.emoji.isEmpty {
            guard !Task.isCancelled else { return }
            guard let emoji = await suggest(for: category.name) else { continue }
            // The category may have been deleted or renamed while the model was thinking.
            guard !category.isDeleted, category.emoji.isEmpty else { continue }
            category.emoji = emoji
        }
    }

    /// One emoji for an activity name, or `nil` when the model is unavailable or
    /// doesn't come back with exactly one emoji.
    static func suggest(for name: String) async -> String? {
        #if canImport(FoundationModels)
        guard SystemLanguageModel.default.isAvailable else { return nil }

        let session = LanguageModelSession {
            """
            You pick emoji for a time-tracking app. The user gives the name of an \
            activity they spend time on. Reply with the single emoji that best \
            represents that activity.
            """
        }
        do {
            // The activity name is user content, so it goes in the prompt, never the instructions.
            let response = try await session.respond(
                to: "Activity: \(name)",
                generating: EmojiPick.self,
                options: GenerationOptions(samplingMode: .greedy)
            )
            return validated(response.content.emoji)
        } catch {
            // Guardrails, unsupported languages, cancellation…: no emoji, no fuss.
            return nil
        }
        #else
        return nil
        #endif
    }

    /// Returns the first character of `text` if it's an emoji, otherwise `nil`.
    static func validated(_ text: String) -> String? {
        guard let first = text.trimmingCharacters(in: .whitespacesAndNewlines).first,
              let scalar = first.unicodeScalars.first
        else { return nil }
        // Digits and "#" count as emoji on their own scalar, so plain ones are rejected;
        // they only qualify with extra scalars (e.g. keycaps or a variation selector).
        let isEmoji = scalar.properties.isEmojiPresentation
            || (scalar.properties.isEmoji && first.unicodeScalars.count > 1)
        return isEmoji ? String(first) : nil
    }
}

#if canImport(FoundationModels)
@Generable
private struct EmojiPick {
    @Guide(description: "Exactly one emoji")
    var emoji: String
}
#endif
