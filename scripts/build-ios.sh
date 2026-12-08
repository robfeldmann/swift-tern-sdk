#!/usr/bin/env bash
# Builds TernWire, TernCore and TernSDK for an iOS device (arm64) and for the iOS
# Simulator (arm64) with the Xcode that DEVELOPER_DIR selects, at the iOS 26 the manifest
# declares as the minimum. It runs no test and needs neither a signing identity nor a
# simulator runtime, only the iOS platform's SDKs; scripts/test-ios.sh runs the tests on
# a simulator. Only a Mac has them: CI's `iOS` job runs this script, and `mise run
# build-ios` skips it elsewhere.
set -euo pipefail
# Package.swift makes warnings errors only when this is set; a build of the package's own
# code never depends on the caller's environment for it (docs/guides/toolchains-and-ci.md).
export SWIFT_TERN_SDK_WARNINGS_AS_ERRORS=1

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "error: building for iOS needs a Mac with Xcode" >&2
  exit 1
fi

minimum="26.0"
swift --version 2>&1 | head -n 1

# build <label> <sdk name> <triple> <scratch folder>
build() {
  local label="$1" sdk_name="$2" triple="$3" scratch="$4" sdk target
  if ! sdk="$(xcrun --sdk "$sdk_name" --show-sdk-path 2>&1)"; then
    echo "error: this Xcode has no $sdk_name SDK (install its iOS platform): $sdk" >&2
    return 1
  fi
  # Each target is named, so a failure says which one it is in.
  for target in TernWire TernCore TernSDK; do
    echo "▶ $target for $label ($triple)"
    swift build --triple "$triple" --sdk "$sdk" --scratch-path "$scratch" \
      --target "$target"
  done
}

build "an iOS device" iphoneos "arm64-apple-ios$minimum" .build/ios-device
build "the iOS Simulator" iphonesimulator "arm64-apple-ios$minimum-simulator" \
  .build/ios-simulator
