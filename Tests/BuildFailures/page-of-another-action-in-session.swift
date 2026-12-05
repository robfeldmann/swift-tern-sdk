import TernCore
import TernSDK

enum AppAction {
  case refresh
}

enum OtherAction {
  case save
}

/// A session of one action type renders only pages of that type: a page whose handlers
/// send another action is refused where it is given, not when an event comes back.
func render(
  _ page: Page<OtherAction>, in s: inout PageSession<AppAction>,
  on id: ProgramSession.SurfaceID
) throws {
  _ = try s.render(page, on: id)  // error: 'Page<OtherAction>' to expected argument
}
