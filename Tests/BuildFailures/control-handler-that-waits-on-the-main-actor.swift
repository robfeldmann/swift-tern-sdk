import TernSDK

enum AppAction {
  case quit
}

/// A model on the main actor, which the page's closures change.
@MainActor final class Model {
  var items: [String] = []
  var loading = false
}

/// What the program waits for: its own.
func load() async -> [String] {
  ["one", "two"]
}

/// A handler is synchronous, so one that must wait starts a task of its own and renders
/// when it is done. The task is made inside a closure that runs on the main actor, so it
/// runs there too, and may hold the model and the session, which are not `Sendable`. This
/// must build.
@MainActor
func page(
  _ model: Model, _ session: Session<AppAction>, _ surface: SurfaceID
) -> Page<AppAction> {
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
          // A session that is closed by now refuses the render, and nothing is left to draw.
          try? await session.render(page(model, session, surface), on: surface)
        }
      }
      .disabled(model.loading)
      for item in model.items {
        Text(item)
      }
      Button("Quit", action: .quit)
    })
}

@MainActor
func run() async throws {
  guard let session = try await Session<AppAction>.connect(app: "load") else {
    return
  }
  let model = Model()
  let surface = try await session.openSurface()
  try await session.render(page(model, session, surface), on: surface)
  reading: for try await input in session {
    switch input {
    case .action(.quit, _):
      break reading
    case .closureRan:
      try await session.render(page(model, session, surface), on: surface)
    default:
      continue
    }
  }
  try await session.close()
}
