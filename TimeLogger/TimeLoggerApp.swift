import SwiftUI
import SwiftData

@main
struct TimeLoggerApp: App {
    /// Stored on device and synced through the iCloud container in the entitlements.
    let container: ModelContainer = {
        let schema = Schema([LogCategory.self, TimeEntry.self])
        let config = ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
        do {
            return try ModelContainer(for: schema, configurations: config)
        } catch {
            fatalError("Failed to create model container: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(container)
    }
}
