import SwiftUI
import SwiftData

@main
struct TimeLoggerApp: App {
    init() {
        #if DEBUG
        // Keeps the iCloud development schema in step with the models (before the container exists).
        CloudSchema.initialize()
        if ScreenshotSeed.isRequested {
            ScreenshotSeed.run(in: AppStore.container.mainContext)
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        // Shared with the widgets, and synced through the iCloud container in the entitlements.
        .modelContainer(AppStore.container)
    }
}
