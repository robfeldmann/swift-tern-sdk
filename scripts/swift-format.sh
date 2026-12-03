#!/usr/bin/env bash
# Runs swift-format from the Xcode toolchain mise.toml selects on macOS (DEVELOPER_DIR),
# so formatting matches the toolchain that builds the package, or from PATH elsewhere.
set -euo pipefail

if [[ "$(uname -s)" == "Darwin" ]] && xcrun --find swift-format > /dev/null 2>&1; then
  exec xcrun swift-format "$@"
fi
exec swift-format "$@"
