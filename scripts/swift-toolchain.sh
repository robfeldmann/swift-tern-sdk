#!/usr/bin/env bash
# Sourced by a task that must run with a compiler of its own, never run: it defines
# functions and does nothing else. Each prints `swift --version` and exits the task, with
# an error, when it cannot give the compiler.

# The floor: the compiler .swift-version names, major and minor. A run with another one
# would pass what it has not earned.
require_swift_floor() {
  local floor version
  floor="$(cut -d. -f1,2 "$MISE_PROJECT_ROOT/.swift-version")"
  version="$(swift --version 2>&1)"
  echo "$version"
  if ! grep -Eq "Swift version ${floor//./\\.}\." <<<"$version"; then
    echo "error: the floor run needs Swift ${floor}, but \`swift\` is not it (DEVELOPER_DIR is '${DEVELOPER_DIR:-}'); select Xcode 26.6 with DEVELOPER_DIR, or put a Swift ${floor} toolchain first on PATH" >&2
    exit 1
  fi
}

# Swift 6.4, which on a Mac is the newest installed Xcode that ships it: mise selects the
# floor's Xcode, so each installed one is asked, the newest name first, for its compiler
# rather than trust its folder's name. Later commands of the task use that Xcode.
use_swift_6_4() {
  local candidate version
  if [[ "$(uname -s)" == "Darwin" ]] && ! swift --version 2>&1 | grep -Eq 'Swift version 6\.4\.'; then
    while read -r candidate; do
      if DEVELOPER_DIR="$candidate/Contents/Developer" swift --version 2>&1 | grep -Eq 'Swift version 6\.4\.'; then
        export DEVELOPER_DIR="$candidate/Contents/Developer"
        break
      fi
    done < <(printf '%s\n' /Applications/Xcode*.app | sort -rV)
  fi
  version="$(swift --version 2>&1)"
  echo "$version"
  if ! grep -Eq 'Swift version 6\.4\.' <<<"$version"; then
    echo "error: this run needs Swift 6.4, but \`swift\` is not it (DEVELOPER_DIR is '${DEVELOPER_DIR:-}'); install Xcode 27 in /Applications or put a Swift 6.4 toolchain first on PATH" >&2
    exit 1
  fi
}
