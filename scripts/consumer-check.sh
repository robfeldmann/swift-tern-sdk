#!/usr/bin/env bash
# Builds a minimal package that depends on this checkout, as an app's package would,
# with `xcodebuild` and the Xcode that DEVELOPER_DIR selects, on a derived-data folder of
# its own. Xcode 26's build system adds `-suppress-warnings` to a dependency's targets, and
# the compiler refuses that beside `-warnings-as-errors`, which Package.swift applies only
# when SWIFT_TERN_SDK_WARNINGS_AS_ERRORS is set (docs/guides/toolchains-and-ci.md); this
# builds without it, as a client does, and prints the first error and exits 1 when the
# build fails. `swift build` does not add the flag, so only `xcodebuild` shows this. It
# needs a Mac with Xcode and the network, for the packages the SDK depends on.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "error: the consumer check needs a Mac with Xcode" >&2
  exit 1
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/tern-consumer-check.XXXXXX")"
build=""
# An index store still being written when xcodebuild dies can make a single `rm -rf` fail.
cleanup() { rm -rf "$work" 2> /dev/null || { sleep 1; rm -rf "$work"; }; }
# xcodebuild runs in the background so that a signal stops it and waits for it before the
# folder goes: bash otherwise runs its trap only after the build has ended.
interrupted() {
  if [[ -n "$build" ]]; then
    kill "$build" 2> /dev/null || true
    wait "$build" 2> /dev/null || true
  fi
  exit 130
}
trap cleanup EXIT
trap interrupted INT TERM

# A path dependency's identity is its folder's name, lower-cased.
package="$(basename "$repo_root" | tr '[:upper:]' '[:lower:]')"
mkdir -p "$work/consumer/Sources/Consumer"
cat > "$work/consumer/Package.swift" <<SWIFT
// swift-tools-version: 6.3

import PackageDescription

let package = Package(
  name: "Consumer",
  platforms: [.macOS(.v26)],
  products: [.library(name: "Consumer", targets: ["Consumer"])],
  dependencies: [.package(path: "$repo_root")],
  targets: [
    .target(
      name: "Consumer",
      dependencies: [
        .product(name: "TernCore", package: "$package"),
        .product(name: "TernSDK", package: "$package"),
        .product(name: "TernWire", package: "$package"),
      ]
    )
  ],
  swiftLanguageModes: [.v6]
)
SWIFT
cat > "$work/consumer/Sources/Consumer/Consumer.swift" <<'SWIFT'
import TernCore
import TernSDK
import TernWire

public enum ConsumerProbe {
  public static var variant: String { TernWire.AttachmentVariant.pill.rawValue }
  public static var bytes: [UInt8] { ProgramSessionResponse().bytes }
  public static func element() -> AnyElement<Int> { AnyElement(Text<Int>("hello")) }
}
SWIFT

xcodebuild -version | sed -n 1p
cd "$work/consumer"
# The check needs no index of the build, which is also slower with one.
env -u SWIFT_TERN_SDK_WARNINGS_AS_ERRORS xcodebuild build -scheme Consumer \
  -destination 'platform=macOS' -derivedDataPath "$work/derived-data" \
  COMPILER_INDEX_STORE_ENABLE=NO > "$work/build.log" 2>&1 &
build=$!
status=0
wait "$build" || status=$?
build=""
if ((status != 0)); then
  echo "error: a package that depends on this one does not build with xcodebuild:" >&2
  grep -m1 'error:' "$work/build.log" >&2 || tail -n 20 "$work/build.log" >&2
  exit 1
fi
echo "A package that depends on this one builds with xcodebuild."
