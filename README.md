# swift-tern-sdk

A Swift package for the program's half of the Tern Surface Protocol (TSP), the protocol that lets a program describe its interface to a terminal as data, so a terminal can draw it natively.

This package is unofficial and unfinished, and it is not affiliated with Stencil, who make Tern and the protocol. Stencil's own SDKs are the reference for what a program's half does; the protocol's reference is <https://docs.stencil.so/tern/protocol/>.

Tern and Stencil are names of Stencil Labs, Inc., used here only to say what this package works with; no logo of theirs appears here, and Stencil has not reviewed or endorsed this package.

## Modules

Only one module exists today.

| Module     | What it is                                                                                                                          |
| ---------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `TernWire` | The wire both halves of the protocol share: messages, nodes, frame operations and events, and the framing that carries them on a pty |

The protocol's version is TSP, and the wire's types keep its name (`TSPProtocol` among them). `TernWire` imports nothing, and has its own JSON reader and writer.

Two more modules are planned and do not exist yet: `TernCore`, a reconciler and a program's session as a value, and `TernSDK`, what a program's author imports.

## Installation

No release is tagged yet; the first will be 0.1.0. Until 1.0, every minor release may break the API, so depend on one minor version at a time:

```swift
.package(url: "https://github.com/robfeldmann/swift-tern-sdk", .upToNextMinor(from: "0.1.0")),
```

and, in a target's dependencies:

```swift
.product(name: "TernWire", package: "swift-tern-sdk"),
```

## Requirements

Swift 6.3 or later, in Swift 6 language mode. The package declares macOS 26 and iOS 26 as its minimum platforms.

What has been proved, and what has not ([the toolchains and CI guide](docs/guides/toolchains-and-ci.md) has the detail):

- The tests pass on macOS with Swift 6.3.3 and 6.4.2, on Linux, in a virtual machine, with Swift 6.3.3 and 6.4.3, and on Windows (ARM64), in a virtual machine, with Swift 6.3.3.
- `TernWire` builds for the static Linux SDK and for WebAssembly, in the same Linux machine.
- No job builds the package for iOS.
- CI is written for macOS, Linux, Windows, the static Linux SDK and WebAssembly, and has never run.

## Development

Tools come from [mise](https://mise.jdx.dev): `mise install`, then `mise run quality:format` and `mise run check`. `AGENTS.md` says what lives where.

## License

MIT, in `LICENSE`. The test data and oracles that come from other projects, under `Tests/TernWireTests/Fixtures/`, `Tests/Vectors/` and `Oracles/`, carry their notices in `THIRD_PARTY_NOTICES.md`.
