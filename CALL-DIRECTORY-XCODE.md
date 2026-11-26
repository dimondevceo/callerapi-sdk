# Call Directory extension — Xcode reference

**Required** for CallerAPI iOS. Ships in every zip at **`ios/CallDirectoryExtension/`**.

Automated wiring: `setup_callerapi_ios.sh` in the RN/Flutter package (recommended).

---

## Files in `ios/CallDirectoryExtension/`

| File | Role |
| --- | --- |
| `CallDirectoryHandler.swift` | Extension entry (`CALLERAPI_BRIDGING_ONLY`) |
| `AppConfig.swift` | App group + extension bundle id |
| `Bridge.h` | C core bridging |
| `Info.plist` | CallKit NSExtension |
| `CallDirectoryExtension.entitlements` | App Group + Keychain |
| `Host.entitlements` | Same groups on **host** app |

---

## Manual Xcode checklist

1. **Call Directory Extension** target — `com.yourco.app.CallDirectory`
2. Copy template files; link **CallerAPI.xcframework** + **CallKit** + `CallDirectory.swift` + `CallerAPI.swift` + `Entitlement.swift`
3. Bridging header, `CALLERAPI_BRIDGING_ONLY`, `-lz`, Info.plist Preprocessor **YES**
4. Host + extension **same** App Group + Keychain entitlements
5. Embed in host **PlugIns** (not ExtensionKit)
6. Info.plist keys — see the table below. Getting the target wrong is the usual
   cause of "sync OK, empty list"
7. **Settings → Phone** → enable Call Directory → `syncCallDirectory()` / `CallDirectory.sync()`

---

## Info.plist keys

Which target a key goes on matters, because each is read from the `Bundle.main` of
whichever process reads it.

| Key | Target | Read by |
| --- | --- | --- |
| `CallerAPISDKKey`, `CallerAPISDKSecret` | Host | The host app, to authenticate |
| `CallerAPIKeychainAccessGroup` | **Extension** | `CallDirectoryHandler.swift`, to find the at-rest key |
| `CallerAPIAppGroup` | Host | Live Caller ID only. The native Call Directory path takes the group from `AppConfig.swift` |
| `CallerAPICallDirectoryExtensionBundleID` | Host | The Flutter and React Native bootstrap only. Native builds take it from `AppConfig.swift` |
| `CallerAPICallDirectorySliceIndex`, `CallerAPICallDirectorySliceCount` | **Extension** | `CallDirectoryHandler.swift`, to pick its slice of the list. Default 0 of 1. See [More entries](#more-entries) |
| `CallerAPICallDirectoryRanges` | Host | The Flutter and React Native bootstrap only. Native builds set `includeRanges` |
| `CallerAPICallDirectoryAdditionalExtensionBundleIDs` | Host | The Flutter and React Native bootstrap only. Native builds set `additionalExtensionBundleIDs` |

On a native integration, set the App Group and extension bundle id in
`AppConfig.swift`. The host keys above that name the Flutter and React Native
bootstrap exist for the wrapper packages and for LCID. Adding them to a native
host app changes nothing.

---

## More entries

The list can also hold number ranges, for example `+3462114####` (10,000
numbers). Ranges are off by default, so the blocked numbers do not change until
you turn them on. With ranges, the list can grow to millions of numbers.

Apple publishes no limit for one Call Directory extension. Developers report
that iOS refuses an extension near 2,000,000 entries. Each extension loads at
most 1,500,000 numbers (`maxEntriesPerSlice`). For a longer list, add more
extensions. Each extension loads its own slice of the same downloaded list.

The extension log shows how long the list is, for example `Loaded 1500000
numbers into CallKit, slice 1 of 1`, and a warning when the list is longer than
the extensions can load. You need `ceil(list length / 1,500,000)` extensions.

### Turn on ranges

Set `includeRanges` in the host app. `sync()` then downloads the ranges. The
extensions load what the host app downloaded.

```swift
CallerAPI.CallDirectory.configure(.init(
    appGroup: "group.com.yourco.app",
    extensionBundleID: "com.yourco.app.CallDirectory",
    keychainAccessGroup: "$(AppIdentifierPrefix)com.yourco.app.shared",
    includeRanges: true,
    additionalExtensionBundleIDs: ["com.yourco.app.CallDirectory2"]))
```

### Add a Call Directory extension

1. In the Apple Developer portal, register an App ID for the new extension, for
   example `com.yourco.app.CallDirectory2`.
2. Give that App ID the same App Group and Keychain Sharing as the first
   extension.
3. In Xcode, duplicate the `CallDirectoryExtension` target. Set the new bundle id
   on the copy.
4. Make sure that the copy has the same files and settings as the first
   extension. The checklist above lists them.
5. Give the copy its own Info.plist. Set `CallerAPICallDirectorySliceIndex` to 1.
   The third extension gets 2, and so on.
6. In the Info.plist of every extension, set `CallerAPICallDirectorySliceCount`
   to the number of extensions.
7. Embed the new extension in the host app, in **PlugIns**. A duplicated target
   is not embedded on its own.
8. In the host app, add the new bundle id to `additionalExtensionBundleIDs`.
   `sync()` and `clear()` then reload every extension.

The user must turn on each extension in **Settings → Phone → Call Blocking &
Identification**. iOS lists each extension as its own switch. An extension that
is off blocks nothing, and `sync()` throws its reload error after it reloads the
others.

---

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| Toggle missing | Paid team; PlugIns embed; nested bundle id |
| Sync OK, empty list | Host and extension disagree on `CallerAPIKeychainAccessGroup` or the App Group. Filter the device console for subsystem `com.callerapi.sdk`: the extension logs the failure |
| Linker `_inflate` | `-lz` on extension |
| `callerapi_*` undefined | xcframework + Bridge.h |
| Log says the list is longer than the extensions load | Add an extension. See [More entries](#more-entries) |
| Load fails with -5 (`CALLERAPI_ERR_PARSE`) | Set `CallerAPICallDirectorySliceIndex` from 0 to `CallerAPICallDirectorySliceCount` - 1 |
