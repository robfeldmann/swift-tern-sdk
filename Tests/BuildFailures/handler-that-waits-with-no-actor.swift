import TernSDK

enum AppAction {
  case quit
}

/// A model that is not `Sendable` and belongs to no actor.
final class Model {
  var items: [String] = []
  var loading = false
}

/// What the program waits for: its own.
func load() async -> [String] {
  ["one", "two"]
}

/// A program with no actor cannot start the task of a handler that waits: `Task` runs its
/// closure at once, concurrently with the code that made it, so the closure must not hold
/// what that code holds, and the model and the session are what both would hold. The
/// compiler says so; the program's own isolation cannot be given to the task, since a
/// function with no actor has none to give. Such a program waits in its read loop instead
/// (see `control-handler-that-waits-in-the-read-loop.swift`), or takes an actor.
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
        Task {  // error: passing closure as a 'sending' parameter
          model.items = await load()
          model.loading = false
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
