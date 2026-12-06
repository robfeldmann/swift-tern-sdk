package import TernCore
package import TernWire

extension SessionScripts {
  /// Plays a blob call of a script: `blob` (an offer) or `blobs` (a query). An offer's
  /// result is the blob's id, a query's is null; the terminal's answer to a query is
  /// the result of the input step that carries it, which ``play(_:)`` takes from the
  /// response.
  package static func playBlobCall(
    _ call: [String: JSONValue], on session: inout ProgramSession, state: inout PlayState
  ) -> CallPlay {
    guard case .string(let name)? = call["call"] else {
      return .notPlayable("a call without a name")
    }
    do {
      switch name {
      case "blob":
        guard let data = call["data"], let bytes = try? Self.bytes(data) else {
          return .notPlayable("a blob without bytes")
        }
        var mime: String?
        if case .string(let text)? = call["mime"] { mime = text }
        let offered = try session.offer(Blob(mime: mime, bytes: bytes))
        return .played(result: .string(offered.id), response: offered.response)
      case "blobs":
        guard case .array(let items)? = call["ids"] else {
          return .notPlayable("a blobs call without ids")
        }
        let ids: [String] = items.compactMap {
          if case .string(let id) = $0 { id } else { nil }
        }
        return .played(result: .null, response: try session.askForBlobs(ids))
      default:
        return .notPlayable("no blob call named \(name)")
      }
    } catch {
      return .played(result: ["error": .string("\(error)")], response: .init())
    }
  }
}
