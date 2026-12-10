import TernSDK

enum AppAction {
  case refresh
}

/// A model on the main actor, which the page's closures change.
@MainActor final class Model {
  var isOn = false
}

/// A closure runs in the isolation of whoever reads the session, so a session that
/// rendered a page of main-actor closures stays on the main actor: handing it to a
/// function that reads it elsewhere is refused where it is handed.
@MainActor func start(_ model: Model) async throws {
  guard let session = try await Session<AppAction>.connect(app: "flip") else {
    return
  }
  let surface = try await session.openSurface()
  try await session.render(
    Page(main: Button("Flip") { model.isOn.toggle() }), on: surface)
  await readElsewhere(session)  // error: sending 'session' risks causing data races
}

@concurrent func readElsewhere(_ session: Session<AppAction>) async {
  do {
    for try await _ in session {}
  } catch {}
}
