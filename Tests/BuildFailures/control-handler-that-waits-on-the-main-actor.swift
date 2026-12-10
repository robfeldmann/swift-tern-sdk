import TernSDK

enum AppAction {
  case quit
}

/// What the program waits for: its own.
func load() async -> [String] {
  ["one", "two"]
}

// A model on the main actor, which the page's closures change, and the handler that waits:
// a handler is synchronous, so one that must wait starts a task of its own and renders when
// it is done. The task is made inside a closure that runs on the main actor, so it runs
// there too, and may hold the model and the session, which are not `Sendable`. The page's
// closures hold the session until it is closed, so `run` closes it on every path. This must
// build. It mirrors the program "A handler that waits" in the documentation's Getting
// started shows, `Snippets/handler-that-waits.swift`, which CI's test jobs build.

// mirror: Snippets/handler-that-waits.swift#handler-that-waits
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
// mirror.end
