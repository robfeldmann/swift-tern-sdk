#!/usr/bin/env bash
# Builds each snippet of Snippets/ with warnings as errors. SwiftPM builds a snippet with
# none of the package's settings, so `swift build` alone lets a warning in one pass, a call
# of a deprecated API among them; `-Xswiftc -warnings-as-errors` makes it fail. The flag
# reaches every module the build compiles, so the build has its own folder,
# .build/snippets, and leaves the package's own build as it was. `mise run build-snippets`,
# which `mise run check` runs, and CI's test jobs run it
# (docs/guides/toolchains-and-ci.md, "Sample code").
set -euo pipefail
export SWIFT_TERN_SDK_WARNINGS_AS_ERRORS=1
cd "$(dirname "${BASH_SOURCE[0]}")/.."
for snippet in Snippets/*.swift; do
  name="$(basename "$snippet" .swift)"
  swift build --scratch-path .build/snippets --product "$name" -Xswiftc -warnings-as-errors
done
