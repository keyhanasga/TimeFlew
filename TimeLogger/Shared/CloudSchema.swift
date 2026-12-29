#if DEBUG
import CoreData
import SwiftData

/// Creates the iCloud (CloudKit) schema for the app's models in the development environment.
///
/// TestFlight and App Store builds sync through CloudKit's production environment, which only
/// knows the record types that were deployed to it from development in CloudKit Console.
/// Running a debug build once (on a device or simulator signed in to iCloud) uploads every
/// record type and field here, ready for "Deploy Schema Changes…".
/// Debug builds only, following Apple's "Syncing model data across a person's devices".
enum CloudSchema {
    static let containerIdentifier = "iCloud.net.keyhana.TimeLogger"

    /// Runs at launch, before `AppStore.container` starts syncing, but only when the models
    /// changed since the last successful run. It's a slow network round trip, and launches
    /// also happen in the background just to run a Live Activity button.
    static func initialize() {
        guard let model = NSManagedObjectModel.makeManagedObjectModel(for: [LogCategory.self, TimeEntry.self])
        else { return }
        // Stable fingerprint of every entity's shape.
        let fingerprint = model.entityVersionHashesByName
            .sorted { $0.key < $1.key }
            .map { "\($0.key):\($0.value.base64EncodedString())" }
            .joined(separator: ",")
        let defaultsKey = "CloudSchema.initializedFingerprint"
        guard UserDefaults.standard.string(forKey: defaultsKey) != fingerprint else { return }

        do {
            // A throwaway store, not the app's real one: the real store's sync state may belong
            // to another CloudKit environment (e.g. a TestFlight install, which syncs with
            // production), and then initializing fails with "Zone Not Found".
            let folder = FileManager.default.temporaryDirectory
                .appending(path: "CloudSchema-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: folder) }

            try autoreleasepool {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let description = NSPersistentStoreDescription(url: folder.appending(path: "schema.store"))
                description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(
                    containerIdentifier: containerIdentifier
                )
                // Load synchronously so the store is ready before initializing the schema.
                description.shouldAddStoreAsynchronously = false

                let container = NSPersistentCloudKitContainer(name: "TimeLogger", managedObjectModel: model)
                container.persistentStoreDescriptions = [description]
                var loadError: Error?
                container.loadPersistentStores { _, error in loadError = error }
                if let loadError { throw loadError }

                try container.initializeCloudKitSchema()

                // Unload before the temporary files are deleted.
                if let store = container.persistentStoreCoordinator.persistentStores.first {
                    try container.persistentStoreCoordinator.remove(store)
                }
            }
            UserDefaults.standard.set(fingerprint, forKey: defaultsKey)
            print("CloudSchema: development schema initialized for \(containerIdentifier)")
        } catch {
            // Usually means the device isn't signed in to iCloud. The app works fine regardless.
            print("CloudSchema: couldn't initialize the schema: \(error)")
        }
    }
}
#endif
