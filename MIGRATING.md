# Migrating

What to change in a program when a release of swift-tern-sdk deprecates, removes or breaks a public API: a section per release, newest first, with the code before and after for each API. A reader who skipped releases follows the sections from the oldest one they have not applied yet.

A deprecated API still builds, with a warning that names its replacement. A removed one fails to build with an error that names it, until the next major release deletes it.

A release with no section here, as 0.5.0 and 0.5.1, deprecated, removed and broke nothing.

## 0.6.0

### `Terminal` tells the time

A session keeps its waits on the time its terminal tells, and no longer takes a clock beside the terminal. `Terminal` gains an associated type, `Instant`, and a requirement, `now`, the time by which its `read(timeout:)` runs out. A change to a public protocol cannot be deprecated first: a type that conforms to `Terminal` stops building until it has `now`, and it has no default, so that a terminal that wraps another cannot forget to forward it and pair its reads with the wrong time.

A terminal that waits on the system, as `Tty` does, gives the system's monotonic time:

<!-- not compiled: a change's code before and after, where the before no longer builds -->
```swift
// Before
struct MyTerminal: Terminal {
  // …
}

// After
struct MyTerminal: Terminal {
  var now: ContinuousClock.Instant { .now }
  // …
}
```

A terminal that wraps another gives the time of the one it wraps:

<!-- snippet: Sources/TernSDK/Terminal/Connect.swift#wrapped-now -->
```swift
/// The time of the terminal inside, by which its reads run out.
var now: Inner.Instant {
  inner.now
}
```

A terminal a test scripts keeps a clock of its own, which its reads move, and gives that clock's time, as `ScriptedTerminal` does with its `ManualClock`.

### `Session.connect(_:terminal:clock:)` is deprecated

`connect(_:terminal:)` replaces it. The clock the old entry takes is ignored: it calls the new one, and a wait runs out by the terminal's `now`. A program that gave a clock to move a scripted terminal's time moves the terminal's own clock instead.

<!-- not compiled: a change's code before and after, where the before no longer builds -->
```swift
// Before
let session = try await Session<Action>.connect(
  configuration, terminal: terminal, clock: clock)

// After
let session = try await Session<Action>.connect(configuration, terminal: terminal)
```

The deprecated entry is removed in 0.7.0, where it stays as an unavailable stub until 1.0.

### Handlers take closures

Every handler that takes an action also takes a closure, which the read loop runs when the event comes. Two public enums gain a case for it, so a `switch` over either that lists every case stops building until it handles the new one:

- `SessionInput` gains `closureRan(from:)`: the read loop ran a handler's closure, just before handing this on. Render again what the closure changed, as after an action.
- `PageSessionInput` gains `closure(_:from:)`: the closure a handler runs, which the owner of a `PageSession` calls itself, in order with the other inputs.

<!-- not compiled: a change's code before and after, where the before no longer builds -->
```swift
// Before
switch input {
case .action(let action, _): apply(action)
case .clipboard, .input, .key: continue
}

// After
switch input {
case .action(let action, _): apply(action)
case .closureRan: break
case .clipboard, .input, .key: continue
}
try await session.render(page(), on: surface)
```

A closure given where an action belongs no longer fails to build: it builds, and runs when the event comes. On a handler whose event carries no value, a closure that returns an action, of the page's own type or another, is taken for such a closure too: `Button("Refresh") { AppAction.refresh }` runs a closure that makes `.refresh` and drops it, so the click sends nothing, and the compiler only warns that its result is unused. Give the action as a value, `Button("Refresh", action: .refresh)`, and treat that warning as an error.
