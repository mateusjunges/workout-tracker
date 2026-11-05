import Foundation
import Testing
@testable import WorkoutTracker

struct CloudEntitlementsTests {
    private let containerID = "iCloud.dev.junges.WorkoutTracker"

    private func entitlements(services: [String], containers: [String]) throws -> Data {
        try PropertyListSerialization.data(
            fromPropertyList: [
                "com.apple.developer.icloud-services": services,
                "com.apple.developer.icloud-container-identifiers": containers,
            ],
            format: .xml,
            options: 0
        )
    }

    @Test func grantsTheContainerListedForCloudKit() throws {
        let data = try entitlements(services: ["CloudKit"], containers: [containerID])
        #expect(CloudEntitlements.grant(containerID, in: data))
    }

    @Test func refusesAnotherContainer() throws {
        let data = try entitlements(services: ["CloudKit"], containers: ["iCloud.dev.junges.Other"])
        #expect(!CloudEntitlements.grant(containerID, in: data))
    }

    @Test func refusesWithoutTheCloudKitService() throws {
        let data = try entitlements(services: ["CloudDocuments"], containers: [containerID])
        #expect(!CloudEntitlements.grant(containerID, in: data))
    }

    @Test func refusesEmptyEntitlements() {
        #expect(!CloudEntitlements.grant(containerID, in: Data()))
    }
}
