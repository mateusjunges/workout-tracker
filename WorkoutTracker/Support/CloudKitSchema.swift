#if DEBUG
import CoreData
import SwiftData

/// Creates every record type in the Development CloudKit schema, so it can be deployed to
/// Production from the CloudKit Console. CloudKit otherwise only learns about a record type once a
/// record of it is synced. Run a debug build once with the `-initCloudKitSchema` launch argument on
/// a device signed in to iCloud. It uses a throwaway store, so the app's own data is untouched.
enum CloudKitSchema {
    static func initialize(models: [any PersistentModel.Type], containerID: String) {
        guard let model = NSManagedObjectModel.makeManagedObjectModel(for: models) else {
            print("CloudKit schema: could not build the managed object model")
            return
        }
        let url = FileManager.default.temporaryDirectory.appending(path: "cloudkit-schema.store")
        let description = NSPersistentStoreDescription(url: url)
        description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: containerID)
        description.shouldAddStoreAsynchronously = false

        let container = NSPersistentCloudKitContainer(name: "CloudKitSchema", managedObjectModel: model)
        container.persistentStoreDescriptions = [description]
        var loadError: Error?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError {
            print("CloudKit schema: could not load the store: \(loadError)")
            return
        }
        do {
            try container.initializeCloudKitSchema()
            print("CloudKit schema: initialized")
        } catch {
            print("CloudKit schema: failed: \(error)")
        }
        for store in container.persistentStoreCoordinator.persistentStores {
            try? container.persistentStoreCoordinator.remove(store)
        }
    }
}
#endif
