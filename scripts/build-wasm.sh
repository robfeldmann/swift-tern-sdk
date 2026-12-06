#!/usr/bin/env bash
# Builds the library for WebAssembly (WASI) with the Swift SDK for WebAssembly that
# scripts/config/swift-sdks.json pins, the Swift version given or else the newest it
# lists (compared as numbers), then for Embedded Swift with the embedded SDK of the same
# bundle (its id is the bundle's with `-embedded` after it). A library links nothing, so
# last it builds scripts/embedded-client, a program that uses both modules, for the
# embedded SDK in release: that shows what a client of Embedded Swift must link. It runs
# no test. The SDK works only with a swift.org toolchain of the same version, not Xcode's
# compiler: CI's `WebAssembly` job runs this script on Linux.
set -euo pipefail
# Package.swift makes warnings errors only when this is set; a build of the package's own
# code never depends on the caller's environment for it (docs/guides/toolchains-and-ci.md).
export SWIFT_TERN_SDK_WARNINGS_AS_ERRORS=1

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

version="${1:-$(jq -er '.wasm | keys | sort_by(split(".") | map(tonumber)) | last' scripts/config/swift-sdks.json)}"
bundle_id="$(jq -er --arg version "$version" '.wasm[$version].bundleID' scripts/config/swift-sdks.json)"

scripts/install-swift-sdk.sh wasm "$version"
for sdk in "$bundle_id" "$bundle_id-embedded"; do
  for target in TernWire TernCore; do
    echo "▶ $target for $sdk"
    swift build --swift-sdk "$sdk" --target "$target"
  done
done

echo "▶ embedded-client for $bundle_id-embedded"
swift build -c release --swift-sdk "$bundle_id-embedded" \
  --package-path scripts/embedded-client
