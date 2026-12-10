# Getting started

Show a page once, ask a question, then run a session that draws a page and handles what the user does.

## Overview

A program does one of three things with Tern, from the simplest to the most involved. Each step below is a part of an example in the package, copied from it as it builds; the example does the step in full, and `swift run <name>` from the package's folder starts it.

Every call here is there on every system the package builds for. Where the terminal is not Tern (another terminal, a pipe, `screen` or Zellij, a tmux pane Tern does not draw, `TERN_TSP=0`, or a system with no tty, such as iOS), each one falls back as the step says, so a program needs no `#if` around it.

### Show a page once

``show(_:stylesheet:fallback:)-(Element<Never>,_,_)`` draws a page in a surface that stays in the terminal's scrollback, as a command's output does, and returns. Where the terminal is not Tern, it writes the page's plain text to standard output instead, or the `fallback` text when one is given.

From [`Examples/table/main.swift`](https://github.com/robfeldmann/swift-tern-sdk/blob/main/Examples/table/main.swift), which lists the working folder as a ``Table``:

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

```swift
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

```swift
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
