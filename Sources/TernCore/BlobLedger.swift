import TernWire

/// The blobs' part of a session: the ids sent, and the `blobs` query that waits.
///
/// A reply names no query, so each is taken for the oldest query the terminal has not
/// answered. A terminal that never answers one query therefore leaves every later query
/// unanswered, each later reply taken for the query before it: as the Go SDK does, that
/// is the safe mistake, where handing a query another query's ids is not.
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

  /// The terminal's `blobs` reply, or nil for one that did not decode as such (a reply
  /// whose `r` is `blobs` and that is malformed is still its query's reply). It answers
  /// the oldest query the terminal has not answered: one whose wait ran out takes it,
  /// and nothing is handed out; otherwise the query that waits is answered, as
  /// unanswered when the reply is malformed; with neither, the reply is dropped.
  mutating func receive(_ reply: BlobsReply?) -> ProgramSessionInput? {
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
    guard let reply else {
      return .blobs(.unanswered(asked: ids))
    }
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
    case .hello, .open, .frame, .close, .abandon, .stylesheet:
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
