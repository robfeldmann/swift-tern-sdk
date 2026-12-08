import TernWire

/// What each write of the latest response did, so a refusal can take it back.
struct WriteLedger: Equatable {
  enum Undo: Equatable {
    case hello
    case open(ProgramSession.SurfaceID)
    case frame(ProgramSession.SurfaceID, SurfaceTable.Entry)
    case close(ProgramSession.SurfaceID, SurfaceTable.Entry)
    /// The `x` of a surface closed because the session is not Tern: a refusal changes
    /// nothing back, for the session is not Tern whether or not the terminal got it.
    case abandon
    case stylesheet
    case blob(String)
    case blobsQuery
  }

  /// `ESC [ c`, the DA1 query that goes after the `hello` query.
  static let deviceAttributes: [UInt8] = [0x1B, UInt8(ascii: "["), UInt8(ascii: "c")]

  var next = 0
  var latest: [(ProgramSessionWrite.ID, Undo)] = []

  static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.next == rhs.next && lhs.latest.elementsEqual(rhs.latest) { $0 == $1 }
  }

  /// A new response begins: the writes of the one before can no longer be refused.
  mutating func beginResponse() {
    latest.removeAll()
  }

  /// The write of `message`: every chunk of it, then `suffix`, as one write that `undo`
  /// takes back.
  ///
  /// - Throws: ``/TernWire/ProgramEncodingError`` for a blob over the limit; nothing is
  ///   recorded.
  mutating func write(
    _ message: ProgramMessage, undo: Undo, encoder: inout ProgramMessageEncoder,
    suffix: [UInt8] = []
  ) throws(ProgramEncodingError) -> ProgramSessionWrite {
    var chunker = try encoder.chunker(for: message)
    var bytes: [UInt8] = []
    while let chunk = chunker.next() {
      bytes.append(contentsOf: chunk)
    }
    bytes.append(contentsOf: suffix)
    let write = ProgramSessionWrite(
      id: ProgramSessionWrite.ID(value: next), message: message, bytes: bytes)
    next += 1
    latest.append((write.id, undo))
    return write
  }
}

extension ProgramSession {
  /// The terminal refused the write `write` of the latest response, so neither it nor
  /// the writes after it went out: the session takes back what they did (a frame's
  /// sequence, view and operations wait again for the next frame; a surface whose `o`
  /// was refused is closed; a blob is unsent; a `blobs` query is unanswered; a `hello`
  /// query ends the session as not Tern). Nothing for a write of an earlier response.
  public mutating func writeRefused(
    _ write: ProgramSessionWrite.ID
  ) -> ProgramSessionResponse {
    guard let index = writes.latest.firstIndex(where: { $0.0 == write }) else {
      return ProgramSessionResponse()
    }
    let refused = writes.latest[index...]
    writes.latest.removeSubrange(index...)
    var response = ProgramSessionResponse()
    for (_, undo) in refused.reversed() {
      switch undo {
      case .hello:
        if handshake.isAwaitingReply {
          fail(.queryRefused, into: &response)
        }
      case .open, .frame, .close:
        surfaces.undo(undo)
      case .blob, .blobsQuery:
        if let input = blobs.undo(undo) {
          response.inputs.append(input)
        }
      case .stylesheet, .abandon:
        break
      }
    }
    return response
  }
}
