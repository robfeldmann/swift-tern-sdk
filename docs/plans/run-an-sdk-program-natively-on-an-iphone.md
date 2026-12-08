---
type: plan
stage: active
created: 2026-12-07
order: 3
description: A spike that runs the dashboard example inside an iPhone app with no terminal, drawn by swift-tsp's native views, to learn what the SDK's session needs for a host with no tty before the tag, and the public entry it found missing.
---

# Run an SDK program natively on an iPhone

Goal: answer whether a program written on `TernSDK` can run inside an iPhone app with no terminal, its surface drawn by swift-tsp's SwiftUI views, the two halves joined in memory, and name each thing the SDK must change for that before its tag. It is done when the dashboard example, its sources unchanged, is on screen in an iOS Simulator, updates as its ticker runs, answers an event sent back from the views' side, and the Outcome lists what the spike had to reach around.

## Progress

- [x] 1 The dashboard joined to swift-tsp's terminal half in memory, with no view (2026-12-07: `swift run --scratch-path .build join-check` in the spike's folder exits 0 in about 6 seconds, run by the lead: a surface titled "Services" of 20 nodes, 3 nodes changed after the ticker, the refresh button's `busy` set by a click sent from the terminal's side and cleared 600 ms later, the run returned after `q`)
- [x] 2 The join drawn by swift-tsp's views in an iPhone app, in a simulator (2026-12-07: `scripts/run-ios.sh` in the spike's folder exited 0 on an iPhone 18 Pro under iOS 27.2 and deleted its simulator; the lead read `shots/01-first-frame.png` and `shots/03-after-event.png`: the dashboard's title, stats, tabs, table and detail card, then the Deploys tab after a `select` event sent through the closure given to `SurfaceView`, with other numbers after the ticker)
- [x] 3 The Outcome: what the SDK needs, checked by a reviewer against the sources (2026-12-07: the reviewer's ten findings, in the spike's `review/findings.md`, each a sentence that was wrong or said too much, are applied below; the central answer held)
- [x] 4 The public entry's design: its signature and what it gives back, picked by the owner (2026-12-07: the proposal is `design/public-connect.md` in the spike's folder, three shapes with its compiler claims built with Swift 6.3; the owner picked the optional session and the label `terminal:` in chat, and the defaulted `clock:` on a card in the Inbox thread "Big picture")
- [ ] 5 The public entry in `TernSDK`, with the spike's reach replaced by it

**Next:** slice 5 on the branch `session-over-terminal`, in two changes, each with one reviewer. The first, the handshake out of the gate, the entry `connect(_:terminal:clock:)` and its suite, is committed (`281bf74`) and passed the gate; its reviewer's findings are next. Then the second: the dashboard's tests, the iOS scripts and the spike's `RunOverBytes.swift` on the entry. Then the gate, and the milestone review in the Inbox before the branch merges.

## Approach

**Today.** `TernWire`, `TernCore` and the parts of `TernSDK` that do not reach the system build for iOS. The seam a session reads and writes through, `Terminal`, and its driver, `TerminalDriver`, are among them. `Session.connect` is the only public way to a `Session`: it reads the process's environment and its tty, and gives nil on iOS. The initializer that takes a driver over a terminal of the caller's own is internal, and the examples' tests reach it with `@testable import TernSDK`. The dashboard is an executable target whose page, model and loop are internal, and `ExampleSupport` is a target and not a product, so no other package can import either. In swift-tsp, `TerminalSession` (the terminal's half, a value that does no input or output) and `SurfaceView` (which draws a `SurfaceSnapshot` and hands back each `Event`) are public products, and `ProgramSessionJoinTests` already joins `TernCore`'s `ProgramSession` to `TerminalSession` by bytes alone.

**The spike.** A package of its own, outside both repositories, depends on both checkouts by path, with `SWIFT_TERN_SDK_PATH` set so that swift-tsp takes the same `TernWire`. One target compiles the dashboard's sources and `ExampleSupport`'s through symbolic links, so the example is unchanged, and makes its `Session` the way the example's tests do, over a `Terminal` that is two queues of bytes. A second target owns a `TerminalSession`, feeds it the program's bytes, sends its replies back, and draws its surfaces with `SurfaceView`. The two targets share bytes and nothing else, as a pty would. Each place the spike uses `@testable`, a symbolic link or a copy is a line of the Outcome.

**What it does not do.** It changes neither repository, proposes no public API (the Outcome lists candidates, and the choice is the owner's), runs on no device, and decides nothing about what the owner's own program is.

## Slices

1. **The join, with no view.** The spike's package; the dashboard and `ExampleSupport` compiled from links; a `Terminal` of two byte queues; a command-line check on macOS that joins it to `TerminalSession`, and prints the surface the terminal holds after the first frame, after a tick, and after an event sent from the terminal's side.
2. **The views, in a simulator.** A SwiftUI app for iOS over slice 1's join, built with XcodeGen and `xcodebuild`, run in a simulator the slice creates and deletes with `xcrun simctl`, with screenshots of the first frame, a later tick, and the page after an event the host sends through the closure `SurfaceView` calls.
3. **The Outcome.** Each change the SDK would need, with the place the spike reached around it, checked by one reviewer against the sources; the answer sent to the Inbox thread "Big picture".
4. **The public entry's design.** What a public `connect` over a caller's `Terminal` is called, what it takes, and what it gives back when the other side is not Tern, as options with the code a program writes for each; the owner picks, since it is public API and a name he will see.
5. **The public entry.** The handshake moved out of `Terminal/Connect.swift`'s gate, apart from the `tmux` probe and the recording; the entry on every system the package builds for, with its tests over `ScriptedTerminal`; the spike's `RunOverBytes.swift` on it with no `@testable`; on the plan's branch, through the gate and one reviewer, before the tag.

## Acceptance

- The dashboard's sources in the spike are links to `Examples/dashboard/` and `Examples/ExampleSupport/`, and `git status` in both repositories shows nothing from the spike.
- The command-line check prints a surface titled "Services" whose nodes change after a tick and after an event.
- A screenshot from an iOS Simulator shows the dashboard drawn by `SurfaceView`, with no fallback view.
- The Outcome names every internal declaration, target and gate the spike reached around.

## Decisions

- 2026-12-07 The owner chose "a goal now, starting with one spike" for his own Swift program running natively on his iPhone, on the card in the Inbox thread "Big picture". (owner)
- 2026-12-07 The spike draws the SDK's dashboard example, unchanged. The owner chose it in chat over a first screen of his plans read from a snapshot, and over the dashboard with a separate plan for a plans program. (owner)
- 2026-12-07 His two answers are taken as the approval of this outline, which adds no scope to what the card described. The alternative was to send the outline for approval first. (owner to weigh)
- 2026-12-07 The spike lives in `~/Developer/robfeldmann/swift-tern-sdk-spikes/program-on-iphone/`, a folder beside the repositories and no repository itself, as the Ompanion spikes do. The alternative was a branch in each repository. (owner to weigh)
- 2026-12-07 The spike reaches the internal initializer with `@testable import TernSDK` in a debug build and changes no SDK source, so that each reach is a finding and the SDK's main branch stays as it is. The alternative was a checkout of the SDK with the initializer made public. (owner to weigh)
- 2026-12-07 Leaning, not a decision: the owner's program could become a "task manager" over his IWE plans, on his phone and later as a Tessera TUI. It is settled before any plan for that program starts, and would meet swift-tsp's proposed plan "Keep track of work across the repositories".
- 2026-12-07 The owner chose to design and add a public way to a `Session` over a terminal of the program's own before the tag, in chat, over adding it after the tag in a plan of its own (the lead's recommendation) and over waiting until his own program needs it. (owner)
- 2026-12-07 The entry gives an optional session: `nil` when no Tern answers, with the terminal restored and dropped and no reason given. The owner chose it in chat over an enum that hands the reason and the terminal back, and over making `TerminalDriver` public with a public `Session.init(driver:)`. With it he took the promise stated for all three: the entry reads nothing of the process (no `TERN_TSP`, no `TERN_TSP_RECORD`, no `tmux`), so a program that uses it honours `TERN_TSP=0` only if it checks the variable itself. (owner)
- 2026-12-07 The entry is `Session.connect(_:terminal:)`. The owner chose the label `terminal:` in chat over `over:` and `on:`. (owner)
- 2026-12-07 The entry always turns on the modes `connect(_:)` turns on, and the recording `TERN_TSP_RECORD` names stays a feature of `connect(_:)` alone. The alternatives were a `modes:` parameter with a public name for the default, and a public recorder that takes a line sink and a wall clock; each can be added later without breaking a caller. (owner to weigh)
- 2026-12-07 `TernSDKTesting` stays a target and not a product, so a program outside the package still writes its own scripted terminal for its tests. Making it a product is a promise of its own and outside this plan. (owner to weigh)
- 2026-12-07 Delivery: one branch, `session-over-terminal`, off `main` in a worktree made with `wt`; a commit per change, each through the gate and one reviewer; history rewritten freely until the milestone review; nothing pushed; the branch merged into `main` locally once the owner approves the milestone review. The plan and its lines in `docs/index.md` and `docs/log.md`, written in the main checkout, moved to the branch with its first commit. (owner to weigh)
- 2026-12-07 The entry takes a `clock:`, defaulted to `ContinuousClock()`: `Session.connect(_:terminal:clock:)`. The owner chose it on the card "Whether the entry takes a clock" in the Inbox thread "Big picture", over the entry with no clock. The first change was built with it in while the card was open. (owner)
- 2026-12-07 A task already cancelled when the entry is called is refused in the entry itself, which restores the terminal and gives nil with nothing written, and not in the handshake the entry shares with `connect(_:)`, whose behaviour for a cancelled task stays as it was. The alternative, the design's, was the check in the shared handshake. The implementing agent's call. (owner to weigh)

## Discoveries

- 2026-12-07 The dashboard's four sources and `ExampleSupport`'s one, as links, built over a `Terminal` of two byte queues with no change to either repository, and `Loop`, `Model` and `Views` ran. The only reach into the SDK's internals was `@testable import TernSDK` in one file, for `TerminalDriver` (its initializer, `start()`, `next(timeout:)`, `handBack(_:)`), `DriverInput` (its `session` and `ended` cases), and `Session.init(driver:)`. `Terminal`, its value types, `PageSession.init(_:)` and the `handshake` and `capabilities` cases of `ProgramSessionInput` are public. The spike's `FINDINGS.md` holds each with the compiler's error.
- 2026-12-07 swift-tsp's main built against this package's main `TernWire` and the joined run found no mismatch.
- 2026-12-07 The host answers the program's device attributes query itself, as swift-tsp's viewer does, since no terminal emulator is there to. The session does not need the answer: the `hello` reply ends the handshake, and the session takes the first such answer after it as its own (`ProgramSession+Input.swift`; read, not tried).
- 2026-12-07 Both checkouts are folders named `main`, and SwiftPM names a local package by its folder, so a package that depends on both by path fails with "Conflicting identity for main"; the spike depends on swift-tsp through a link named `swift-tsp`.
- 2026-12-07 The app built for the iOS Simulator and for macOS with no error from `TernSDK`, `TernCore`, `TernWire`, `TSPTerminal` or `TSPViews`, and `xcodebuild` handed `SWIFT_TERN_SDK_PATH` to both manifests. `@testable import TernSDK` holds the app to a debug build.
- 2026-12-07 What a pty gave the program for free and the host had to supply: the reply's columns, worked out from the view's width and a monospaced letter's advance, and its dark flag; a `resize` event when the width changes (in the code, never exercised) and a `theme` event when the appearance changes (exercised by the switch to dark before the fourth screenshot; the dashboard ignores it, and the views follow the scheme themselves); the answer to the device attributes query; and an acknowledgement of each frame once it is drawn (`TerminalSession.drew`; the spike acknowledges every surface after every piece it reads), without which the program holds its frames once its credits run out (read, not tried). A host also keeps the chunk timer `TerminalSession` asks for, which the spike's does not. No key reaches the program: the dashboard's key hints are drawn and do nothing.
- 2026-12-07 At an iPhone's width the dashboard's stats wrap to two rows, the Deploys tab's table is squeezed to a strip beside its card, and the dock's line of key hints covers the last row of the Services card. No node drew as a fallback on the Services and Deploys tabs; the Incidents tab was not looked at.
- 2026-12-07 An event naming a node the page does not hold (`nav` for `main.nav`) reaches the program, does nothing and reports nothing.
- 2026-12-07 The design said a reply that does not come in time is followed by the 50 ms drain. The driver drains only when the input ended or the task was cancelled; after a timeout the caller's clock stands at exactly `ProgramSession.helloTimeout`, which the entry's test holds.

## Outcome

Yes: a program written on `TernSDK` runs inside an iPhone app with no terminal and no second process, drawn by swift-tsp's views, the two halves sharing bytes and nothing else. The dashboard's `Loop`, `Model` and `Views` ran unchanged; its frames, its ticker, its 600 ms refresh, an event from the views' side and its end on `q` all crossed the join. `Run.swift` compiled and did not run: the spike's own entry repeats its body over a handshake rebuilt from the SDK's, which throws where the SDK's would give the terminal back for plain text, and leaves out the recording, the `tmux` probe and the wait that lets a refused start drain.

The session's behaviour needed no change. What the SDK lacks is a public way to a `Session`, the driven layer the dashboard is written on:

- **A session over a terminal of the program's own.** `Terminal` is public and a conformance of two byte queues was enough, but nothing public takes one. `Session.connect` opens the process's tty, reads its environment, and gives nil on iOS; `Session.init(driver:)`, `TerminalDriver` and `DriverInput` are internal; and the function that connects over any terminal, which the tests use, is internal and inside the gate for macOS, Linux and Windows. The spike rebuilt that function's handshake behind `@testable import TernSDK`, which only a debug build allows. A public `connect` that takes a `Terminal`, there on every system, would be an addition: it renames and removes nothing, so a tag cut without it is not broken by adding it later. It means moving the handshake out of `Terminal/Connect.swift`'s gate, apart from the `tmux` probe and the recording, and choosing what it gives back, the terminal included, when the other side is not Tern.
- **`PageSession` is a way in today.** It is public, does no input or output and builds for iOS, so a program can be written on it with no reach at all. That program writes for itself what `TerminalDriver` and `KeyDecoder` do, and both are internal.
- **Nothing else that the dashboard uses.** No source of `TernSDK`, `TernCore` or `TernWire` failed to build for iOS, and no rule of the `Terminal` seam was in the way. The one-shot entries `ask` and `show` are compiled out on iOS, unlike `Session.connect`, so a program written on them does not build there.

What the spike did not answer: keys from an iPhone's keyboard; a change of width; a release build; a device.

Outside the SDK: the example and `ExampleSupport` cannot be imported, which matters to a spike and not to a program written as a library; swift-tsp's owner of a `TerminalSession`, `LiveSession`, which answers the handshake, acknowledges frames and sends keys behind a `ProgramTransport`, is in the `Live` target of its viewer's package and is no product, so the spike wrote a smaller host of about a hundred lines with no keys and no chunk timer, which a transport in memory and a `Live` product would make unnecessary; and the dashboard's page is laid out for a wide pane.

The spike is in `~/Developer/robfeldmann/swift-tern-sdk-spikes/program-on-iphone/`: `README.md` says how to run it, `FINDINGS.md` holds every reach with the compiler's error, and `shots/` the four screenshots.
