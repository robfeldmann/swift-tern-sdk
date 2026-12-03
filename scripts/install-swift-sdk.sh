#!/usr/bin/env bash
# Installs a Swift SDK that scripts/config/swift-sdks.json pins, checked against its
# checksum: `scripts/install-swift-sdk.sh staticLinux 6.3.3` or `... wasm 6.4.3`.
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "usage: scripts/install-swift-sdk.sh <staticLinux|wasm> <swift version>" >&2
  exit 2
fi
kind="$1"
version="$2"

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
metadata_file="$repo_root/scripts/config/swift-sdks.json"

bundle_id="$(jq -er --arg kind "$kind" --arg version "$version" '.[$kind][$version].bundleID' "$metadata_file")"
checksum="$(jq -er --arg kind "$kind" --arg version "$version" '.[$kind][$version].checksum' "$metadata_file")"
url="$(jq -er --arg kind "$kind" --arg version "$version" '.[$kind][$version].url' "$metadata_file")"

if swift sdk list 2>/dev/null | grep -qx "$bundle_id"; then
  echo "✅ Swift SDK already installed: $bundle_id"
  exit 0
fi

echo "Installing Swift SDK $bundle_id"
swift sdk install "$url" --checksum "$checksum"
