# Upgrading the CallerAPI SDK

Every platform ships through its ecosystem's normal public package registry, so
upgrading is a version bump in your own manifest. There is no archive to
download, no vendored copy to replace, no registry credentials to configure, and
no CallerAPI-specific tooling.

All platforms share one version number (see `VERSION`), so `1.3.0` on Android and
`1.3.0` on iOS are the same release.

Downloading a package does not grant a licence to use it: the SDK authenticates
to the CallerAPI service with the credentials issued under your subscription. See
`LICENSE`.

## Every iPhone app with Call Directory: update the SDK, or the list stays empty

Up to 1.11.1, the Call Directory extension could not open the block list that the app had
downloaded, so it loaded no number. The error stood only in the log of the extension.
Live Caller ID on iOS 18 was not affected. An SDK archive that we built for one customer,
with the keys compiled in, could open the list.

Update the SDK to a version after 1.11.1 and release your app. In a React Native, Flutter,
or CocoaPods app, then run `cd ios && pod install && cd ..`. No code change is needed. Each
phone gets the list with the first sync after the update.

A native app may still have this line from our old guide:

```swift
keychainAccessGroup: "$(AppIdentifierPrefix)com.yourco.app.shared"
```

Xcode does not fill in `$(AppIdentifierPrefix)` in Swift code. The SDK now takes the value
from `CallerAPIKeychainAccessGroup` in the Info.plist of your app instead. Change the line
all the same:

```swift
keychainAccessGroup: Bundle.main.object(forInfoDictionaryKey: "CallerAPIKeychainAccessGroup") as? String
```

The Info.plist of your app needs that key too, with the same value as in the extension. An
old guide named it for the extension only. Without it, an app that has another Keychain
group first in its entitlements stores the key of the list where the extension does not
find it:

```xml
<key>CallerAPIKeychainAccessGroup</key>
<string>$(AppIdentifierPrefix)com.yourco.app.shared</string>
```

To check, open the Console app on a Mac, select the iPhone, and turn on **Action → Include
Info Messages**. Filter for `CallDirectory`, as one word, and start your app. The code of
our guide starts the sync 60 seconds after the launch. After it, the extension says how
many numbers it loaded.

## Every iPhone app with Live Caller ID: add two hosts to the extension

Add these keys in your own project. An SDK update alone does not add them, because
the Info.plist of the extension belongs to your app.

Apple wants the two hosts of Live Caller ID Lookup in the Info.plist of the
extension. iOS 27.3 does not enforce this yet. Apple says that a later release
will. Then both keys are required, and iOS ignores the hosts that the SDK passes.
See [Apple's onboarding page](https://github.com/apple/pir-service-example/blob/main/Sources/PIRService/PIRService.docc/Onboarding.md).

Open the Info.plist of your Live Lookup **extension**, not the one of your app. In
a React Native or Flutter app it is `ios/LiveLookupExtension/Info.plist`. Add this
at the top level:

```xml
<key>NSPIRConfiguration</key>
<dict>
    <key>PIRServerURL</key>
    <string>https://pir.callerapi.com</string>
    <key>PrivacyPassIssuerURL</key>
    <string>https://pat.callerapi.com</string>
</dict>
```

- **You have your own hosts**, such as `pir-yourco.callerapi.com`: use them here.
  They must be the hosts that your app uses today.
- A value is `https://` and the host. Apple allows no path, no port, and no slash
  at the end.
- On React Native and Flutter, the setup script adds the keys. Update the SDK to a
  version after 1.11.1. On Flutter, then run `cd ios && pod install && cd ..`, because
  `ios/.symlinks` holds the old script until then. Now run the setup script
  again. The new script keeps what your app has. The script of 1.11.1 and
  earlier does not: it replaces the extension folders and the entitlements file of your
  app.
- **You ran the setup script of 1.11.1 or earlier more than once?** Then your Live
  Lookup extension has lost the App Group. A run of the new script sets it again. It
  cannot bring back a right of your own, such as push. Check the entitlements file
  of your app.
- If the build then stops with `unable to read property list`, **Preprocess
  Info.plist File** is on for that target. Turn it off. Our guides up to 1.11.1 told
  native apps to turn it on, and it is not needed.
- The keys reach a phone only with an update of your app. Release it before Apple
  enforces the rule.

## React Native and Flutter on iOS: repair the privacy manifest of your app

Do this before your next upload to App Store Connect. An SDK update alone does not
repair the file, because it belongs to your app.

The setup script of 1.11.1 and earlier wrote a `PrivacyInfo.xcprivacy` that names the
category `NSPrivacyAccessedAPICategoryDeviceIdentifier`. Apple has no such category
and says that App Store Connect rejects an app with an invalid manifest. The mail from
Apple has the code `ITMS-91056`. See
[Apple's technote](https://developer.apple.com/documentation/technotes/tn3181-debugging-invalid-privacy-manifest).

Look for the entry from the root of your app. No output means that you have nothing to
do:

```bash
grep -rl --include=PrivacyInfo.xcprivacy NSPrivacyAccessedAPICategoryDeviceIdentifier ios
```

**With the script:** update the SDK to a version after 1.11.1. On Flutter, then run
`cd ios && pod install && cd ..`, because `ios/.symlinks` holds the old script until
then. Now run the setup script again. It replaces that entry and keeps the rest of the
file. Run the `grep` again to check it. Do not run the script of 1.11.1 or earlier again,
because it writes the wrong file again.

**By hand, with any version:** delete the `<dict>` with that category and add these two to
`NSPrivacyAccessedAPITypes`. If a category is in the list already, add only the missing
reasons to it.

```xml
<dict>
    <key>NSPrivacyAccessedAPIType</key>
    <string>NSPrivacyAccessedAPICategoryFileTimestamp</string>
    <key>NSPrivacyAccessedAPITypeReasons</key>
    <array>
        <string>C617.1</string>
    </array>
</dict>
<dict>
    <key>NSPrivacyAccessedAPIType</key>
    <string>NSPrivacyAccessedAPICategoryUserDefaults</string>
    <key>NSPrivacyAccessedAPITypeReasons</key>
    <array>
        <string>CA92.1</string>
        <string>1C8F.1</string>
    </array>
</dict>
```

You do not have to add the Device ID that the SDK collects. The manifest inside the SDK
names it.

The old script also replaced a manifest that your app had before. If yours named more,
such as collected data, take those entries back from your version control.

## Every iPhone app with a CallerAPI extension: add a privacy manifest to the extension

Apple wants a `PrivacyInfo.xcprivacy` beside each binary that uses an API on its list.
The manifest of your app does not cover an extension. See
[Apple's page](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api).
Our extension templates up to 1.11.1 had no such file. An SDK update alone does not add
it, because the extension belongs to your app.

- **React Native and Flutter:** update the SDK to a version after 1.11.1. On Flutter, then
  run `cd ios && pod install && cd ..`. Now run the setup script again. It adds the file to
  `LiveLookupExtension` and `CallDirectoryExtension`. A manifest that is there already
  stays as it is.
- **Native app:** copy the file from the SDK repository, from `ExtensionTemplate/` for Live
  Caller ID and from `CallDirectoryExtension/` for Call Directory. In Xcode, add each file
  to the target of that extension only.
- **An extension that you added yourself**, such as a second Call Directory extension: the
  script does not know it. Select `CallDirectoryExtension/PrivacyInfo.xcprivacy` in Xcode
  and tick that target too, under **Target Membership**.
- **Your app compiles the SDK sources itself**, from our archive: add the entries of
  `ios/Sources/PrivacyInfo.xcprivacy` to the manifest of your app.

The `CallerAPI` package for Swift Package Manager and CocoaPods now has a manifest of its
own. You do nothing for it. Your build then holds one more small bundle,
`CallerAPI_CallerAPI.bundle` or `CallerAPI.bundle`, with only that file.

To check, build for Release and look into the app:

```bash
find YourApp.app/PlugIns YourApp.app/Extensions -name PrivacyInfo.xcprivacy
```

The list must hold one file directly in each `.appex`.

## Upgrading to 1.8.0 from 1.7.x: Android blocks the first spam call

Source-compatible. Change the version number and rebuild. Nothing else is required.

What changes on Android:

1. **The first call from a known spam number is rejected.** Before 1.8.0 the SDK
   answered from memory only, so the first call after an install, a force stop, a
   reboot, or an app update rang. The SDK now looks the number up before the phone
   rings. The lookup ends after 3 seconds. Without an answer in time, the call rings.
2. **Saved contacts ring.** If your app holds `READ_CONTACTS`, the SDK checks the
   contacts first and lets a saved number ring. Without that permission, Android
   does not show contacts' calls to the screening app at all.
3. **Logcat shows each decision.** Filter on the tag `CallerAPI-Screen`.
4. **Numbers in any format are read correctly.** `(888) 357-8668`, `0795135210` and
   `0041795135210` now reach the right lookup. Before 1.8.0 they missed without an
   error. You do not need to convert numbers yourself.
5. **A caller ID that cannot exist is rejected.** The SDK downloads the
   numbering-range table and keeps it on disk. A number in an unallocated range, or
   with an impossible length for its country, is rejected with no lookup. Logcat
   shows `verdict=INVALID` with the reason. `isSpam` gives `true` for such a number.

On iOS, `isSpam` and `lookupLabel` now read `+`, `00`, and North American numbers. A
number without its country code outside North America gives `CallerAPIError` code `-5`
from `lookupLabel`, where it used to give `nil`. It always missed.

If you replaced the SDK screening service with your own, your service still answers
from `cachedSpamVerdict`. Its first call from a number still rings.

## Upgrading to 1.4.0 from 1.3.x: iOS needs your credentials

Android reads its credentials from manifest `meta-data`, and always has. iOS had no
equivalent, so lookups through the published pod could not authenticate at all. They
failed with `CallerAPIError` code `-2`.

1.4.0 adds the missing path. Do one of the two, once, before your first lookup.

In code:

```swift
import CallerAPI

CallerAPI.configure(CallerAPIConfig(
    sdkKey: "<from the dashboard>",
    sdkSecret: "<from the dashboard>"
))
```

Or in your app's Info.plist, which is also where the Flutter and React Native bridges
read them from:

```xml
<key>CallerAPISDKKey</key>
<string>...</string>
<key>CallerAPISDKSecret</key>
<string>...</string>
```

Nothing else changed. The existing `configure(featureEnabled:)` still compiles, and
still works on a per-customer build with credentials compiled in.

## Android

```kotlin
dependencies {
    implementation("com.callerapi:callerapi-sdk:1.3.0")
}
```

Published to Maven Central, so `mavenCentral()` in your repositories is all that
is required — no credentials and no custom repository. If your organisation
proxies dependencies through Artifactory or Nexus, the coordinates resolve there
as soon as your mirror has synced Central.

## iOS — Swift Package Manager

```swift
dependencies: [
    .package(
        url: "https://github.com/dimondevceo/callerapi-sdk.git",
        from: "1.3.0"
    ),
]
```

Or in Xcode: **File ▸ Add Package Dependencies…**, then *Up to Next Major
Version*. Upgrading later is **File ▸ Packages ▸ Update to Latest Package
Versions**.

The package offers two products and most apps take both:

```swift
.target(name: "YourApp", dependencies: [
    .product(name: "CallerAPI", package: "callerapi-sdk"),
    .product(name: "CallerAPILiveCallerID", package: "callerapi-sdk"),
]),
```

`CallerAPI` is spam detection, caller labels, and the Call Directory blocklist, and
works from iOS 13. `CallerAPILiveCallerID` is Apple's system-level Live Caller ID
Lookup and needs iOS 18. They are additive — neither replaces the other.

## iOS — CocoaPods

The CocoaPods trunk is frozen at 1.6.2. Swift Package Manager is recommended.
CocoaPods still works when the pods point at the mirror tag:

```ruby
pod 'CallerAPI', :git => 'https://github.com/dimondevceo/callerapi-sdk.git', :tag => '<version>'
pod 'CallerAPILiveCallerID', :git => 'https://github.com/dimondevceo/callerapi-sdk.git', :tag => '<version>'   # iOS 18+ Live Caller ID Lookup
```

Then `pod update CallerAPI CallerAPILiveCallerID`.

React Native and Flutter apps add neither pod. From the first release after
1.6.2, the wrapper carries the iOS core, so remove any `pod 'CallerAPI'` line from the Podfile.

The core now compiles into the wrapper module, so there is no `CallerAPI` module
in a React Native or Flutter app. In native host code, such as `AppDelegate.swift`,
replace `import CallerAPI` with the wrapper module:

```swift
import CallerAPIReactNative   // React Native
import callerapi              // Flutter
```

## React Native

```bash
npm install @callerapi/react-native@1.3.0 && cd ios && pod install
```

## Flutter

```yaml
dependencies:
  callerapi: ^1.3.0
```

Then `flutter pub upgrade callerapi`.

Both wrappers pull the native SDKs in themselves — Maven Central on Android and the
`CallerAPI` pod on iOS — so there is nothing else to add. If you are coming from
1.3.0 or earlier and your project has a `CallerAPI` folder or a `jniLibs` directory
that a setup script once copied in, delete it: it is now resolved as a dependency,
and a leftover copy is an older core competing with the current one.

---

## Credentials are runtime configuration

Earlier builds baked your SDK key and secret into the native binary, which is why
each customer received a bespoke archive. They are now supplied at runtime, so the
package you install is identical to every other customer's and can be upgraded
independently of your credentials.

**Android** — in code:

```kotlin
CallerAPI.register(
    context = this,
    config = CallerAPIConfig(
        clientKey = BuildConfig.CALLERAPI_CLIENT_KEY,
        sdkKey = BuildConfig.CALLERAPI_SDK_KEY,
        sdkSecret = BuildConfig.CALLERAPI_SDK_SECRET,
    ),
)
```

…or with no SDK-specific code at all, via the manifest (values can come from your
own Gradle properties, so secrets stay out of source control):

```xml
<application>
    <meta-data android:name="com.callerapi.sdk.CLIENT_KEY" android:value="${callerApiClientKey}" />
    <meta-data android:name="com.callerapi.sdk.SDK_KEY"    android:value="${callerApiSdkKey}" />
    <meta-data android:name="com.callerapi.sdk.SDK_SECRET" android:value="${callerApiSdkSecret}" />
</application>
```

The manifest route also covers the case where Android starts your process to
deliver an incoming call before your `Application.onCreate` has configured the SDK
in code.

**iOS** — `CallerAPILiveCallerID.bootstrap(_:)` already takes the client key as a
parameter; nothing changes.

> **A note on secrecy.** A key shipped inside an app binary is recoverable by
> anyone who can run that app, on every platform. Treat `sdkKey`/`sdkSecret` as
> identifying, not authenticating: the server rate-limits and meters per device,
> and abuse is detected server-side. Never reuse these values for anything that
> guards data outside the SDK.

## Device attestation (optional, recommended)

Because your credentials ship inside your app, possession of them proves nothing on
its own. From 1.3.0 the SDK can prove instead that a request came from a genuine,
unmodified build of *your* app on a genuine device — something an attacker holding
your extracted key cannot produce.

This is off until CallerAPI enables it for your account, and enabling it is a
conversation rather than a switch: it starts in a monitoring mode that records what
enforcement *would* have rejected, so you can see the effect on your own fleet
before anything is refused.

**Android** — add the Play Integrity dependency. It is not a transitive dependency
of ours because it needs the Google Cloud project attached to your own Play Console
listing:

```kotlin
dependencies {
    implementation("com.google.android.play:integrity:1.4.0")
}
```

You will also need to grant CallerAPI a service account that can decode your
integrity tokens — Google encrypts them to your cloud project, so we cannot read
them otherwise. Ask support for the current instructions.

Without the dependency the SDK still works; it simply reports no attestation.

**iOS** — nothing to add. App Attest is part of the OS and the SDK uses it
automatically once your account has it enabled. It does not work on the simulator,
so test on a real device.

**Both** — the SDK also now reports your app's identity on every authentication:
the bundle identifier on iOS, and the `applicationId` plus signing-certificate
SHA-256 on Android, read from the OS rather than from configuration. If you use
Play App Signing, the digest CallerAPI needs is the one Play shows under **App
signing key certificate**, not your upload key.

### If a device is refused

The SDK logs the reason and what to do about it. The reasons you are most likely to
see while setting this up:

| Reason | Meaning |
|---|---|
| `package_mismatch` / `cert_mismatch` / `bundle_mismatch` | Your credential is provisioned for a different app. Usually a re-signed build or an upload-key digest where the Play signing digest was needed. |
| `attestation_required` | Attestation is required and this build sent none — on Android, the Play Integrity dependency is missing. |
| `integrity_device_*` | Play Integrity judged the device or build untrustworthy: an emulator, a rooted device, or a sideloaded APK. |
| `attestation_development_build` | A development-profile iOS build. Use TestFlight or App Store. |
| `mau_cap_reached` | Your plan's monthly active device ceiling. Contact CallerAPI. |

## Version policy and upgrade prompts

Each heartbeat returns `latest_sdk_version`, `min_supported_sdk_version` and
`sdk_deprecated`. Surface it so users on an unsupported build get updated:

- **Android** — the SDK logs a warning; `Metering` also exposes the values if you
  want to drive your own UI.
- **iOS** — `try await CallerAPILiveCallerID.sendHeartbeat()` returns a
  `HeartbeatResult` with `isDeprecated` and `latestVersion`.

## 1.2.0 → 1.3.0

Source-compatible; no code changes are required. Everything new is opt-in per
account and defaults to off, so an existing integration behaves exactly as it did.

Two things worth knowing:

1. **Your app's identity is now reported on every authentication.** Nothing to do,
   but if your account already has identity pinning configured for a *different*
   package name or signing certificate, requests will be refused — see the table
   above. Check with support before upgrading if you have re-signed your app.
2. **`app_version` now reports the real SDK version.** It was previously hardcoded
   to `1.0.0`, so CallerAPI's version policy could not tell an outdated integration
   from a current one. Deprecation warnings will start being accurate.

## 1.1.x → 1.2.0

Source-compatible. Two behaviour changes worth knowing:

1. **Android call screening no longer performs network I/O.** `onScreenCall` now
   answers from the local cache and responds immediately, then warms the cache in
   the background. A first-ever caller is allowed through rather than delaying the
   ring; a repeat caller is screened. If you called `CallerAPI.isSpam` from your
   own screening code, switch to `CallerAPI.cachedSpamVerdict` — it returns
   `SPAM`, `CLEAN` or `UNKNOWN` and never blocks.
2. **Consented block counts are reported on exactly one channel.** If you were
   reconciling numbers against the dashboard, previous versions could double-count
   blocks; the totals reported from 1.2.0 are lower and correct.
