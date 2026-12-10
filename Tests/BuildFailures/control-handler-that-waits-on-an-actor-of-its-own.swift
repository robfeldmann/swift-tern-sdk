import TernSDK

enum AppAction {
  case quit
}

/// What the program waits for: its own.
func load() async -> [String] {
  ["one", "two"]
}

/// The same pattern in a program on an actor of its own, which owns its model and its
/// session: the task is made in a closure that runs on the actor, so it runs there too,
/// and holds the actor's state and the session, which are not `Sendable`. This must build.
actor Program {
  var items: [String] = []
  var loading = false

  func page(_ session: Session<AppAction>, _ surface: SurfaceID) -> Page<AppAction> {
    Page(
      main: Col {
        Button("Load") {
          guard !self.loading else {
            return
          }
          self.loading = true
          Task {
            self.items = await load()
            self.loading = false
            try? await session.render(self.page(session, surface), on: surface)
          }
        }
        .disabled(loading)
        for item in items {
          Text(item)
        }
        Button("Quit", action: .quit)
      })
  }

  func run() async throws {
    guard let session = try await Session<AppAction>.connect(app: "load") else {
      return
    }
    let surface = try await session.openSurface()
    do {
      try await session.render(page(session, surface), on: surface)
      reading: for try await input in session {
        switch input {
        case .action(.quit, _):
          break reading
        case .closureRan:
          try await session.render(page(session, surface), on: surface)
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
}
