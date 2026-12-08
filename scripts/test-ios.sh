#!/usr/bin/env bash
# Runs the tests of TernWire, TernCore and TernSDK on an iOS Simulator that this script
# creates, boots with no window and deletes however the run ends, with the Xcode that
# DEVELOPER_DIR selects and the newest iOS runtime that Xcode's SDK is not older than.
#
# It builds the test bundles with `xcodebuild build-for-testing`, then runs each bundle
# with Xcode's own `xctest` agent through `simctl spawn`, not with `xcodebuild test`: the
# package's bundles have no host app, and for such a bundle `xcodebuild test` launches
# `xctest` stopped, then waits for Instruments' service hub to connect, which does not
# (xcodebuild reports "failed to bless service hub" and the run hangs until it is
# killed). `simctl spawn` needs only the booted device. It runs the same Swift Testing
# suites, and the simulator shares the Mac's file system, so the tests that read the
# vectors and the sources by `#filePath` find them.
#
# CI's `iOS` job runs this script, and `mise run test-ios` runs it on a Mac and skips it
# elsewhere. Logs are in .build/test-ios/, and a limit of 10 minutes ends a bundle that
# hangs (override with TEST_IOS_BUNDLE_SECONDS).
set -euo pipefail
# Package.swift makes warnings errors only when this is set; a build of the package's own
# code never depends on the caller's environment for it (docs/guides/toolchains-and-ci.md).
export SWIFT_TERN_SDK_WARNINGS_AS_ERRORS=1

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "error: running tests on an iOS Simulator needs a Mac with Xcode" >&2
  exit 1
fi

work=".build/test-ios"
derived="$repo_root/$work/DerivedData"
products="$derived/Build/Products/Debug-iphonesimulator"
bundles=(TernWireTests TernCoreTests TernSDKTests)
limit="${TEST_IOS_BUNDLE_SECONDS:-600}"
name="tern-sdk-tests-$$"
say() { echo "test-ios: $*" >&2; }

udid=
child=
# shellcheck disable=SC2329 # run by the traps below
cleanup() {
  local status=$?
  trap - EXIT INT TERM HUP
  if [[ -n "$child" ]]; then
    kill "$child" 2>/dev/null || true
  fi
  # The device is also found by its name: an interrupt while `simctl create` runs leaves
  # `udid` empty with the device made.
  for device in "$udid" "$name"; do
    if [[ -n "$device" ]] && xcrun simctl list devices | grep -qF -e "    $device (" -e "($device)"; then
      xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
      xcrun simctl delete "$device" >/dev/null 2>&1 || true
      say "deleted the simulator $device"
    fi
  done
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

mkdir -p "$work"
swift --version 2>&1 | head -n 1

# `Package.resolved` is ignored by Git and differs between Xcodes (Xcode 27 pins
# swift-issue-reporting where Xcode 26.6 pins xctest-dynamic-overlay, and `mise run
# test-swift-6.4` writes the first), and xcodebuild stops on a resolved file that is out
# of date for it ("an out-of-date resolved file was detected"). `swift package resolve`
# leaves an existing file as it is, so the file is deleted and made again with this
# Xcode's own resolution before xcodebuild reads it; the next run of another Xcode
# makes it again.
say "resolving the packages"
rm -f Package.resolved
swift package resolve >"$work/resolve.log" 2>&1 || {
  tail -n 20 "$work/resolve.log" >&2
  exit 1
}

say "building the tests for the iOS Simulator"
started=$SECONDS
xcodebuild build-for-testing -scheme swift-tern-sdk-Package \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$derived" \
  >"$work/build.log" 2>&1 || {
  # Each error under the task it came from, which xcodebuild logs as the first line of a
  # blank-line-separated block (its target and file, or the module it built), then
  # xcodebuild's own list of the commands that failed, which names their targets. The
  # `Copy …` tasks are left out: they fail only because a product they copy was not built.
  awk '
    /^The following build commands failed:/ { exit }
    /^$/ { task = ""; shown = 0; next }
    task == "" { task = $0 }
    task ~ /^Copy / { next }
    /error:/ { if (!shown) print task; shown = 1; print }
  ' "$work/build.log" | head -n 60 >&2 || true
  sed -n '/^The following build commands failed:/,$p' "$work/build.log" |
    grep -v '^[[:space:]]*Copy ' | head -n 30 >&2 || true
  say "the build failed; the whole log is $work/build.log"
  exit 1
}
say "built in $((SECONDS - started)) s"

# The newest iOS runtime that is not newer than the simulator SDK and not older than the
# iOS the manifest declares (the minimum that scripts/build-ios.sh builds at), with the
# newest numbered iPhone it offers (an iPhone 17).
minimum="26.0"
sdk_version="$(xcrun --sdk iphonesimulator --show-sdk-version)"
choice="$(xcrun simctl list runtimes --json | jq -r --arg sdk "$sdk_version" --arg min "$minimum" '
  def version: split(".") | map(tonumber);
  [ .runtimes[]
    | select(.platform == "iOS" and .isAvailable
        and (.version | version) <= ($sdk | version)
        and (.version | version) >= ($min | version))
    | . as $runtime
    | [ .supportedDeviceTypes[] | select(.name | test("^iPhone [0-9]+$")) ] as $phones
    | select($phones | length > 0)
    | { runtime: $runtime.identifier, version: $runtime.version,
        device: ($phones | max_by(.name | ltrimstr("iPhone ") | tonumber)) } ]
  | sort_by(.version | version) | last
  | if . == null then empty
    else [.runtime, .version, .device.identifier, .device.name] | @tsv end')"
if [[ -z "$choice" ]]; then
  say "error: no iOS runtime from $minimum to Xcode's iOS $sdk_version Simulator SDK is installed"
  exit 1
fi
IFS=$'\t' read -r runtime runtime_version device_type device_name <<<"$choice"

udid="$(xcrun simctl create "$name" "$device_type" "$runtime")"
say "created $device_name ($udid) on iOS $runtime_version"
started=$SECONDS
xcrun simctl bootstatus "$udid" -b >"$work/boot.log" 2>&1 || {
  tail -n 20 "$work/boot.log" >&2
  say "the simulator did not boot"
  exit 1
}
say "booted in $((SECONDS - started)) s, with no window"

# What the `xctest` agent needs to find the frameworks it loads: the products, and the
# simulator platform's own (XCTest, Swift Testing).
platform="$(xcrun --sdk iphonesimulator --show-sdk-platform-path)/Developer"
sdk_developer="$platform/SDKs/iPhoneSimulator.sdk/Developer"
export SIMCTL_CHILD_DYLD_FRAMEWORK_PATH="$products:$products/PackageFrameworks:$platform/Library/Frameworks:$sdk_developer/Library/Frameworks"
export SIMCTL_CHILD_DYLD_LIBRARY_PATH="$platform/usr/lib:$sdk_developer/usr/lib"

status=0
for bundle in "${bundles[@]}"; do
  log="$work/$bundle.log"
  started=$SECONDS
  xcrun simctl spawn "$udid" "$platform/Library/Xcode/Agents/xctest" \
    "$products/$bundle.xctest" >"$log" 2>&1 &
  child=$!
  timed_out=false
  while kill -0 "$child" 2>/dev/null; do
    if ((SECONDS - started >= limit)); then
      kill "$child" 2>/dev/null || true
      timed_out=true
      break
    fi
    sleep 1
  done
  bundle_status=0
  wait "$child" 2>/dev/null || bundle_status=$?
  child=
  grep -E '^✘ Test .* (failed|recorded an issue)' "$log" | grep -v 'Test run with' |
    head -n 40 >&2 || true
  grep -E '^(✔|✘|━) Test run with' "$log" >&2 || true
  if [[ "$timed_out" == true ]]; then
    say "$bundle: no end after $limit s; the log is $log"
    status=1
  elif [[ "$bundle_status" -ne 0 ]] || ! grep -qE 'Test run with [0-9]+ tests? .* passed' "$log"; then
    say "$bundle: failed (exit $bundle_status); the end of the log, which is $log:"
    tail -n 30 "$log" >&2
    status=1
  else
    say "$bundle: passed in $((SECONDS - started)) s"
  fi
done
exit "$status"
