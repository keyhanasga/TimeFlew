import AppIntents
import SwiftData

// Actions behind the widget and Live Activity buttons. As Live Activity intents, the
// system runs them in the app's process (launching it in the background if needed),
// which is what allows them to start and end the Live Activity.

/// Starts timing an activity by name, stopping whatever was running.
struct StartActivityIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Start Activity"
    static let description = IntentDescription("Starts timing an activity, stopping whatever was running.")

    @Parameter(title: "Activity")
    var name: String

    init() {}

    init(name: String) {
        self.name = name
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let context = AppStore.container.mainContext
        if let category = TimeLog.category(named: name, in: context) {
            TimeLog.start(category, in: context)
        }
        await TimerSync.timerChanged(in: context)
        return .result()
    }
}

/// Closes the stopped Live Activity.
struct CloseLiveActivityIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Close Live Activity"
    static let description = IntentDescription("Removes the stopped timer from the Lock Screen and menu bar.")
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await LiveTimer.close()
        return .result()
    }
}

/// Stops the running timer.
struct StopTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop Timer"
    static let description = IntentDescription("Stops the running timer.")

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        let context = AppStore.container.mainContext
        TimeLog.stopRunning(in: context)
        await TimerSync.timerChanged(in: context)
        return .result()
    }
}
