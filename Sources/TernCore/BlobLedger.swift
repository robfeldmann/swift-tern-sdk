import TernWire

/// The blobs' part of a session: the ids sent, and the `blobs` query that waits.
struct BlobLedger: Equatable {
  var sent: Set<String> = []
  var asked: [String] = []
  var isAsking = false

  /// A `blobs` query for `ids` was written: its answer is awaited.
  mutating func ask(_ ids: [String]) {
    asked = ids
    isAsking = true
  }

  /// The terminal's `blobs` reply: the answer to the query that waits, or nothing when
  /// none does.
  mutating func receive(_ reply: BlobsReply) -> ProgramSessionInput? {
    guard isAsking else {
      return nil
    }
    let ids = asked
    isAsking = false
    asked = []
    return .blobs(.held(reply.have, asked: ids))
  }

  /// The wait for the `blobs` reply ran out: the answer that none came, or nothing when
  /// no query waits.
  mutating func timeOut() -> ProgramSessionInput? {
    guard isAsking else {
      return nil
    }
    let ids = asked
    isAsking = false
    asked = []
    return .blobs(.unanswered(asked: ids))
  }

  /// Takes back what a refused write did: a blob is unsent, a query unanswered.
  mutating func undo(_ undo: WriteLedger.Undo) -> ProgramSessionInput? {
    switch undo {
    case .blob(let id):
      sent.remove(id)
      return nil
    case .blobsQuery:
      return timeOut()
    case .hello, .open, .frame, .close, .stylesheet:
      return nil
    }
  }
}
