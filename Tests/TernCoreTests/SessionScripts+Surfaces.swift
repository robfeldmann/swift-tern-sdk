import TernCore
import TernWire

extension SessionScripts {
  /// Plays a surface call of a script: `open`, `render`, `closeSurface`, `focus`,
  /// `reveal`, `send`, `stylesheet`, `scroll`, `settle`, `suspend` or `resume`.
  ///
  /// The surfaces' slice fills this in; until then no surface call is playable, and a
  /// script holding one is left out by name.
  static func playSurfaceCall(
    _ call: [String: JSONValue], on session: inout ProgramSession, state: inout PlayState
  ) -> CallPlay {
    .notPlayable("the surface calls are not played yet")
  }
}
