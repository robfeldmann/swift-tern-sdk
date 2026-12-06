#!/usr/bin/env bash
# Cross-compiles the library for x86_64 and aarch64 with Swift's Static Linux SDK, the
# version .swift-version names. It runs no test: the SDK has no test runner.
#
# The SDK works only with a swift.org toolchain of the same version, not Xcode's compiler:
# CI's `static Linux SDK` job runs this script on Linux. On a Mac, swiftly's toolchain of
# that version is used when it is installed (`swiftly install <version>`).
set -euo pipefail
# Package.swift makes warnings errors only when this is set; a build of the package's own
# code never depends on the caller's environment for it (docs/guides/toolchains-and-ci.md).
export SWIFT_TERN_SDK_WARNINGS_AS_ERRORS=1

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

swift_version="$(tr -d '[:space:]' < .swift-version)"
swift_command=(swift)
# Both report "Apple Swift version" on macOS; Xcode's compiler names its build
# `(swiftlang-6.3.3.1.3 …)`, a swift.org toolchain `(swift-6.3.3-RELEASE)`.
if swift --version 2>/dev/null | grep -q '(swiftlang-'; then
  if command -v swiftly > /dev/null 2>&1 \
    && swiftly list 2>/dev/null | grep -qE "Swift ${swift_version//./\\.}( |$)"; then
    swift_command=(swiftly run "+$swift_version" swift)
  else
    echo "error: the Static Linux SDK needs the swift.org Swift $swift_version toolchain, not Xcode's compiler." >&2
    echo "Install it with 'swiftly install $swift_version', or rely on CI's static Linux SDK job." >&2
    exit 1
  fi
fi

scripts/install-swift-sdk.sh staticLinux "$swift_version"
for arch in x86_64 aarch64; do
  for target in TernWire TernCore TernSDK; do
    echo "▶ $target for $arch-swift-linux-musl"
    "${swift_command[@]}" build --swift-sdk "$arch-swift-linux-musl" --target "$target"
  done
done
