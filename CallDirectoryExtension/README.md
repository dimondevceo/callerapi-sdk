# Call Directory extension template

Ships in every SDK zip at **`ios/CallDirectoryExtension/`**. Copied into RN/Flutter apps by
`setup_callerapi_ios.sh` from `ios/templates/CallDirectoryExtension/`.

| File | Purpose |
| --- | --- |
| `CallDirectoryHandler.swift` | Extension entry |
| `AppConfig.swift` | App group + extension bundle id (setup script rewrites from host id) |
| `Bridge.h` | `#include "callerapi.h"`, for the zip only |
| `Info.plist` | CallKit NSExtension, keychain plist key, and the slice of the list this extension loads |
| `CallDirectoryExtension.entitlements` | App Group + Keychain |
| `PrivacyInfo.xcprivacy` | Apple's privacy manifest, for the extension target only |
| `Host.entitlements` | Same groups for the **host** app |

Full steps: [`../CALL-DIRECTORY-XCODE.md`](../CALL-DIRECTORY-XCODE.md).  
RN/Flutter: [`../../react-native/IOS-INTEGRATION.md`](../../react-native/IOS-INTEGRATION.md) or [`../../flutter/IOS-INTEGRATION.md`](../../flutter/IOS-INTEGRATION.md).
