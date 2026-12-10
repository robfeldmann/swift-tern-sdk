# swift-tern-sdk

A Swift package for the program's half of the Tern Surface Protocol (TSP), the protocol that lets a program describe its interface to a terminal as data, so a terminal can draw it natively.

> [!IMPORTANT]
> This package is unofficial and unfinished, and it is not affiliated with Stencil, who make Tern and the protocol.
>
> Tern and Stencil are names of Stencil Labs, Inc., used here only to say what this package works with; no logo of theirs appears here, and Stencil has not reviewed or endorsed this package. The pictures here show Tern's rendering of the programs, cropped to what each program draws, with none of Tern's own interface around it.

Stencil's own SDKs are the reference for what a program's half does; the protocol's reference is <https://docs.stencil.so/tern/protocol/>.

A program describes a page of elements, the protocol's kinds such as cards, tables and forms, and Tern draws it; where the terminal is not Tern, the same page is written as plain text. This program shows a finished deploy as a card that stays in the scrollback:

<!-- snippet: Snippets/landing-page.swift#program -->
```swift
import TernSDK

try await show(
  Card("Deploy") {
    KV([KVItem("service", "api"), KVItem("region", "eu-west-1")])
  }
  .status(.done))
```

In Tern, it draws:

![The Deploy card Tern draws: a Done badge, and the pairs service api and region eu-west-1 (light appearance)](Sources/TernSDK/TernSDK.docc/Resources/landing@2x.png#gh-light-mode-only)![The Deploy card Tern draws: a Done badge, and the pairs service api and region eu-west-1 (dark appearance)](Sources/TernSDK/TernSDK.docc/Resources/landing~dark@2x.png#gh-dark-mode-only)

In a terminal that is not Tern, it prints:

```text
Deploy (done)
  service  api
  region   eu-west-1
```

[Getting started](Sources/TernSDK/TernSDK.docc/GettingStarted.md) goes on from there: ask a question and read the answer, then run a session that draws a page and handles what the user does. [The documentation](https://robfeldmann.com/swift-tern-sdk/documentation/) holds that article and every public symbol of `TernWire`, `TernCore` and `TernSDK`, as `main` has them; `mise run docs` builds it.

## Modules

Three modules exist, and `TernSDK` is what a program's author imports: it re-exports the other two, so `import TernSDK` alone names the wire's types (`HelloQuery`, `Blob`) and the session's (`SessionConfiguration`, `SurfaceOptions`) that its calls take.

| Module     | What it is                                                                                                                                                      |
| ---------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `TernWire` | The wire both halves of the protocol share: messages, nodes, frame operations and events, and the framing that carries them on a pty, written and read both ways |
| `TernCore` | The reconciler, and a program's session as a value: a view becomes frame operations, and the session plays the program's side of the protocol toward a terminal |
| `TernSDK`  | What a program's author writes: `show` for a page shown once, `ask` for a question, and a `Session` that renders a `Page` of elements on a surface and hands back the user's actions and keys, or runs the closures its handlers were given; the elements are the kinds of the protocol's reference, one group of types for each page, with their modifiers, spans and handlers |

## A framework on `TernWire` and `TernCore`

A terminal UI framework that adds Tern as a backend starts from `Reconciler` and `ProgramSession` in `TernCore`, which turn each view into a frame's operations and play the program's side of a session, and from `TernWire`: `ProgramMessageEncoder` gives the bytes of a message to write, `TerminalStreamDecoder` splits the terminal's messages out of the bytes read, and `Blob.id` is a blob's id. None of them reads or writes: the framework does that on its own pty. [`Examples/core-example`](Examples/core-example) is a runnable counter on those two modules alone, with its own view tree, raw mode and key reader. `TernCore` names no type `View`, `Node` or `Surface`, so its names do not collide with a framework's own; `TernWire` has a `Node`, the wire's, which a framework with a `Node` of its own writes as `TernWire.Node`. `TernWire` imports nothing but CryptoKit on Apple's platforms, which hashes a blob for its id; elsewhere a Swift implementation of SHA-256 does.

## Installation

The newest release is 0.5.1. Until 1.0, every minor release may break the API, so depend on one minor version at a time:

<!-- not compiled: a line of a client's `Package.swift` -->
```swift
.package(url: "https://github.com/robfeldmann/swift-tern-sdk", .upToNextMinor(from: "0.5.1")),
```

and, in a target's dependencies:

<!-- not compiled: a line of a client's `Package.swift` -->
```swift
.product(name: "TernWire", package: "swift-tern-sdk"),
```

`TernCore` is a product of the same release. `TernSDK` is in no release yet: until one holds it, a package that wants it depends on the `main` branch, whose API may change from one commit to the next:

<!-- not compiled: a line of a client's `Package.swift` -->
```swift
.package(url: "https://github.com/robfeldmann/swift-tern-sdk", branch: "main"),
```

<!-- not compiled: a line of a client's `Package.swift` -->
```swift
.product(name: "TernSDK", package: "swift-tern-sdk"),
```

[MIGRATING.md](MIGRATING.md) says what to change when a release deprecates, removes or breaks an API.

## Examples

Each example is an executable target of this package, and `swift run <name>` in the package's folder starts it. Where the terminal is not Tern, each one does what the last column says.

| Example | What it shows in Tern | Where the terminal is not Tern |
| --- | --- | --- |
| `ask` | `ask` given a form of `el` tags and a stylesheet, which asks for a size and prints the one picked | Asks the question on standard input |
| `chat` | A `Session<Never>` on an inline surface of `Md` cards, an `Editor` and a `Status` strip, with a draft edited from the keys it reads | Reads lines on standard input behind a `>` prompt |
| `core-example` | A counter on `TernWire` and `TernCore` alone, as a terminal UI framework that adds Tern as a backend would build it: its own view tree, raw mode and `ProgramSession` | Goes on in plain text, reading keys with a key reader of its own; it needs a POSIX terminal, and elsewhere only says so |
| `dashboard` | A `Session<Action>` on a screen surface of `Tabs`, `Stats`, a `Table` with a row menu and a `KV`, rendered from a timer and from its read loop | Prints the page once as plain text |
| `progress` | A flow surface of a `Card` holding a `Spinner`, an `Elapsed`, an `Ansi` log and a `ProgressView`, one step every 450 ms | Prints each step and a bar as plain text |
| `table` | The working folder as a `Table` given to `show` | Prints the table as plain text |
| `tty-example` | A counter on `TernSDK` alone: a `Page` of a text and two buttons, `Session.connect`, and a loop over the clicks and keys it reads | Prints the counter as plain text |

`mise run test-scripts` plays `core-example` and `tty-example` against a scripted terminal on a pseudo-terminal, and runs the other five on their plain path against the text each must print.

### What Tern draws

The pictures are made by `mise run docs-pictures` from the examples as they are built, with the clock and the seed the examples' checks pin.

`ask`, its form before an answer:

![The form of the ask example drawn by Tern: the question Which size?, three radio buttons named Small, Medium and Large, and a Create button (light appearance)](Sources/TernSDK/TernSDK.docc/Resources/ask@2x.png#gh-light-mode-only)![The form of the ask example drawn by Tern: the question Which size?, three radio buttons named Small, Medium and Large, and a Create button (dark appearance)](Sources/TernSDK/TernSDK.docc/Resources/ask~dark@2x.png#gh-dark-mode-only)

`chat`, after a message and its reply:

![The chat example drawn by Tern: three message cards, the greeting, the message deploy went fine and the reply, then an editor and a status strip (light appearance)](Sources/TernSDK/TernSDK.docc/Resources/chat@2x.png#gh-light-mode-only)![The chat example drawn by Tern: three message cards, the greeting, the message deploy went fine and the reply, then an editor and a status strip (dark appearance)](Sources/TernSDK/TernSDK.docc/Resources/chat~dark@2x.png#gh-dark-mode-only)

`dashboard`, as it first draws its screen:

![The dashboard example drawn by Tern: a heading with an open incidents badge and a Refresh button, four stats, three tabs, a table of five services with their health badges, beside the card of the api-gateway service, and a line of keys (light appearance)](Sources/TernSDK/TernSDK.docc/Resources/dashboard@2x.png#gh-light-mode-only)![The dashboard example drawn by Tern: a heading with an open incidents badge and a Refresh button, four stats, three tabs, a table of five services with their health badges, beside the card of the api-gateway service, and a line of keys (dark appearance)](Sources/TernSDK/TernSDK.docc/Resources/dashboard~dark@2x.png#gh-dark-mode-only)

`progress`, its card when the build has finished:

![The progress example drawn by Tern: a card Building tern-sdk with a Done badge, six finished steps with their times and a full bar reading 6/6 (light appearance)](Sources/TernSDK/TernSDK.docc/Resources/progress@2x.png#gh-light-mode-only)![The progress example drawn by Tern: a card Building tern-sdk with a Done badge, six finished steps with their times and a full bar reading 6/6 (dark appearance)](Sources/TernSDK/TernSDK.docc/Resources/progress~dark@2x.png#gh-dark-mode-only)

`table`, the listing of a folder:

![The table example drawn by Tern: a table of names and sizes, with two folders, docs and src, and three files (light appearance)](Sources/TernSDK/TernSDK.docc/Resources/table@2x.png#gh-light-mode-only)![The table example drawn by Tern: a table of names and sizes, with two folders, docs and src, and three files (dark appearance)](Sources/TernSDK/TernSDK.docc/Resources/table~dark@2x.png#gh-dark-mode-only)

`tty-example`, its counter after one `+`:

![The tty-example drawn by Tern: the text count 1 and two buttons, +1 and Quit (light appearance)](Sources/TernSDK/TernSDK.docc/Resources/tty-example@2x.png#gh-light-mode-only)![The tty-example drawn by Tern: the text count 1 and two buttons, +1 and Quit (dark appearance)](Sources/TernSDK/TernSDK.docc/Resources/tty-example~dark@2x.png#gh-dark-mode-only)

## Requirements

Swift 6.3 or later, in Swift 6 language mode. The package declares macOS 26 and iOS 26 as its minimum platforms.

What has been proved, and what has not ([the toolchains and CI guide](docs/guides/toolchains-and-ci.md) has the detail):

- The tests pass on macOS with Swift 6.3.3 and 6.4.2, on Linux with Swift 6.3.3 and 6.4.3, and on Windows with Swift 6.3.3, in CI on every push and in virtual machines on a Mac.
- `TernWire` and `TernCore` build for the static Linux SDK and for WebAssembly (WASI), in CI, with no test run there.
- `TernWire` and `TernCore` build for Embedded Swift on WebAssembly, the one Embedded target tried, and a small program that uses both links there, in CI, with no test run and nothing promised beyond that build. An Embedded Swift program that uses them links `swiftUnicodeDataTables`, as `scripts/embedded-client` does: `String`'s comparison and hashing need its Unicode data.
- `TernWire`, `TernCore` and `TernSDK` build for an iOS device and for the iOS Simulator, and their tests run on an iOS Simulator (`mise run test-ios`, and CI's `iOS` job), except three that use exit tests, which iOS does not offer, and run on macOS and Linux, and those of the tty, `connect(_:)`, `show` and `ask` over a scripted terminal, which run on the three systems that start a program in a terminal. On iOS `connect(_:)` and `connect(app:)` give nil, `ask` gives `.unsupported` and `show` writes plain text; `connect(_:terminal:)` gives a session there as it does everywhere, and its tests run on the Simulator too. `Examples/core-example`, which starts `stty` through `Process`, builds for iOS as a program that only says it needs a POSIX terminal.
- `ProgramSession`, `ProgramStreamDecoder`, `Reconciler` and `TerminalStreamDecoder`, which cannot be copied, are `Equatable` only with Swift 6.4 or later, since Swift 6.3 has no such conformance for a noncopyable type.

## Development

Tools come from [mise](https://mise.jdx.dev): `mise install`, then `mise run quality:format` and `mise run check`. `AGENTS.md` says what lives where.

## License

MIT, in `LICENSE`. The test data and oracles that come from other projects, under `Tests/TernWireTests/Fixtures/`, `Tests/Vectors/` and `Oracles/`, carry their notices in `THIRD_PARTY_NOTICES.md`.
