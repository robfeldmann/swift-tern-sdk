import TernWire

/// The blobs' part of a session: the ids sent, and the `blobs` query that waits.
struct BlobLedger: Equatable {
  var sent: Set<String> = []
  var asked: [String] = []
  var isAsking = false
  /// The queries the terminal was sent whose wait ran out and whose reply has not come.
  var abandoned = 0

  /// A `blobs` query for `ids` was written: its answer is awaited.
  mutating func ask(_ ids: [String]) {
    asked = ids
    isAsking = true
  }

  /// The terminal's `blobs` reply. It answers the oldest query the terminal has not
  /// answered: one whose wait ran out takes it, and nothing is handed out; otherwise the
  /// query that waits is answered; with neither, the reply is dropped.
  mutating func receive(_ reply: BlobsReply) -> ProgramSessionInput? {
    if abandoned > 0 {
      abandoned -= 1
      return nil
    }
    guard isAsking else {
      return nil
    }
    let ids = asked
    isAsking = false
    asked = []
    return .blobs(.held(reply.have, asked: ids))
  }

  /// The wait for the `blobs` reply ran out: the answer that none came, or nothing when
  /// no query waits. The terminal may still answer the query, so its reply is dropped.
  mutating func timeOut() -> ProgramSessionInput? {
    guard let input = unanswered() else {
      return nil
    }
    abandoned += 1
    return input
  }

  /// Takes back what a refused write did: a blob is unsent, a query unanswered, and, as
  /// the terminal never got it, no reply is left to drop.
  mutating func undo(_ undo: WriteLedger.Undo) -> ProgramSessionInput? {
    switch undo {
    case .blob(let id):
      sent.remove(id)
      return nil
    case .blobsQuery:
      return unanswered()
    case .hello, .open, .frame, .close, .stylesheet:
      return nil
    }
  }

  /// Ends the wait of the query that waits, as unanswered.
  private mutating func unanswered() -> ProgramSessionInput? {
    guard isAsking else {
      return nil
    }
    let ids = asked
    isAsking = false
    asked = []
    return .blobs(.unanswered(asked: ids))
  }
}
