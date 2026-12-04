# swift-tern-sdk

A Swift package for the program's half of the Tern Surface Protocol (TSP), the protocol that lets a program describe its interface to a terminal as data, so a terminal can draw it natively.

This package is unofficial and unfinished, and it is not affiliated with Stencil, who make Tern and the protocol. Stencil's own SDKs are the reference for what a program's half does; the protocol's reference is <https://docs.stencil.so/tern/protocol/>.

Tern and Stencil are names of Stencil Labs, Inc., used here only to say what this package works with; no logo of theirs appears here, and Stencil has not reviewed or endorsed this package.

## Modules

Two modules exist today.

| Module     | What it is                                                                                                                                                      |
| ---------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `TernWire` | The wire both halves of the protocol share: messages, nodes, frame operations and events, and the framing that carries them on a pty, written and read both ways |
| `TernCore` | The reconciler: a view of the wire's nodes becomes the frame operations that turn the last view into it, with ids derived from keys and places                  |

The protocol's version is TSP, and the wire's types keep its name (`TSPProtocol` among them). `TernWire` imports nothing, except CryptoKit on Apple's platforms, which hashes a blob for its id (elsewhere a Swift implementation of SHA-256 does), and has its own JSON reader and writer. Beside the kinds of the protocol's reference, it reads the props of a few roles that [omp](https://github.com/can1357/oh-my-pi), Stencil's coding agent, sends to Tern and the reference does not describe (`omp.tray`, `omp.tape` and their like).

For a program, the wire writes and reads its side of a pty: `ProgramMessageEncoder` gives a message as the strings to write, chunked under the terminal's limit; `TerminalStreamDecoder` splits what the terminal writes back into its messages, the answers to a device attributes query and the bytes between, such as keys; and `Blob.id` is the id a terminal knows a blob by. It keeps no session: no handshake, no credits and no surfaces.

`TernCore` imports nothing but `TernWire`. A `Reconciler`, one per surface, takes each view as `SurfaceRegions` (the `main`, `dock` and `layer` trees of the wire's nodes, whose ids it does not read), derives every node's id as Stencil's Rust SDK does, and returns the `FrameOperation`s of the surface's next frame; a view in which two siblings derive one id, or a node is deeper than a surface may hold (64 levels, a region's root the second), is refused with a `ReconciliationError`, and the last view stays. A framework with its own view tree turns it into the wire's nodes and calls this; `TernCore` names no type `View`, `Node` or `Surface`, so it imports beside one without a clash. A node the next view shares with the last, the same children array unchanged, is kept as built, so an unchanged subtree costs nothing.

Two more parts are planned and do not exist yet: a program's session as a value, in `TernCore`, and `TernSDK`, what a program's author imports.

## Installation

The newest release is 0.3.0. Until 1.0, every minor release may break the API, so depend on one minor version at a time:

```swift
.package(url: "https://github.com/robfeldmann/swift-tern-sdk", .upToNextMinor(from: "0.3.0")),
```

and, in a target's dependencies:

```swift
.product(name: "TernWire", package: "swift-tern-sdk"),
```

## Requirements

Swift 6.3 or later, in Swift 6 language mode. The package declares macOS 26 and iOS 26 as its minimum platforms.

What has been proved, and what has not ([the toolchains and CI guide](docs/guides/toolchains-and-ci.md) has the detail):

- The tests pass on macOS with Swift 6.3.3 and 6.4.2, on Linux with Swift 6.3.3 and 6.4.3, and on Windows with Swift 6.3.3, in CI on every push and in virtual machines on a Mac.
- `TernWire` and `TernCore` build for the static Linux SDK and for WebAssembly, in CI, with no test run there.
- Nothing builds the package for iOS.
- `ProgramStreamDecoder`, `TerminalStreamDecoder` and `Reconciler`, which cannot be copied, are `Equatable` only with Swift 6.4 or later, since Swift 6.3 has no such conformance for a noncopyable type.

## Development

Tools come from [mise](https://mise.jdx.dev): `mise install`, then `mise run quality:format` and `mise run check`. `AGENTS.md` says what lives where.

## License

MIT, in `LICENSE`. The test data and oracles that come from other projects, under `Tests/TernWireTests/Fixtures/`, `Tests/Vectors/` and `Oracles/`, carry their notices in `THIRD_PARTY_NOTICES.md`.
