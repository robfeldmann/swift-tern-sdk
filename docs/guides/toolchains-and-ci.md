---
type: guide
description: The Swift versions the package is built and tested with, the gate's two test runs, and what each CI job does
---

# Toolchains and CI

The package's floor is Swift 6.3, and it is tested with Swift 6.4 as well.

## On this machine

| Task                      | Toolchain                                                                                                             | Build folder                                  |
| ------------------------- | --------------------------------------------------------------------------------------------------------------------- | --------------------------------------------- |
| `mise run test`           | Xcode 26.6, Swift 6.3.3 (the floor)                                                                                   | `.build/`                                     |
| `mise run test-swift-6.4` | Xcode 27.2, Swift 6.4                                                                                                 | `.build/swift-6.4/`                           |
| `mise run build-failures` | Xcode 26.6, then Xcode 27.2: Swift 6.3.3, then 6.4                                                                    | `.build/`, then `.build/swift-6.4/`           |
| `mise run build-ios`      | Xcode 26.6, Swift 6.3.3 (the floor)                                                                                   | `.build/ios-device/`, `.build/ios-simulator/` |
| `mise run test-ios`       | Xcode 26.6, Swift 6.3.3 (the floor)                                                                                   | `.build/test-ios/`                            |
| `mise run consumer-check` | Xcode 26.6 (the floor), then Xcode 27.2: `xcodebuild` builds a package that depends on this one                       | a temporary folder, deleted after             |
| `mise run check`          | the oracles, the ledger, both test runs, the pages that must not build, the iOS and consumer builds, then every check | all                                           |

`mise.toml`'s `DEVELOPER_DIR` selects Xcode 26.6 for every task, and `test-swift-6.4` looks for the installed Xcode whose `swift --version` says 6.4 and uses it for its own run; so does the second half of `build-failures`. The tasks share that code and the `.build/swift-6.4` folder's name in `scripts/swift-toolchain.sh`. Each test run prints its compiler and stops unless it is the one it is named for, so a Mac whose `DEVELOPER_DIR` falls back to a single Xcode 27 fails the floor run instead of passing it with Swift 6.4; on Linux the `swift` first on `PATH` must be the right one. The two runs keep separate build folders, so neither rebuilds the other's modules.

## What a Swift 6.3 manifest accepts

`Package.swift` is at tools version 6.3. It takes `.strictMemorySafety()`, `.treatAllWarnings(as: .error)` (only in the package's own builds, as the next section says) and the five upcoming features the package enables (`ExistentialAny`, `InferIsolatedConformances`, `InternalImportsByDefault`, `MemberImportVisibility` and `NonisolatedNonsendingByDefault`).

A noncopyable type cannot conform to `Equatable` before Swift 6.4, so `ProgramStreamDecoder`'s conformance sits behind `#if compiler(>=6.4)`.

## Warnings as errors

Every Swift target builds with `.treatAllWarnings(as: .error)` when the environment variable `SWIFT_TERN_SDK_WARNINGS_AS_ERRORS` is set to anything but the empty string, and without it when it is not. The package's own builds set it: `mise.toml`'s `[env]` for every `mise run` task, the `env` of `.github/workflows/ci.yml` for every CI job, and `scripts/vm.py`'s Linux script and `scripts/run-windows-tests.ps1` for the guests, which a Mac's environment does not reach. Each script in `scripts/` that builds the package (`test-ios.sh`, `build-ios.sh`, `build-wasm.sh` and `build-static-linux.sh`) exports it itself, so an `xcodebuild` of the package's own code never depends on the caller for it; any other command that builds the package outside those sets it too.

A package that depends on this one never sets it, so its builds take the SDK's targets without the setting. Xcode 26's build system adds `-suppress-warnings` to the targets of a dependency, and the compiler stops on `-warnings-as-errors` beside it (`error: conflicting options '-warnings-as-errors' and '-suppress-warnings'`), so an app built by Xcode 26 could not depend on a package that sets it unconditionally. `swift build` and `swift test` do not add the flag, and Xcode 27 builds the target with it; only `xcodebuild` with Xcode 26 shows the error. `swift build` and `swift test` evaluate the manifest again when the environment changes, so a build with the variable set after one without it takes the setting up, and the reverse. `xcodebuild` keeps the manifest it first evaluated in a derived-data folder until `Package.swift`'s content changes, whatever the environment says later: a folder that first saw a build without the variable stays lenient, and one that first saw it set keeps failing on Xcode 26 in a consumer's build. A consumer whose derived data ever saw the variable set deletes that derived data.

`scripts/check-warnings-gate.py`, part of `mise run test-scripts`, reads the manifest in the task's environment with `swift package dump-package` and fails unless every target with Swift settings has the setting, so a task that loses the variable fails the gate. CI's `test` job runs it before `Build`, in the job's own environment and without mise (with `python3`, or `python` where there is no `python3`), so it fails when the workflow's `env` loses the variable. `scripts/consumer-check.sh` builds a package of one library target that imports `TernWire`, `TernCore` and `TernSDK`, depends on this checkout by path, with the variable unset and on a derived-data folder of its own, and prints the first error of a build that fails. `mise run consumer-check` runs it with Xcode 26.6 and then with Xcode 27.2, and CI's two macOS legs of `test` run it with theirs.

## What the tests do not cover

No fixture holds a real program's chunked message: the elements recordings are sent with an `apc` that fits every frame in one string, so chunking is tested only by `FramingTests`, with streams the tests build.

## CI

`.github/workflows/ci.yml` runs on GitHub's runners, on every push to `main` and every pull request.

| Job                | What it runs                                                                                                                                                                                                                 |
| ------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `lint`             | `mise run quality:lint`, then `mise run oracles` (the pinned Stencil SDKs fetched from GitHub on every run), on macOS with Xcode 26.6                                                                                        |
| `test`             | `scripts/check-warnings-gate.py`, then `swift test`: macOS with Xcode 26.6 and 27.2, Ubuntu 24.04 with Swift 6.3.3, the newest Ubuntu with Swift 6.4.3, Windows with Swift 6.3.3; on macOS, then `scripts/consumer-check.sh` |
| `static Linux SDK` | `scripts/build-static-linux.sh`: `TernWire`, `TernCore` and `TernSDK` for x86_64 and aarch64 musl, no test                                                                                                                   |
| `WebAssembly`      | `scripts/build-wasm.sh`: `TernWire` and `TernCore` for WASI and for Embedded Swift, then `scripts/embedded-client` linked, no test                                                                                           |
| `iOS`              | `scripts/build-ios.sh`: `TernWire` and `TernCore` for an iOS device and the iOS Simulator, on macOS with Xcode 26.6, then `scripts/test-ios.sh`: their tests on an iOS Simulator                                             |

`scripts/config/swift-sdks.json` pins each SDK's bundle, URL and checksum. A Static Linux SDK or a WebAssembly SDK works only with the swift.org toolchain of the same version, never with Xcode's compiler.

`scripts/build-wasm.sh` builds both modules with the WebAssembly SDK, then with the embedded SDK of the same bundle (its id is the bundle's with `-embedded` after it), then `scripts/embedded-client` for the embedded SDK in release. A library build links nothing, and Embedded Swift compiles generic code in the program that uses it, so only a program shows what must be linked: the client parses JSON, reads a message, reconciles a view and runs a `ProgramSession` through its `hello`, and links `swiftUnicodeDataTables`, without which `String`'s comparison and hashing leave symbols undefined. The client is a package of its own, outside the root package, and is never run. Embedded Swift takes no key path, so `TernWire` and `TernCore` pass none, which `ImportBoundaryTests` holds on every platform.

`scripts/build-ios.sh` builds with `swift build --triple arm64-apple-ios26.0` (and `arm64-apple-ios26.0-simulator`) against the SDK that `xcrun` names, in a scratch folder for each, so it needs no signing identity and no simulator runtime. The macOS 26 runner image holds the iOS 26.5 SDKs and Simulator SDKs of Xcode 26.6 ([the image's software list](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md)). `mise run build-ios` runs the script on a Mac and does nothing elsewhere, so `mise run check` still passes in the Linux guest. `Examples/core-example` builds for iOS as a program that only says it needs a POSIX terminal: it starts `stty` through `Process`, which iOS lacks.

`scripts/test-ios.sh` deletes the ignored `Package.resolved` and resolves again with its Xcode, since Xcode 27 and Xcode 26.6 pin different packages and `xcodebuild` stops on a file the other one wrote, then builds the test bundles with `xcodebuild build-for-testing`, creates a simulator with `xcrun simctl` on the newest iOS runtime that is not newer than the Xcode's Simulator SDK and not older than the iOS 26 the manifest declares (iOS 26.5 here and on the runner), boots it with no window, runs `TernWireTests` and `TernCoreTests` on it, and deletes it however the run ends. It runs each bundle with Xcode's `xctest` agent through `xcrun simctl spawn`, not with `xcodebuild test`: for a package's test bundle, which has no host app, `xcodebuild test` starts `xctest` stopped, waits for Instruments' service hub (`DTServiceHub`) to connect, logs that it "failed to bless service hub", and hangs until killed, on Xcode 26.6 with iOS 26.5 and on Xcode 27.2 with iOS 27.2. The agent reads the Swift Testing suites alike, and the simulator shares the Mac's file system, so the tests that read the vectors and the sources find them. It takes about 75 seconds on a Mac with a warm build, 45 of them for the wire's tests, and 15 to boot, so `mise run check` does not run it and CI's `iOS` job does. Three tests, which use exit tests, are left out of the iOS build by `#if !os(iOS)`: 421 of the 424 tests run there.

When the build fails, `scripts/test-ios.sh` prints each error under the task that failed, the target and file or the module it built, then xcodebuild's list of the commands that failed, which names their targets, leaving out the `Copy …` tasks that fail only because what they copy was not built; the whole log stays in `.build/test-ios/build.log`. Xcode's builds use explicit modules, and with them Swift 6.3 sometimes gives a target that has `SafeInteropWrappers` its own command for building Swift Testing from its interface, which fails ("experimental late parsing of attributes was enabled in precompiled file"), and sometimes the command the other targets got, which builds; which one depends on the build's order, so such a target fails the build at random. The manifest gives the feature only to the systems that build `CTernTty`, and none of them is iOS. On macOS `TernSDKTests` has it, so an Xcode 26 build of the package's tests for macOS (opening `Package.swift` in Xcode and running the tests) fails the same way most of the time on a cold build. Nothing in the repository builds that way: run the tests with `mise run test`. An app's own targets that import Swift Testing are not affected by `TernSDK` having the feature, but on Swift 6.3 an app must not turn it on in its own targets that import Swift Testing or XCTest.

The jobs that use Swift 6.3.3 on Linux name `ubuntu-24.04`: the build of it that `SwiftyLab/setup-swift` installs is swift.org's for Ubuntu 24.04, and it does not start on Ubuntu 26.04, which has no `libxml2.so.2`. The jobs that use Swift 6.4.3 run on `ubuntu-latest`. Each leg of `test` reports on its own, so one system's failure never cancels another's run.

## Time limits

A suite's `.timeLimit` counts a test's wait behind the other tests as well as its own run, so on a runner with 3 cores a debug build can pass it while no test is slow. The whole `TernWireTests` run took 78 to 80 seconds there once, against a limit of one minute on most suites. The tests that feed a message of 32 MiB (the size-cap lines of `InputItemsVectorTests`, `FramingTests`' oversized chunked message, the exact-cap and stray-`ESC` tests of `TerminalStreamDecoderTests`) cost most, since a debug build reads a byte in about 7 nanoseconds and copies one in about 12; `InputItemsVectorTests` has the longest limit, five minutes. A test that builds its input with `map` or `flatMap` over a range, or compares it inside `#expect`, costs several times what a `while` loop, an `append(contentsOf:)` and a comparison made first cost, so a test builds and compares that way. `mise run test -- --no-parallel --filter TernWireTests` prints each test's time; a serial run takes about 31 seconds on the Mac, with every test, case and limit as before.

## What has been proved

| Platform | Locally                                                                                                                                          | In CI                                                                                                                          |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------ |
| macOS    | The tests pass with Swift 6.3.3 and with Swift 6.4.2, and a package that depends on this one builds with `xcodebuild` in Xcode 26.6 and 27.2     | The tests pass with Xcode 26.6 (Swift 6.3.3) and with Xcode 27.2 (Swift 6.4.2)                                                 |
| Linux    | In the Lima guest (aarch64), the tests pass with Swift 6.3.3 and with Swift 6.4.3, and the static Linux SDK build and the WebAssembly build pass | On x86-64, the tests pass with Swift 6.3.3 and with Swift 6.4.3, and the static Linux SDK build and the WebAssembly build pass |
| Windows  | In the UTM guest (ARM64), the tests pass with Swift 6.3.3                                                                                        | On x86-64, the tests pass with Swift 6.3.3                                                                                     |
| iOS      | `TernWire` and `TernCore` build for an iOS device and for the iOS Simulator, and 421 tests pass on an iOS 26.5 Simulator, with Xcode 26.6        | The `iOS` job builds them and runs the tests the same way                                                                      |

## What nothing proves

- iOS: three tests do not run there. They use exit tests (`#expect(processExitsWith:)` in `JSONValueTests`, `ReconcilerDepthTests` and `ProgramSessionDepthTests`), which iOS does not offer, so `#if !os(iOS)` leaves them out. A physical device runs no test.
- The static Linux SDK and WebAssembly builds run no test: they prove that `TernWire` and `TernCore` compile, and for Embedded Swift that a program using them links. Nothing runs the linked program, and no Embedded target but WebAssembly is built.
- Swift 6.4 on Windows: the guest and the runner both use the floor's Swift 6.3.3.
