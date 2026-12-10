# Getting started

Show a page once, ask a question, then run a session that draws a page and handles what the user does.

## Overview

A program does one of three things with Tern, from the simplest to the most involved. Each step below is a part of an example in the package, copied from it as it builds; the example does the step in full, and `swift run <name>` from the package's folder starts it.

Every call here is there on every system the package builds for. Where the terminal is not Tern (another terminal, a pipe, `screen` or Zellij, a tmux pane Tern does not draw, `TERN_TSP=0`, or a system with no tty, such as iOS), each one falls back as the step says, so a program needs no `#if` around it.

### Show a page once

``show(_:stylesheet:fallback:)-(Element<Never>,_,_)`` draws a page in a surface that stays in the terminal's scrollback, as a command's output does, and returns. Where the terminal is not Tern, it writes the page's plain text to standard output instead, or the `fallback` text when one is given.

From [`Examples/table/main.swift`](https://github.com/robfeldmann/swift-tern-sdk/blob/main/Examples/table/main.swift), which lists the working folder as a ``Table``:

<!-- snippet: Examples/table/main.swift#show-once -->
```swift
do {
  let rows = try entries(in: workingFolder())
  try await show(listingTable(rows))
} catch {
  try? FileHandle.standardError.write(contentsOf: Data("table: \(error)\n".utf8))
  exit(1)
}
```

In Tern, the page is a table of the folder's entries:

![The table example drawn by Tern: a table of names and sizes, with two folders, docs and src, and three files](table)

``plain(_:columns:)-(Element<Never>,_)`` gives the same plain text as a string, for a program that writes it somewhere else.

### Ask a question

``ask(_:submit:font:stylesheet:update:)`` shows a form and waits for the user to submit it. It returns an ``Answer``:

| Answer | When | What the program does |
| --- | --- | --- |
| ``Answer/cancelled`` | The user pressed Escape, Control-C or Control-D, the terminal closed the form, or the input ended | Goes on without an answer |
| ``Answer/submitted(_:action:)`` | The user submitted the form | Reads the form's named controls from the event's `values` |
| ``Answer/unsupported`` | The terminal is not Tern, and nothing was drawn, or the task was cancelled before it connected | Asks another way, on standard input for one; a program that must tell a cancelled task apart checks `Task.isCancelled` first |

From [`Examples/ask/Form.swift`](https://github.com/robfeldmann/swift-tern-sdk/blob/main/Examples/ask/Form.swift), which asks for a size with three radio buttons and reads it from standard input where Tern is not:

<!-- snippet: Examples/ask/Form.swift#ask-a-question -->
```swift
/// The source of the size an answer gives: a submit's values, none when the user
/// cancelled, and standard input when there is no Tern.
func sizeSource(of answer: Answer<Never>) -> SizeSource {
  switch answer {
  case .cancelled:
    return .formValues([:])
  case .submitted(let event, _):
    return .formValues(event.values)
  case .unsupported:
    return .standardInput
  }
}
```

Tern draws the form, before an answer, as:

![The form of the ask example drawn by Tern: the question Which size?, three radio buttons named Small, Medium and Large, and a Create button](ask)

### Run a session

A program that stays on screen and answers the user opens a ``Session``. `Action` is the program's own type for what its buttons and other controls send; a handler such as `Button("+1", action: .increment)` names the action, and the session hands it back when the user clicks.

1. ``Session/connect(app:)`` connects to Tern. It returns nil where the terminal is not Tern, and the program then draws as plain text itself.
2. ``Session/openSurface(_:)`` opens a surface, the region of the terminal the session draws in.
3. ``Session/render(_:on:)`` draws a ``Page`` on it. A render after the first sends only what changed.
4. `for try await input in session` reads the user's actions, keys and the rest, one ``SessionInput`` at a time, until the input ends.
5. ``Session/close()`` closes the session and puts the terminal back as it was. Close it on every path, an error's included.

From [`Examples/tty-example/main.swift`](https://github.com/robfeldmann/swift-tern-sdk/blob/main/Examples/tty-example/main.swift), a counter with a `+1` button and a Quit button:

<!-- snippet: Examples/tty-example/main.swift#session -->
```swift
/// Runs the counter in Tern, or prints it where Tern is not; the session is closed when
/// it returns or throws, so the terminal is as it was before the caller writes anything.
func run() async throws {
  guard let session = try await Session<Action>.connect(app: "tty-example") else {
    print(plain(counter(0), columns: 80), terminator: "")
    return
  }
  do {
    let surface = try await session.openSurface(SurfaceOptions(title: "Counter"))
    var count = 0
    try await session.render(counter(count), on: surface)
    reading: for try await input in session {
      switch input {
      case .action(.increment, _):
        count += 1
      case .key(let key) where key.typed == "+":
        count += 1
      case .action(.quit, _):
        break reading
      case .key(let key)
      where key.matches("q") || key.matches("ctrl+c") || key.matches("ctrl+d"):
        break reading
      default:
        continue
      }
      try await session.render(counter(count), on: surface)
    }
  } catch {
    try? await session.close()
    throw error
  }
  try await session.close()
}
```

In Tern, the counter after one `+1` reads:

![The tty-example drawn by Tern: the text count 1 and two buttons, +1 and Quit](tty-example)

Two larger examples run the same loop: [`Examples/chat`](https://github.com/robfeldmann/swift-tern-sdk/tree/main/Examples/chat) edits a message in an inline surface and reads lines on standard input where Tern is not, and [`Examples/dashboard`](https://github.com/robfeldmann/swift-tern-sdk/tree/main/Examples/dashboard) fills the terminal with tabs, a table and a menu whose actions are an `enum`, and renders from a timer as well as from the loop.

### Run code when the user acts

Every handler that takes an action also takes a closure, which runs when the event comes: `Button("+1") { counter.count += 1 }` beside `Button("Quit", action: .quit)`. A handler of an event that carries a value hands it to the closure, as `Select(options).onChange { model.size = $0 }`. The read loop calls the closure in the isolation of the code that reads the session, the main actor, an actor of the program's own or none, just before it gives ``SessionInput/closureRan(from:)``; render again then, as after an action. The model a closure changes need not be `Sendable`, and a session whose page holds a closure of an actor's state stays on that actor: the compiler refuses to hand it to code that reads it elsewhere. A closure is synchronous: work that waits starts a task of its own.

<!-- snippet: Snippets/closure-counter.swift#counter -->
```swift
final class Counter {
  var count = 0
}

func page(_ counter: Counter) -> Page<Action> {
  Page(
    main: Col {
      Text("count \(counter.count)")
      Button("+1") { counter.count += 1 }
      Button("Quit", action: .quit)
    })
}

reading: for try await input in session {
  switch input {
  case .action(.quit, _):
    break reading
  case .closureRan:
    try await session.render(page(counter), on: surface)
  default:
    continue
  }
}
```

A closure that returns an action does not send it. `Button("Refresh") { Action.refresh }` builds, as a closure that makes `.refresh` and drops it, so the click sends nothing and the compiler only warns that the result is unused. Give an action as a value: `Button("Refresh", action: .refresh)`.

#### A handler that waits

A closure is synchronous, so a handler that must wait starts a task of its own, and the task renders when it is done. The loop's render after the closure draws the button disabled at once, and the task draws the rest when the work ends, while the loop waits for input. This program, from [`control-handler-that-waits-on-the-main-actor.swift`](https://github.com/robfeldmann/swift-tern-sdk/blob/main/Tests/BuildFailures/control-handler-that-waits-on-the-main-actor.swift), which the build-failure checks compile with Swift 6.3 and 6.4, loads a list; `HandlerThatWaitsTests` plays the same page through the session loop over a scripted terminal:

<!-- snippet: Tests/BuildFailures/control-handler-that-waits-on-the-main-actor.swift#handler-that-waits -->
```swift
@MainActor final class Model {
  var items: [String] = []
  var loading = false
}

@MainActor
func run() async throws {
  guard let session = try await Session<AppAction>.connect(app: "load") else {
    return
  }
  let model = Model()
  let surface = try await session.openSurface()

  func page() -> Page<AppAction> {
    Page(
      main: Col {
        Button("Load") {
          guard !model.loading else {
            return
          }
          model.loading = true
          Task {
            model.items = await load()
            model.loading = false
            // A render that fails, as it does when the session is closed by now, draws
            // nothing; the loop's next render draws the model.
            try? await session.render(page(), on: surface)
          }
        }
        .disabled(model.loading)
        for item in model.items {
          Text(item)
        }
        Button("Quit", action: .quit)
      })
  }

  do {
    try await session.render(page(), on: surface)
    reading: for try await input in session {
      switch input {
      case .action(.quit, _):
        break reading
      case .closureRan:
        try await session.render(page(), on: surface)
      default:
        continue
      }
    }
  } catch {
    try? await session.close()
    throw error
  }
  try await session.close()
}
```

A task made inside a closure that runs on the main actor, or on an actor of the program's own (`self.items = await load()` in an actor's method; the build-failure case `control-handler-that-waits-on-an-actor-of-its-own.swift` is the same page there), runs on that actor too, so it holds the model and the session, which are not `Sendable`, and the compiler checks it. The page's closures hold the session, and the session its page, until the session is closed: a session that is dropped without `close()` is not freed, and its terminal is not restored by that. Close it on every path, as the `catch` above does.

A program with no actor cannot write it. Its `Task { … }` is refused, with `passing closure as a 'sending' parameter risks causing data races`, because the task would run beside the loop and both would hold the model and the session (`handler-that-waits-with-no-actor.swift` keeps the message). Do not work round it with an `isolated (any Actor)? = #isolation` parameter: a task that captures one builds, through an open compiler bug ([swiftlang/swift#77301](https://github.com/swiftlang/swift/issues/77301)), and in a program with no actor runs beside its caller. Such a program lets the handler note that the load is wanted and waits in its loop, after the render that draws the button disabled (`control-handler-that-waits-in-the-read-loop.swift`): the loop is the program's own code, so it may hold the model. It reads no input while it waits, so a click that arrives meanwhile is handled after the load, and nothing else renders until then. Or the program takes an actor.

What the handler does not decide is the app's to decide:

- **A second click.** A button that is disabled or busy sends nothing in Tern, but the page the terminal holds is the last one the program rendered: a click that was on its way when the button was drawn disabled still arrives, as does one from a terminal that does not hold a button back, and the SDK drops no event. The closure runs for each, so it says what a second click does: here the `guard` ignores it, and a program that wants another load, or one that replaces the first, starts it there.
- **Cancellation.** A task that nothing holds runs to its end, whether the user quit, the session closed or the program moved on. Keep the `Task` in the model and cancel it where the program stops or the work is replaced; the work must check for cancellation to end early, and a render after the session closed throws ``SessionError/closed``, which the sample drops with `try?`.
- **Overlap.** The tasks of different handlers run beside one another, each rendering the whole model when it ends, so the render that comes last draws every change made before it. Tasks on one actor take turns only where they wait; a state that two of them change across a wait is changed in between, so a task rechecks what it relied on after it awaits.

A change made outside a handler (a task's, a timer's, another part of the program's) is drawn when the program renders and not before: nothing renders for it, so the task that made it calls `session.render` itself, as the sample's does.
