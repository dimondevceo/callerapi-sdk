# Complete iOS integration — Native Swift

**One linear guide** for the full CallerAPI iOS stack in a native app:

- **In-app lookup** (`CallerAPI.xcframework` + `Sources/`)
- **Call Directory** (`ios/CallDirectoryExtension/` — required)
- **Live Caller ID** (`ios-lcid/` + `ios/ExtensionTemplates/LiveLookup/` — required for iOS 18+ call screen)

**Prerequisite:** Paid Apple Developer Program (Call Directory needs App Groups).

**Easier path:** React Native and Flutter use `setup_callerapi_ios.sh`. See `IOS-INTEGRATION.md` in the `@callerapi/react-native` or `callerapi` package.

---

## Step 0 — Apple Developer Portal

Before Xcode signing, register (replace `com.yourco.app`):

1. App Group: `group.com.yourco.app`
2. Host App ID: App Groups + Keychain Sharing
3. `com.yourco.app.CallDirectory`: same App Group + Keychain
4. `com.yourco.app.LiveLookup`: create the identifier. It needs the App Group only in the two cases of Step 3

Full checklist: Step 0 of `IOS-INTEGRATION.md` in the `@callerapi/react-native` package.

---

## What ships in your zip

```
ios/
  CallerAPI.xcframework/
  Sources/                         CallerAPI.swift, CallDirectory.swift, Entitlement.swift, DirectoryMetering.swift, Bridge.h, BackgroundSync.swift
  CallDirectoryExtension/         template (handler, Bridge.h, entitlements)
  ExtensionTemplates/LiveLookup/   LCID extension template
  CALL-DIRECTORY-XCODE.md
ios-lcid/
  Sources/CallerAPILiveCallerID/
  ExtensionTemplate/
  INTEGRATION.md                   LCID API reference
```

---

## Step 1 — Host app: C core + Swift sources

Pick one way for the host and both extensions. Do not mix them: a target that links
`CallerAPI.xcframework` by hand next to the package or the pod stops the build.

**Swift Package Manager (recommended).** Choose **File → Add Package Dependencies**, paste
`https://github.com/dimondevceo/callerapi-sdk`, and add **CallerAPI** and
**CallerAPILiveCallerID** to the host target.

**CocoaPods.** Each extension is a target of its own. Create both extension targets first
(Steps 2 and 3), then run `pod install` with this Podfile:

```ruby
platform :ios, '15.0'

callerapi = { :git => 'https://github.com/dimondevceo/callerapi-sdk.git', :tag => '<version>' }

target 'YourApp' do
  pod 'CallerAPI', callerapi
  pod 'CallerAPILiveCallerID', callerapi
end

target 'CallDirectoryExtension' do
  pod 'CallerAPI', callerapi
end

target 'LiveLookup' do
  pod 'CallerAPILiveCallerID', callerapi
end
```

Use the iOS version of your app in `platform`, and one `platform` line for all targets.
With a second one, Xcode stops with `Multiple commands produce`.

**Zip.**

1. Drag **`ios/CallerAPI.xcframework`** → **Do Not Embed**. It is a static library
2. Add **`ios/Sources/*.swift`** + **`Bridge.h`** (bridging header)
3. Add **`libz.tbd`** (`-lz`) to host target
4. For Live Caller ID, choose **File → Add Package Dependencies → Add Local**, take the
   folder **`ios-lcid`**, and add **CallerAPILiveCallerID** to the host target
5. Your app now compiles the SDK, so its privacy manifest has to name what the SDK does.
   Copy the entries of **`ios/Sources/PrivacyInfo.xcprivacy`** into the one of your app. If
   your app has none, add this file to the host target

At launch:

```swift
CallerAPI.configure(featureEnabled: true)
CallerAPI.BackgroundSync.register()
```

This takes the credentials from the host `Info.plist` (Step 4). To pass them in code
instead, use `CallerAPI.configure(CallerAPIConfig(sdkKey:sdkSecret:), featureEnabled:)`.
One of the two is required.

---

## Step 2 — Call Directory extension (required)

Copy **`ios/CallDirectoryExtension/`** into your project. Create **Call Directory Extension** target.

Follow [`CALL-DIRECTORY-XCODE.md`](CALL-DIRECTORY-XCODE.md):

- Link the SDK to the extension, in the same way as in the host
- `PrivacyInfo.xcprivacy` of the template in the extension target only
- Embed in host **PlugIns**
- Host + extension entitlements (App Group + Keychain)
- Host plist keys (Step 4)

```swift
CallerAPI.CallDirectory.configure(.init(
    appGroup: "group.com.yourco.app",
    extensionBundleID: "com.yourco.app.CallDirectory",
    keychainAccessGroup: Bundle.main.object(forInfoDictionaryKey: "CallerAPIKeychainAccessGroup") as? String))
CallerAPI.CallDirectory.scheduleDeferredSync(after: 60)
```

Read the Keychain group from the `Info.plist` (Step 4), as above. Xcode fills in
`$(AppIdentifierPrefix)` there, and not in Swift code.

---

## Step 3 — Live Lookup extension (required)

Copy **`ios/ExtensionTemplates/LiveLookup/`** (or `ios-lcid/ExtensionTemplate/`). Create **Live Caller ID Lookup Extension** target.

```swift
import IdentityLookup
import CallerAPILiveCallerID

@main
struct LiveLookupExtension: LiveCallerIDLookupProtocol {
    var context: LiveCallerIDLookupExtensionContext {
        CallerAPILiveCallerID.makeExtensionContext()
    }
}
```

- Extension Info.plist: `com.apple.live-lookup`, `CFBundleExecutable`, `XPC!`, and the two hosts in `NSPIRConfiguration`
- Extension entitlements: an empty `<dict/>`. Only if you have your own hosts or call `setUserTierToken`, add the App Group there and name it as `CallerAPIAppGroup` in the Info.plist of the extension, because the extension reads both from it
- Link **CallerAPILiveCallerID** to the extension. From the zip, compile `CallerAPILiveCallerID.swift`, `Configuration.swift`, `SharedStore.swift` and `Version.swift` from `ios-lcid/Sources/CallerAPILiveCallerID/` into it, and delete the line `import CallerAPILiveCallerID`
- `PrivacyInfo.xcprivacy` of the template in the extension target only
- Embed in host **Extensions** folder
- Host plist: `CallerAPILiveLookupExtensionBundleID`, `CallerAPILCIDClientKey`, heartbeat task id

```swift
if #available(iOS 18.0, *) {
    CallerAPILiveCallerID.bootstrap(.init(
        extensionIdentifier: "com.yourco.app.LiveLookup",
        lcidClientKey: "YOUR_LCID_CLIENT_KEY",
        heartbeatTaskIdentifier: "com.yourco.app.lcid.heartbeat",
        appGroupIdentifier: "group.com.yourco.app"))
}
```

See [`../ios-lcid/INTEGRATION.md`](LIVE-CALLER-ID.md) for LCID API details.

---

## Step 4 — Host Info.plist (complete)

```xml
<key>CallerAPISDKKey</key><string>YOUR_SDK_KEY</string>
<key>CallerAPISDKSecret</key><string>YOUR_SDK_SECRET</string>
<key>CallerAPILiveLookupExtensionBundleID</key><string>com.yourco.app.LiveLookup</string>
<key>CallerAPILCIDClientKey</key><string>YOUR_LCID_CLIENT_KEY</string>
<key>CallerAPILCIDHeartbeatTaskID</key><string>com.yourco.app.lcid.heartbeat</string>
<key>CallerAPIAppGroup</key><string>group.com.yourco.app</string>
<key>CallerAPICallDirectoryExtensionBundleID</key><string>com.yourco.app.CallDirectory</string>
<key>CallerAPIKeychainAccessGroup</key><string>$(AppIdentifierPrefix)com.yourco.app.shared</string>
<key>UIBackgroundModes</key><array><string>fetch</string></array>
<key>BGTaskSchedulerPermittedIdentifiers</key>
<array>
  <string>com.callerapi.checkin</string>
  <string>com.yourco.app.lcid.heartbeat</string>
</array>
```

`CallerAPISDKKey` and `CallerAPISDKSecret` are what make lookups work. Without them
init fails, every lookup reports "not spam", and nothing is blocked. The SDK logs the
reason under subsystem `com.callerapi.sdk`; pass them to `configure` in code instead
if you would rather not keep them in the plist.

Also add `CallerAPIKeychainAccessGroup` to the **Call Directory extension's** plist.
The extension reads it from its own bundle, and a mismatch between the two is the usual
cause of a sync that succeeds and a block list that stays empty.

Leave **Preprocess Info.plist File** at its default, NO. Xcode fills in
`$(AppIdentifierPrefix)` without it. The preprocessor cuts a line at `//`, so a
URL in the file stops the build with `unable to read property list`.

---

## Step 5 — Dashboard client key

Dashboard → SDK Analytics → New app → iOS → bundle id = host app → copy `client_key`.

---

## Step 6 — Enable on device

**Settings → Phone → Call Blocking & Identification**

1. Enable **Call Directory** → host calls `CallDirectory.sync()` or deferred sync runs
2. Enable **Live Lookup** (iOS 18+)
3. Test call from another phone

---

## React Native / Flutter

Use `setup_callerapi_ios.sh` in the platform package — automates Steps 2–4:

- `IOS-INTEGRATION.md` in the `@callerapi/react-native` package (npm)
- `IOS-INTEGRATION.md` in the `callerapi` package (pub.dev)
