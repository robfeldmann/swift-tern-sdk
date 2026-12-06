#!/usr/bin/env python3
"""Check that the package's own builds keep warnings as errors.

Package.swift gives every Swift target `.treatAllWarnings(as: .error)` only when
SWIFT_TERN_SDK_WARNINGS_AS_ERRORS is set (mise.toml sets it for every task, the CI
workflow and the guests' scripts for theirs), so a client built by Xcode 26 can depend on
the package. This reads the manifest the way this environment evaluates it, with
`swift package dump-package`, and fails unless every target with Swift settings has the
setting: a run that lost the variable builds the package with warnings and passes.
"""

from __future__ import annotations

import json
import subprocess
import sys


def main() -> int:
    manifest = subprocess.run(
        ["swift", "package", "dump-package"], capture_output=True, text=True, check=False
    )
    if manifest.returncode != 0:
        print(f"swift package dump-package failed:\n{manifest.stderr}", file=sys.stderr)
        return 1
    missing: list[str] = []
    checked = 0
    for target in json.loads(manifest.stdout)["targets"]:
        settings = [s for s in target["settings"] if s["tool"] == "swift"]
        if not settings:
            continue  # a C target
        checked += 1
        if not any(s["kind"].get("treatAllWarnings") == {"_0": "error"} for s in settings):
            missing.append(target["name"])
    if checked == 0:
        print("error: no target has Swift settings; was the manifest read?", file=sys.stderr)
        return 1
    if missing:
        print(
            "error: warnings are not errors in " + ", ".join(missing) + ".\n"
            "Package.swift applies `.treatAllWarnings(as: .error)` only when "
            "SWIFT_TERN_SDK_WARNINGS_AS_ERRORS is set, which mise.toml's [env] and the CI workflow's env do "
            "(docs/guides/toolchains-and-ci.md).",
            file=sys.stderr,
        )
        return 1
    print(f"warnings are errors in all {checked} Swift targets")
    return 0


if __name__ == "__main__":
    sys.exit(main())
