#if os(iOS)
import Foundation
import CallKit
import os.log
import Security
// SPM exposes the C core as a module; the drag-and-drop path uses the bridging
// header instead (so the module is absent there) - hence the canImport guard.
#if canImport(CallerAPICCore)
import CallerAPICCore
#endif

/// Legacy-iOS (13-17) spam **blocking** via a CallKit Call Directory extension.
///
/// iOS does not allow a per-call network lookup before iOS 18, so older devices
/// can only block from a **pre-loaded local list** that a Call Directory
/// extension hands to CallKit. This type fetches that list privately (the
/// download is an opaque encrypted blob) and keeps it encrypted on disk:
///
///   * Host app: call ``sync()`` (e.g. at launch and from a background refresh)
///     to download the latest blocklist and ask CallKit to reload the extension.
///   * Extension: call ``load(into:)`` from `beginRequest(with:)` to decrypt the
///     on-disk blob and feed the numbers to CallKit.
///
/// Both processes share the encrypted blob through an **App Group** container and
/// share the at-rest decryption key through a **Keychain access group**. Set both
/// on the host and the extension target (entitlements), then `configure(_:)` with
/// the matching identifiers in both processes.
///
/// On iOS 18+ prefer Live Caller ID Lookup (the `ios-lcid` SDK), which does real
/// per-call private blocking. Use this Call Directory path only as the iOS 13-17
/// fallback.
///
/// The list can also hold number ranges (``Config/includeRanges``). One extension
/// loads at most ``Config/maxEntriesPerSlice`` numbers, so a long list needs more
/// than one extension. Each one loads its own slice of the same downloaded list.
///
/// ```swift
/// // Host app (e.g. in AppDelegate):
/// CallerAPI.CallDirectory.configure(.init(
///     appGroup: "group.com.yourco.app",
///     extensionBundleID: "com.yourco.app.CallDirectory",
///     keychainAccessGroup: Bundle.main.object(forInfoDictionaryKey: "CallerAPIKeychainAccessGroup") as? String))
/// CallerAPI.CallDirectory.scheduleDeferredSync(after: 60)
/// ```
///
/// `CallerAPIKeychainAccessGroup` is `$(AppIdentifierPrefix)com.yourco.app.shared` in the
/// Info.plist of the app and of the extension. Xcode fills in the prefix there, not in Swift.
public extension CallerAPI {

    enum CallDirectory {

        /// Identifiers that must match between the host app and the extension.
        public struct Config: Sendable {
            /// App Group id shared by host + extension (entitlement
            /// `com.apple.security.application-groups`). The encrypted blocklist
            /// blob lives in this group's container.
            public let appGroup: String
            /// The Call Directory extension's bundle id (used to reload it).
            public let extensionBundleID: String
            /// Keychain access group shared by host + extension
            /// (`<TeamID>.<shared-group>`). Required so the extension can read
            /// the at-rest key the host created. Pass `nil` only if host and
            /// extension somehow share the default group (rare).
            public let keychainAccessGroup: String?
            /// File name for the encrypted blob inside the App Group container.
            public let blobFileName: String
            /// Also block number ranges, for example +3462114#### (10,000 numbers).
            ///
            /// Off by default, so the blocked numbers do not change until you set it.
            /// ``sync()`` reads it, so set it in the host app. An extension loads the
            /// list that the host app downloaded. Ranges make the list much longer.
            /// See CALL-DIRECTORY-XCODE.md, More entries.
            public let includeRanges: Bool
            /// The slice of the list that this extension loads, from 0 to
            /// `sliceCount - 1`. Set it in each extension. The host app ignores it.
            public let sliceIndex: Int
            /// The number of Call Directory extensions that share the list. Use the
            /// same value in every extension.
            public let sliceCount: Int
            /// The most numbers that one extension loads. Apple publishes no limit.
            /// Developers report that iOS refuses an extension near 2,000,000.
            public let maxEntriesPerSlice: Int
            /// The bundle ids of the other Call Directory extensions that share the
            /// list. ``sync()`` and ``clear()`` reload ``extensionBundleID`` and each
            /// of these. Set it in the host app.
            public let additionalExtensionBundleIDs: [String]

            /// The default of ``maxEntriesPerSlice``.
            public static let defaultMaxEntriesPerSlice = 1_500_000

            public init(appGroup: String,
                        extensionBundleID: String,
                        keychainAccessGroup: String? = nil,
                        blobFileName: String = "callerapi-blocklist.bin",
                        includeRanges: Bool = false,
                        sliceIndex: Int = 0,
                        sliceCount: Int = 1,
                        maxEntriesPerSlice: Int = Config.defaultMaxEntriesPerSlice,
                        additionalExtensionBundleIDs: [String] = []) {
                self.appGroup = appGroup
                self.extensionBundleID = extensionBundleID
                // Our guides up to 1.11.1 passed "$(AppIdentifierPrefix)..." in Swift, where
                // Xcode does not fill it in. The same guides have the value in the Info.plist.
                self.keychainAccessGroup = keychainAccessGroup?.contains("$(") == true
                    ? Bundle.main.object(forInfoDictionaryKey: "CallerAPIKeychainAccessGroup") as? String
                    : keychainAccessGroup
                self.blobFileName = blobFileName
                self.includeRanges = includeRanges
                self.sliceIndex = sliceIndex
                self.sliceCount = sliceCount
                self.maxEntriesPerSlice = maxEntriesPerSlice
                self.additionalExtensionBundleIDs = additionalExtensionBundleIDs
            }
        }

        /// What one ``load(into:)`` gave CallKit.
        public struct LoadResult: Sendable {
            /// The numbers this extension added.
            public let entries: Int
            /// The numbers in the whole list, before the split between extensions.
            /// When it is more than `sliceCount` x `maxEntriesPerSlice`, the numbers
            /// past that point are not blocked. Add an extension.
            public let listEntries: Int
        }

        private static let lock = NSLock()
        private static var _config: Config?

        /// Set the shared identifiers. Call once per process before `sync()` /
        /// `load(into:)` (host AND extension must configure with equal values).
        public static func configure(_ config: Config) {
            lock.lock(); _config = config; lock.unlock()
        }

        static func configuredAppGroup() -> String? {
            lock.lock(); defer { lock.unlock() }
            return _config?.appGroup
        }

        // MARK: - Host app

        /// Schedule blocklist download after a delay so it does not race LCID prewarm.
        public static func scheduleDeferredSync(after delay: TimeInterval) {
            guard delay > 0 else { return }
            guard StoredEntitlement.allowsSync() else { return }
            Task.detached(priority: .utility) {
                let ns = UInt64(delay * 1_000_000_000)
                try? await Task.sleep(nanoseconds: ns)
                guard StoredEntitlement.allowsSync() else { return }
                do { try await sync() } catch {
                    os_log("Call Directory sync failed: %{public}@", log: OSLog(subsystem: "com.callerapi.sdk", category: "CallDirectory"),
                           type: .error, error.localizedDescription)
                }
            }
        }

        /// Delete the encrypted list and reload the extension.
        /// The extension completes with an empty list when the file is gone.
        public static func clear() async {
            let c: Config
            do { c = try currentConfig() } catch { return }
            if let url = try? blobURL(c) {
                HostBlocklistFile.remove(at: url)
            }
            try? await reloadExtensions(c)
        }

        /// Download the latest encrypted blocklist. Avoid calling on cold launch. Use
        /// ``scheduleDeferredSync`` or ``CallerAPILiveCallerID/bootstrap(_:)``.
        ///
        /// It signs in with the credentials of `CallerAPI.configure`. Without that call it
        /// takes them from the Info.plist, like a lookup does. With neither, it throws code -10.
        public static func sync() async throws {
            guard StoredEntitlement.allowsSync() else { return }
            let c = try currentConfig()
            let flags: Int32 = c.includeRanges ? CALLERAPI_CALLDIR_RANGES : 0

            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                DispatchQueue.global(qos: .utility).async {
                    do {
                        let started = CallerAPI.ensureInitialised()
                        guard started == 0 else { throw CallerAPIError(code: started) }
                        let key = try deviceKey(c)
                        let path = try blobURL(c).path
                        let rc = key.withUnsafeBufferPointer { ptr in
                            callerapi_calldir_sync_ex(ptr.baseAddress, path, flags)
                        }
                        guard rc == 0 else { throw CallerAPIError(code: rc) }
                        cont.resume(returning: ())
                    } catch {
                        cont.resume(throwing: error)
                    }
                }
            }

            try await reloadExtensions(c)
        }

        /// Reloads every extension that shares the list, then throws the first
        /// error. An extension that is off in Settings does not stop the others.
        private static func reloadExtensions(_ c: Config) async throws {
            var firstError: Error?
            for identifier in [c.extensionBundleID] + c.additionalExtensionBundleIDs {
                do {
                    try await reloadExtension(identifier)
                } catch {
                    if firstError == nil { firstError = error }
                }
            }
            if let error = firstError { throw error }
        }

        private static func reloadExtension(_ identifier: String) async throws {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                CXCallDirectoryManager.sharedInstance.reloadExtension(withIdentifier: identifier) { error in
                    if let error = error { cont.resume(throwing: error) }
                    else { cont.resume(returning: ()) }
                }
            }
        }

        // MARK: - Extension

        /// Whether a downloaded blocklist is on disk yet.
        ///
        /// Check this before ``load(into:)``. Until the host app has completed its
        /// first ``sync()`` there is no blob, and that is normal rather than an
        /// error. Reporting it as one through `cancelRequest(withError:)` makes iOS
        /// treat the extension as broken and stop asking it to reload.
        ///
        /// Throws only when the extension cannot tell, for example when the App
        /// Group is missing from its entitlements.
        public static func hasBlocklistBlob() throws -> Bool {
            let url = try blobURL(try currentConfig())
            return FileManager.default.fileExists(atPath: url.path)
        }

        /// Decrypt the on-disk blob and add this extension's slice of the list
        /// as CallKit blocking entries. Call from the extension's
        /// `beginRequest(with:)`. Offline: no network or session is used, so it
        /// is safe in the constrained Call Directory extension sandbox.
        ///
        /// The slice is ``Config/sliceIndex`` of ``Config/sliceCount``, with at
        /// most ``Config/maxEntriesPerSlice`` numbers. With the default 0 of 1,
        /// one extension loads the whole list up to that limit.
        @discardableResult
        public static func load(into context: CXCallDirectoryExtensionContext) throws -> LoadResult {
            let c = try currentConfig()
            let key = try deviceKey(c, createIfMissing: false)
            let path = try blobURL(c).path

            // We always have the full current list, so do a full refresh.
            if context.isIncremental {
                context.removeAllBlockingEntries()
            }

            final class Sink {
                let ctx: CXCallDirectoryExtensionContext
                var count = 0
                init(_ ctx: CXCallDirectoryExtensionContext) { self.ctx = ctx }
            }
            let sink = Sink(context)
            let user = Unmanaged.passUnretained(sink).toOpaque()

            let cb: @convention(c) (Int64, UnsafeMutableRawPointer?) -> Void = { number, user in
                guard let user = user else { return }
                let sink = Unmanaged<Sink>.fromOpaque(user).takeUnretainedValue()
                // The C core emits numbers strictly ascending, as CallKit needs.
                sink.ctx.addBlockingEntry(withNextSequentialPhoneNumber: number)
                sink.count += 1
            }

            var listEntries: Int64 = 0
            let rc = key.withUnsafeBufferPointer { ptr in
                callerapi_calldir_load_slice(ptr.baseAddress, path,
                                             Int32(clamping: c.sliceIndex),
                                             Int32(clamping: c.sliceCount),
                                             Int32(clamping: c.maxEntriesPerSlice),
                                             cb, user, &listEntries)
            }
            guard rc == 0 else { throw CallerAPIError(code: rc) }
            return LoadResult(entries: sink.count, listEntries: Int(listEntries))
        }

        // MARK: - Internals

        private static func currentConfig() throws -> Config {
            lock.lock(); defer { lock.unlock() }
            guard let c = _config else { throw CallerAPIError(code: -1) }
            return c
        }

        private static func blobURL(_ c: Config) throws -> URL {
            guard let container = FileManager.default
                .containerURL(forSecurityApplicationGroupIdentifier: c.appGroup) else {
                throw CallerAPIError(code: -6)   // app group not configured
            }
            return container.appendingPathComponent(c.blobFileName)
        }

        /// Fetch (or, on first run, create) the 32-byte at-rest device key from
        /// the Keychain. Stored with `AfterFirstUnlock` so the extension can read
        /// it during an incoming call even when the host app is not running.
        ///
        /// `createIfMissing` belongs to the host, which is the only side that has a
        /// reason to mint one. Letting the extension create a key turns a keychain
        /// access-group mismatch into a silent one: each side writes a key into its own
        /// group, the extension decrypts the host's blob with a key that never
        /// encrypted anything, and the only symptom is an empty block list.
        static func deviceKey(_ c: Config, createIfMissing: Bool = true) throws -> [UInt8] {
            let service = "com.callerapi.calldir.devicekey"
            let account = "default"

            var query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account,
                kSecReturnData as String: true,
            ]
            if let ag = c.keychainAccessGroup {
                query[kSecAttrAccessGroup as String] = ag
            }

            func failed(_ status: OSStatus) -> CallerAPIError {
                CallerAPIError(code: -6, detail: "Keychain status \(status)")
            }

            // nil when the Keychain has no key.
            func storedKey() throws -> [UInt8]? {
                var item: CFTypeRef?
                let status = SecItemCopyMatching(query as CFDictionary, &item)
                if status == errSecItemNotFound { return nil }
                guard status == errSecSuccess else { throw failed(status) }
                guard let data = item as? Data, data.count == 32 else {
                    throw CallerAPIError(code: -6, detail: "the Keychain item is not a key of 32 bytes")
                }
                return [UInt8](data)
            }

            if let key = try storedKey() { return key }
            guard createIfMissing else {
                // Either the host has not synced yet, or the two targets do not agree
                // on keychainAccessGroup. Both are worth reporting; neither is worth
                // papering over with a key that cannot decrypt the blob.
                throw failed(errSecItemNotFound)
            }

            var key = [UInt8](repeating: 0, count: 32)
            guard SecRandomCopyBytes(kSecRandomDefault, key.count, &key) == errSecSuccess else {
                throw CallerAPIError(code: -4)
            }

            var add: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account,
                kSecValueData as String: Data(key),
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
            ]
            if let ag = c.keychainAccessGroup {
                add[kSecAttrAccessGroup as String] = ag
            }

            let addStatus = SecItemAdd(add as CFDictionary, nil)
            if addStatus == errSecDuplicateItem {
                // Another process created it first; read it back.
                guard let key = try storedKey() else { throw failed(errSecItemNotFound) }
                return key
            }
            guard addStatus == errSecSuccess else { throw failed(addStatus) }
            return key
        }
    }
}
#endif
