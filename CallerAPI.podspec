# CocoaPods spec for the CallerAPI core iOS SDK.
#
# Swift Package Manager (Package.swift, alongside this file) is the primary
# channel. This spec exists because a large share of enterprise iOS apps — and
# every React Native and Flutter app — are CocoaPods-based and cannot consume a
# SwiftPM package. Both point at the same git tag, so there is exactly one
# release artifact per version.
#
# The CocoaPods trunk is read-only and stays at 1.6.2, so this spec is used from
# the git tag:
#
#   pod 'CallerAPI', :git => 'https://github.com/dimondevceo/callerapi-sdk.git', :tag => '<version>'
#
# The React Native and Flutter wrappers do not depend on this pod. They carry
# the same core (see sdk/scripts/vendor-ios-core.sh).
#
# Paths are relative to the root of the public github.com/dimondevceo/callerapi-sdk
# mirror (see sdk/scripts/build-ios-mirror.sh), which is where this file lands.
Pod::Spec.new do |s|
  s.name         = 'CallerAPI'
  s.version      = '1.11.2'
  s.summary      = 'Privacy-preserving spam detection and caller labels for iOS.'
  s.description  = <<~DESC
    Caller identification and spam detection with a k-anonymity lookup protocol:
    the device reveals only a short hash prefix, never the number being looked
    up. Includes the CallKit Call Directory blocklist path used to block spam on
    iOS 13-17, where the system allows no per-call network lookup.

    For iOS 18's system-level Live Caller ID Lookup, add the
    CallerAPILiveCallerID pod as well — the two are additive.
  DESC
  s.homepage     = 'https://callerapi.com'
  s.license      = { :type => 'Commercial', :file => 'LICENSE' }
  s.author       = { 'CallerAPI' => 'support@callerapi.com' }
  s.source       = {
    :git => 'https://github.com/dimondevceo/callerapi-sdk.git',
    # Bare version tags in the mirror, so SwiftPM's `from: "1.3.1"` and CocoaPods
    # resolve the same commit.
    :tag => s.version.to_s
  }

  s.platform              = :ios, '13.0'
  s.swift_versions        = ['5.9']
  s.source_files          = 'Sources/CallerAPI/**/*.swift'
  s.resource_bundles      = {
    'CallerAPI' => ['Sources/CallerAPI/PrivacyInfo.xcprivacy']
  }
  # Self-contained: libcurl and mbedTLS are statically inside the xcframework,
  # because iOS ships no libcurl. zlib is the only system library needed.
  s.vendored_frameworks   = 'CallerAPI.xcframework'
  s.libraries             = 'z'
  s.frameworks            = 'Foundation', 'CallKit', 'BackgroundTasks', 'Security'

  # The xcframework carries a static library plus a module map declaring
  # `CallerAPICCore`. CocoaPods does not wire a module map from inside a vendored
  # static xcframework into the Swift compile, so it is passed explicitly. Without
  # it the `import CallerAPICCore` in Sources/CallerAPI fails to resolve and every
  # call into the C core is an undefined symbol.
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    # The Call Directory extension uses this pod too, and then CocoaPods compiles
    # it as extension code. Xcode 16 stops there at the background task, which only
    # the app registers. The Swift package compiles without this limit as well.
    'APPLICATION_EXTENSION_API_ONLY' => 'NO',
    'OTHER_SWIFT_FLAGS' => '$(inherited) -Xcc ' \
      '-fmodule-map-file="${PODS_XCFRAMEWORKS_BUILD_DIR}/CallerAPI/Headers/module.modulemap"',
  }
end
