import CallKit
import os.log
// Required when the extension target links CallerAPI as a package or a pod. Delete
// this line if you compile the SDK sources into the extension target itself, as the
// Flutter and React Native setup scripts do.
import CallerAPI

class CallDirectoryHandler: CXCallDirectoryProvider, CXCallDirectoryExtensionContextDelegate {

    private let log = Logger(subsystem: AppConfig.callDirectoryExtensionBundleID, category: "CallDirectory")

    // Each Call Directory extension loads one slice of the list. Its Info.plist
    // names the slice: CallerAPICallDirectorySliceIndex, from 0, and
    // CallerAPICallDirectorySliceCount, the number of extensions.
    private static let config: CallerAPI.CallDirectory.Config = {
        let keychainGroup = Bundle.main.object(forInfoDictionaryKey: "CallerAPIKeychainAccessGroup") as? String
        return CallerAPI.CallDirectory.Config(
            appGroup: AppConfig.appGroup,
            extensionBundleID: AppConfig.callDirectoryExtensionBundleID,
            keychainAccessGroup: keychainGroup,
            sliceIndex: plistInt("CallerAPICallDirectorySliceIndex") ?? 0,
            sliceCount: plistInt("CallerAPICallDirectorySliceCount") ?? 1
        )
    }()

    private static func plistInt(_ key: String) -> Int? {
        switch Bundle.main.object(forInfoDictionaryKey: key) {
        case let number as NSNumber: return number.intValue
        case let text as String: return Int(text)
        default: return nil
        }
    }

    override func beginRequest(with context: CXCallDirectoryExtensionContext) {
        context.delegate = self
        let config = Self.config
        CallerAPI.CallDirectory.configure(config)

        do {
            if try CallerAPI.CallDirectory.hasBlocklistBlob() {
                let loaded = try CallerAPI.CallDirectory.load(into: context)
                log.info("Loaded \(loaded.entries) numbers into CallKit, slice \(config.sliceIndex + 1) of \(config.sliceCount)")
                let capacity = config.sliceCount * config.maxEntriesPerSlice
                if loaded.listEntries > capacity {
                    log.warning("The list has \(loaded.listEntries) numbers and the extensions load \(capacity). Add a Call Directory extension.")
                }
            } else {
                log.info("No blocklist blob yet. Completing with an empty list")
            }
        } catch {
            log.error("Call Directory load failed: \(error.localizedDescription, privacy: .public)")
            context.cancelRequest(withError: error)
            return
        }

        context.completeRequest()
    }

    func requestFailed(for extensionContext: CXCallDirectoryExtensionContext,
                       withError error: Error) {
        log.error("Call Directory reload failed: \(error.localizedDescription, privacy: .public)")
    }
}
