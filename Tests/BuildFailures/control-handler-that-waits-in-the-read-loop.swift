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

/// What a program with no actor does instead of a task in the handler: the handler only
/// notes that the load is wanted, and the read loop, which is the program's own code, waits
/// for it after the render that draws the button disabled. The loop reads no input while it
/// waits. This must build.
func page(_ model: Model) -> Page<AppAction> {
  Page(
    main: Col {
      Button("Load") {
        model.loading = true
      }
      .disabled(model.loading)
      for item in model.items {
        Text(item)
      }
      Button("Quit", action: .quit)
    })
}

func run() async throws {
  guard let session = try await Session<AppAction>.connect(app: "load") else {
    return
  }
  let model = Model()
  let surface = try await session.openSurface()
  try await session.render(page(model), on: surface)
  reading: for try await input in session {
    switch input {
    case .action(.quit, _):
      break reading
    case .closureRan:
      try await session.render(page(model), on: surface)
      if model.loading {
        model.items = await load()
        model.loading = false
        try await session.render(page(model), on: surface)
      }
    default:
      continue
    }
  }
  try await session.close()
}
