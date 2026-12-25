import Foundation
import SwiftData

/// The one SwiftData store, shared by the app and its widgets through an App Group.
/// The app syncs it with iCloud; the widget extension has no iCloud entitlement, so
/// it reads and writes the same file locally and the app syncs those changes later.
enum AppStore {
    static let appGroup = "group.net.keyhana.TimeLogger"

    static let schema = Schema([LogCategory.self, TimeEntry.self])

    static let configuration = ModelConfiguration(
        schema: schema,
        groupContainer: .identifier(appGroup),
        cloudKitDatabase: .automatic
    )

    static let container: ModelContainer = {
        moveStoreIntoAppGroupIfNeeded()
        do {
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("Failed to create model container: \(error)")
        }
    }()

    /// Before widgets, the store lived in the app's own Application Support folder.
    /// Copy it into the App Group once so nothing logged so far is lost (iCloud would
    /// eventually bring it back too, but not anything that hadn't synced yet).
    /// In the widget extension the old folder never has a store, so this does nothing.
    private static func moveStoreIntoAppGroupIfNeeded() {
        let files = FileManager.default
        guard let group = files.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else { return }
        let oldFolder = URL.applicationSupportDirectory
        let newFolder = group.appending(path: "Library/Application Support")
        let storeName = "default.store"

        guard files.fileExists(atPath: oldFolder.appending(path: storeName).path),
              !files.fileExists(atPath: newFolder.appending(path: storeName).path)
        else { return }

        try? files.createDirectory(at: newFolder, withIntermediateDirectories: true)
        // The store plus its write-ahead log files.
        for suffix in ["", "-shm", "-wal"] {
            let source = oldFolder.appending(path: storeName + suffix)
            guard files.fileExists(atPath: source.path) else { continue }
            try? files.copyItem(at: source, to: newFolder.appending(path: storeName + suffix))
        }
    }
}
