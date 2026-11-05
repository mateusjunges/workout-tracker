import Foundation
#if targetEnvironment(simulator)
import MachO
#endif

/// CloudKit stops the process, rather than reporting an error, when its container is missing from
/// the entitlements. A device can't run a build without them, but the simulator can: a build with
/// `CODE_SIGNING_ALLOWED=NO` has none, so it has to stay off CloudKit.
enum CloudEntitlements {
    static func include(_ containerID: String) -> Bool {
        #if targetEnvironment(simulator)
        guard let entitlements = simulatedEntitlements else { return false }
        return grant(containerID, in: entitlements)
        #else
        true
        #endif
    }

    static func grant(_ containerID: String, in entitlements: Data) -> Bool {
        guard let plist = try? PropertyListSerialization.propertyList(from: entitlements, format: nil),
              let values = plist as? [String: Any],
              let services = values["com.apple.developer.icloud-services"] as? [String],
              let containers = values["com.apple.developer.icloud-container-identifiers"] as? [String]
        else { return false }
        return services.contains("CloudKit") && containers.contains(containerID)
    }

    #if targetEnvironment(simulator)
    /// Simulator builds are signed ad hoc, so Xcode embeds their entitlements in the executable.
    private static var simulatedEntitlements: Data? {
        let executable = (0..<_dyld_image_count()).lazy
            .compactMap { _dyld_get_image_header($0) }
            .first { $0.pointee.filetype == UInt32(MH_EXECUTE) }
        guard let executable else { return nil }
        let header = UnsafeRawPointer(executable).assumingMemoryBound(to: mach_header_64.self)
        var size: UInt = 0
        guard let section = getsectiondata(header, "__TEXT", "__entitlements", &size) else { return nil }
        return Data(bytes: section, count: Int(size))
    }
    #endif
}
