---
type: guide
description: The Swift versions the package is built and tested with, the gate's two test runs, and what each CI job does
---

# Toolchains and CI

The package's floor is Swift 6.3, and it is tested with Swift 6.4 as well.

## On this machine

| Task                      | Toolchain                           | Build folder        |
| ------------------------- | ----------------------------------- | ------------------- |
| `mise run test`           | Xcode 26.6, Swift 6.3.3 (the floor) | `.build/`           |
| `mise run test-swift-6.4` | Xcode 27.2, Swift 6.4               | `.build/swift-6.4/` |
| `mise run check`          | the oracles, both, then every check | both                |

`mise.toml`'s `DEVELOPER_DIR` selects Xcode 26.6 for every task, and `test-swift-6.4` looks for the installed Xcode whose `swift --version` says 6.4 and uses it for its own run. Each test run prints its compiler and stops unless it is the one it is named for, so a Mac whose `DEVELOPER_DIR` falls back to a single Xcode 27 fails the floor run instead of passing it with Swift 6.4; on Linux the `swift` first on `PATH` must be the right one. The two runs keep separate build folders, so neither rebuilds the other's modules.

## What a Swift 6.3 manifest accepts

`Package.swift` is at tools version 6.3. It takes `.strictMemorySafety()`, `.treatAllWarnings(as: .error)` and the five upcoming features the package enables (`ExistentialAny`, `InferIsolatedConformances`, `InternalImportsByDefault`, `MemberImportVisibility` and `NonisolatedNonsendingByDefault`).

A noncopyable type cannot conform to `Equatable` before Swift 6.4, so `ProgramStreamDecoder`'s conformance sits behind `#if compiler(>=6.4)`.

## What the tests do not cover

No fixture holds a real program's chunked message: the elements recordings are sent with an `apc` that fits every frame in one string, so chunking is tested only by `FramingTests`, with streams the tests build.

## CI

`.github/workflows/ci.yml` runs on GitHub's runners.

| Job                | What it runs                                                                                                                          |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------- |
| `lint`             | `mise run quality:lint`, then `mise run oracles` (the pinned Stencil SDKs fetched from GitHub on every run), on macOS with Xcode 26.6 |
| `test`             | `swift test`: macOS with Xcode 26.6 and 27.2, Ubuntu with Swift 6.3.3 and 6.4.3, Windows with Swift 6.3.3                             |
| `static Linux SDK` | `scripts/build-static-linux.sh`: `TernWire` for x86_64 and aarch64 musl, no test                                                      |
| `WebAssembly`      | `scripts/build-wasm.sh`: `TernWire` for WASI, no test                                                                                 |

`scripts/config/swift-sdks.json` pins each SDK's bundle, URL and checksum. A Static Linux SDK or a WebAssembly SDK works only with the swift.org toolchain of the same version, never with Xcode's compiler.

## What has been proved

| Platform                | Proved                                                                                                          |
| ----------------------- | --------------------------------------------------------------------------------------------------------------- |
| macOS                   | The tests pass with Swift 6.3.3 and with Swift 6.4.2                                                            |
| Linux (the Lima guest)  | The tests pass with Swift 6.3.3 and with Swift 6.4.3; the static Linux SDK build and the WebAssembly build pass |
| Windows (the UTM guest) | The tests pass with Swift 6.3.3 on ARM64                                                                        |
| iOS                     | Nothing: no job builds for iOS, though the package declares iOS 26                                              |

## What the workflow has not proved

The workflow has never run on GitHub: the repository has no remote. These parts are unproven:

- The setup of Swift 6.4.3 on Ubuntu and of Swift 6.3.3 on Windows by `SwiftyLab/setup-swift`, and that its versions exist.
- The `xcode-27` leg: the runner-images repository's README for that image lists Xcode 27.2 as `/Applications/Xcode_27.2.app`, and GitHub calls the image generally available, but no run has used it.
- The Windows build and test run on a GitHub runner, which is x86-64: the Windows guest, which is ARM64, has passed it, a runner has not.
- The Linux (glibc) test run, the Static Linux SDK build and the WebAssembly build on a GitHub runner: the Linux guest has passed each, a runner has not.
- The `oracles` step of the `lint` job: the fetch of the pinned Stencil SDKs on a runner, and Bun from `mise.toml` there.
