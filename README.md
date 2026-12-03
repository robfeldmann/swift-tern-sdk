# swift-tern-sdk

A Swift package for the program's half of the Tern Surface Protocol (TSP), the protocol that lets a program describe its interface to a terminal as data, so a terminal can draw it natively.

This package is unofficial and unfinished, and it is not affiliated with Stencil, who make Tern and the protocol. Stencil's own SDKs are the reference for what a program's half does; the protocol's reference is <https://docs.stencil.so/tern/protocol/>.

## Modules

Only one module exists today.

| Module     | What it is                                                                                                                          |
| ---------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `TernWire` | The wire both halves of the protocol share: messages, nodes, frame operations and events, and the framing that carries them on a pty |

The protocol's version is TSP, and the wire's types keep its name (`TSPProtocol` among them). `TernWire` imports nothing, and has its own JSON reader and writer.

Two more modules are planned and do not exist yet: `TernCore`, a reconciler and a program's session as a value, and `TernSDK`, what a program's author imports.

## Requirements

Swift 6.3 or later, in Swift 6 language mode, on macOS 26 or iOS 26 or later, and on Linux and Windows. The package is built for the static Linux SDK and for WebAssembly, and CI is written to build all of these ([the toolchains and CI guide](docs/guides/toolchains-and-ci.md) says which it has proved).

## Development

Tools come from [mise](https://mise.jdx.dev): `mise install`, then `mise run quality:format` and `mise run check`. `AGENTS.md` says what lives where.

## License

MIT, in `LICENSE`. The test fixtures under `Tests/TernWireTests/Fixtures/` carry their own notices (`THIRD_PARTY_NOTICES.md`).
