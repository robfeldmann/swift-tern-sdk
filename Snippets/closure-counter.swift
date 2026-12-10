// The counter of "Run code when the user acts" in the documentation's Getting started: a
// page whose button runs a closure, and the read loop that renders after it.

// snippet.counter
// snippet.hide
import Foundation
import TernSDK

enum Action {
  case quit
}

// snippet.show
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

// snippet.hide
guard let session = try await Session<Action>.connect(app: "closure-counter") else {
  exit(0)
}
let counter = Counter()
let surface = try await session.openSurface()
try await session.render(page(counter), on: surface)

// snippet.show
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
// snippet.end

try await session.close()
