# swift-tern-sdk

A Swift package for the program's half of the Tern Surface Protocol (TSP), the protocol that lets a program describe its interface to a terminal as data, so a terminal can draw it natively.

> [!IMPORTANT]
> This package is unofficial and unfinished, and it is not affiliated with Stencil, who make Tern and the protocol.
>
> Tern and Stencil are names of Stencil Labs, Inc., used here only to say what this package works with; no logo of theirs appears here, and Stencil has not reviewed or endorsed this package.

Stencil's own SDKs are the reference for what a program's half does; the protocol's reference is <https://docs.stencil.so/tern/protocol/>.

## Modules

Three modules exist, and `TernSDK` is what a program's author imports: it re-exports the other two, so `import TernSDK` alone names the wire's types (`HelloQuery`, `Blob`) and the session's (`SessionConfiguration`, `SurfaceOptions`) that its calls take.

| Module     | What it is                                                                                                                                                      |
| ---------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `TernWire` | The wire both halves of the protocol share: messages, nodes, frame operations and events, and the framing that carries them on a pty, written and read both ways |
| `TernCore` | The reconciler, and a program's session as a value: a view becomes frame operations, and the session plays the program's side of the protocol toward a terminal |
| `TernSDK`  | What a program's author writes to describe an interface: `Element` and the kinds of the protocol's reference, one group of types for each page, with their modifiers, spans and handlers, and `Page` and `PageSession` to render a page on a surface and read what a terminal sends back |

The protocol's version is TSP, and the wire's types keep its name (`TSPProtocol` among them). `TernWire` imports nothing, except CryptoKit on Apple's platforms, which hashes a blob for its id (elsewhere a Swift implementation of SHA-256 does), and has its own JSON reader and writer. Beside the kinds of the protocol's reference, it reads the props of a few roles that [omp](https://github.com/can1357/oh-my-pi), Stencil's coding agent, sends to Tern and the reference does not describe (`omp.tray`, `omp.tape` and their like).

For a program, the wire writes and reads its side of a pty: `ProgramMessageEncoder` gives a message as the strings to write, chunked under the terminal's limit; `TerminalStreamDecoder` splits what the terminal writes back into its messages, the answers to a device attributes query and the bytes between, such as keys; and `Blob.id` is the id a terminal knows a blob by. It keeps no session: no handshake, no credits and no surfaces.

`TernCore` imports nothing but `TernWire`. A `Reconciler`, one per surface, takes each view as `SurfaceRegions` (the `main`, `dock` and `layer` trees of the wire's nodes, whose ids it does not read), derives every node's id as Stencil's Rust SDK does, and returns the `FrameOperation`s of the surface's next frame; a view in which two siblings derive one id, or a node is deeper than a surface may hold (64 levels, a region's root the second), is refused with a `ReconciliationError`, and the last view stays. A framework with its own view tree turns it into the wire's nodes and calls this; `TernCore` names no type `View`, `Node` or `Surface` (the session's `SurfaceID` is nested in `ProgramSession`; its other types are `ProgramSession…`, `RoutedEvent`, `BlobsAnswer` and `TerminalCapabilities`), so it imports beside one without a clash. A node the next view shares with the last, the same children array unchanged, is kept as built, so an unchanged subtree costs nothing.

`ProgramSession`, beside the reconciler in `TernCore`, plays a program toward one terminal and does no input or output: it is a noncopyable value that reads no clock and no environment, so everything it does is a return value and everything its owner does arrives as the next call. Its owner gives it the bytes it read from the terminal (`read(_:)`), a wait that ran out (`timeOut(_:)`), a write the terminal refused (`writeRefused(_:)`) and the program's calls (`openSurface`, `render`, `offer`, `askForBlobs`, `close` and the rest). Each call returns a `ProgramSessionResponse`: the writes to put on the terminal in order, the waits to start by reason and duration (the owner times them), and the inputs to handle in order (bytes that are not the protocol's, events routed to the surface and node they name, capability changes, the handshake's result and a `blobs` answer).

A session starts one of three ways. `Probe.withDeviceAttributes` sends the `hello` query with a DA1 query and waits for the reply, and a DA1 answer read first ends the session as not Tern. `Probe.alone` sends the query alone for an owner that asks DA1 itself, and the owner tells the session when that answer comes (`deviceAttributesAnswered()`). `Start.assuming` lets the program open surfaces at once on capabilities its owner assumes and replaces them when the reply comes; if the session then ends as not Tern, it closes each open surface with `x` and `keep: false` and drops a frame held for credit, and the program paints with its own renderer. A frame waits for the credits the terminal grants and a view that changes nothing sends nothing, so renders made while a surface has no credit go out as one frame when an acknowledgement returns credit. A `blobs` query waits two seconds for its reply, and a reply that comes after its query's wait ran out is dropped.

The session leaves to its owner the tty and its modes (raw mode, bracketed paste and the keyboard protocol, written around the session's own writes), tmux, the environment that decides whether a terminal could be Tern, keys, timers, and recording a session; the bytes it does not understand come back as inputs unchanged for the owner's own key parser.

```swift
import TernCore
import TernWire

var session = ProgramSession(.init(hello: HelloQuery(versions: [1], app: "demo")))
var writes = session.start().bytes  // The query and DA1: write them to the terminal.

// The terminal answers with a `hello` reply, here as the bytes it wrote.
let reply = Array(
  #"\#u{1B}_tsp;r;{"r":"hello","v":1,"term":"tern","kinds":["col","text"],"credits":2}\#u{1B}\"#.utf8)
var response = session.read(reply)  // `inputs` holds `.handshake(.answered)`.

let (surface, opened) = try session.openSurface(.init(id: "main"))
writes = opened.bytes
let view = SurfaceRegions(main: Node(id: "greeting", kind: .text, props: ["text": "Hello"]))
response = try session.render(view, on: surface)
writes = response.bytes  // The frame that draws the view.

// Later, the terminal writes an event.
let event = Array(#"\#u{1B}_tsp;e;{"ev":"select","sf":"main","id":"greeting","item":1}\#u{1B}\"#.utf8)
for case .event(let routed) in session.read(event).inputs {
  print(routed.surface as Any, routed.node as Any, routed.event)
}
_ = session.close()
```

`TernSDK` imports `TernCore` and `TernWire`; a kind's types and the rules a new one follows are in `docs/guides/adding-a-kind.md`.

`Examples/core-example/` is a counter that uses `TernWire` and `TernCore` alone, the two modules a terminal UI framework that adds Tern as a backend builds on: the program has its own view tree, which one function turns into the wire's nodes, owns its terminal's raw mode, standard input and output, and keeps the one `ProgramSession` in an actor that writes every response's writes, handles its inputs in order and times its waits. It asks DA1 itself after the `hello` query (`Probe.alone`). In a terminal that is not Tern it does what such a framework does there: it closes the session, which hands out the bytes it held, and goes on in plain text, reading standard input itself with a key reader of its own (`+` and `-` change the count, `q`, Control-C and Control-D quit) and drawing the count as one line it rewrites in place. `swift run core-example` starts it. In Tern it draws the count over `+1`, `-1` and Quit buttons, counts by clicks and ends on Quit or on the same quit keys. `mise run test-scripts` plays it against a scripted terminal on a pseudo-terminal. It needs a POSIX terminal, and elsewhere it only says so. It does not restore the terminal when a signal ends it.

`Examples/tty-example/` is the same counter on `TernSDK`, written as a program's author writes one, with `import TernSDK` alone: a `Page` of a text and two buttons, `Session.connect` and the surface it opens in Tern, a loop over the clicks and keys it reads (`+1`, then Quit, `q`, Control-C or Control-D), and the plain counter anywhere else. `swift run tty-example` starts it; `mise run test-scripts` plays it against a scripted terminal on a pseudo-terminal.

## Installation

The newest release is 0.4.2. Until 1.0, every minor release may break the API, so depend on one minor version at a time:

```swift
.package(url: "https://github.com/robfeldmann/swift-tern-sdk", .upToNextMinor(from: "0.4.2")),
```

and, in a target's dependencies:

```swift
.product(name: "TernWire", package: "swift-tern-sdk"),
```

[MIGRATING.md](MIGRATING.md) says what to change when a release deprecates, removes or breaks an API.

## Requirements

Swift 6.3 or later, in Swift 6 language mode. The package declares macOS 26 and iOS 26 as its minimum platforms.

What has been proved, and what has not ([the toolchains and CI guide](docs/guides/toolchains-and-ci.md) has the detail):

- The tests pass on macOS with Swift 6.3.3 and 6.4.2, on Linux with Swift 6.3.3 and 6.4.3, and on Windows with Swift 6.3.3, in CI on every push and in virtual machines on a Mac.
- `TernWire` and `TernCore` build for the static Linux SDK and for WebAssembly (WASI), in CI, with no test run there.
- `TernWire` and `TernCore` build for Embedded Swift on WebAssembly, the one Embedded target tried, and a small program that uses both links there, in CI, with no test run and nothing promised beyond that build. An Embedded Swift program that uses them links `swiftUnicodeDataTables`, as `scripts/embedded-client` does: `String`'s comparison and hashing need its Unicode data.
- `TernWire`, `TernCore` and `TernSDK` build for an iOS device and for the iOS Simulator, and their tests run on an iOS Simulator (`mise run test-ios`, and CI's `iOS` job), except three that use exit tests, which iOS does not offer, and run on macOS and Linux, and those of the tty, `connect(_:)`, `show` and `ask` over a scripted terminal, which run on the three systems that start a program in a terminal. On iOS `connect(_:)` and `connect(app:)` give nil, `ask` gives `.unsupported` and `show` writes plain text; `connect(_:terminal:clock:)` gives a session there as it does everywhere, and its tests run on the Simulator too. `Examples/core-example`, which starts `stty` through `Process`, builds for iOS as a program that only says it needs a POSIX terminal.
- `ProgramSession`, `ProgramStreamDecoder`, `Reconciler` and `TerminalStreamDecoder`, which cannot be copied, are `Equatable` only with Swift 6.4 or later, since Swift 6.3 has no such conformance for a noncopyable type.

## Development

Tools come from [mise](https://mise.jdx.dev): `mise install`, then `mise run quality:format` and `mise run check`. `AGENTS.md` says what lives where.

## License

MIT, in `LICENSE`. The test data and oracles that come from other projects, under `Tests/TernWireTests/Fixtures/`, `Tests/Vectors/` and `Oracles/`, carry their notices in `THIRD_PARTY_NOTICES.md`.
