import TernCore
import TernWire

extension SessionScripts {
  /// Plays a blob call of a script: `blob` (an offer) or `blobs` (a query).
  ///
  /// The blobs' slice fills this in; until then no blob call is playable, and a script
  /// holding one is left out by name.
  static func playBlobCall(
    _ call: [String: JSONValue], on session: inout ProgramSession, state: inout PlayState
  ) -> CallPlay {
    .notPlayable("the blob calls are not played yet")
  }
}
