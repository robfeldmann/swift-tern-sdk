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

`.github/workflows/ci.yml` runs on GitHub's runners, on every push to `main` and every pull request.

| Job                | What it runs                                                                                                                              |
| ------------------ | ----------------------------------------------------------------------------------------------------------------------------------------- |
| `lint`             | `mise run quality:lint`, then `mise run oracles` (the pinned Stencil SDKs fetched from GitHub on every run), on macOS with Xcode 26.6     |
| `test`             | `swift test`: macOS with Xcode 26.6 and 27.2, Ubuntu 24.04 with Swift 6.3.3, the newest Ubuntu with Swift 6.4.3, Windows with Swift 6.3.3 |
| `static Linux SDK` | `scripts/build-static-linux.sh`: `TernWire` for x86_64 and aarch64 musl, no test                                                          |
| `WebAssembly`      | `scripts/build-wasm.sh`: `TernWire` for WASI, no test                                                                                     |

`scripts/config/swift-sdks.json` pins each SDK's bundle, URL and checksum. A Static Linux SDK or a WebAssembly SDK works only with the swift.org toolchain of the same version, never with Xcode's compiler.

The jobs that use Swift 6.3.3 on Linux name `ubuntu-24.04`: the build of it that `SwiftyLab/setup-swift` installs is swift.org's for Ubuntu 24.04, and it does not start on Ubuntu 26.04, which has no `libxml2.so.2`. The jobs that use Swift 6.4.3 run on `ubuntu-latest`. Each leg of `test` reports on its own, so one system's failure never cancels another's run.

## Time limits

A suite's `.timeLimit` counts a test's wait behind the other tests as well as its own run, so on a runner with 3 cores a debug build can pass it while no test is slow. The whole `TernWireTests` run took 78 to 80 seconds there once, against a limit of one minute on most suites. The tests that feed a message of 32 MiB (the size-cap lines of `InputItemsVectorTests`, `FramingTests`' oversized chunked message, the exact-cap and stray-`ESC` tests of `TerminalStreamDecoderTests`) cost most, since a debug build reads a byte in about 7 nanoseconds and copies one in about 12; `InputItemsVectorTests` has the longest limit, five minutes. A test that builds its input with `map` or `flatMap` over a range, or compares it inside `#expect`, costs several times what a `while` loop, an `append(contentsOf:)` and a comparison made first cost, so a test builds and compares that way. `mise run test -- --no-parallel --filter TernWireTests` prints each test's time; a serial run takes about 31 seconds on the Mac, with every test, case and limit as before.

## What has been proved

| Platform | Locally                                                                                                                                          | In CI                                                                                                                          |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------ |
| macOS    | The tests pass with Swift 6.3.3 and with Swift 6.4.2                                                                                             | The tests pass with Xcode 26.6 (Swift 6.3.3) and with Xcode 27.2 (Swift 6.4.2)                                                 |
| Linux    | In the Lima guest (aarch64), the tests pass with Swift 6.3.3 and with Swift 6.4.3, and the static Linux SDK build and the WebAssembly build pass | On x86-64, the tests pass with Swift 6.3.3 and with Swift 6.4.3, and the static Linux SDK build and the WebAssembly build pass |
| Windows  | In the UTM guest (ARM64), the tests pass with Swift 6.3.3                                                                                        | On x86-64, the tests pass with Swift 6.3.3                                                                                     |
| iOS      | Nothing                                                                                                                                          | Nothing: no job builds for iOS, though the package declares iOS 26                                                             |

## What nothing proves

- iOS: nothing builds the package for it.
- The static Linux SDK and WebAssembly builds run no test: they prove that `TernWire` compiles.
- Swift 6.4 on Windows: the guest and the runner both use the floor's Swift 6.3.3.
