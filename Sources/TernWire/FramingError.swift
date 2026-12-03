/// Why the protocol's bytes gave no message: a body that could not be read for its verb,
/// or a chunked message dropped before its last chunk.
///
/// The stream goes on after either. A terminal answers each with an `error` event whose
/// `msg` is the description, as in `malformed f body: …` or
/// `chunked f message c=k7 dropped: interrupted`.
public enum FramingError: Error, Equatable, Sendable {
  /// The chunks of a message of `verb`, chunk id `c=chunk`, were dropped before the last
  /// one arrived, for `reason`.
  case chunksDropped(verb: String, chunk: String, reason: ChunkDropReason)
  /// A whole message of `verb`, chunks joined, whose body could not be read.
  case malformedBody(verb: String, WireError)
}

/// Why a chunked message was dropped before its last chunk.
public enum ChunkDropReason: Equatable, Sendable {
  /// A message other than its next chunk arrived: one with no `c`, another `c`, or
  /// another verb. That message is still read on its own.
  case interrupted
  /// The joined body would pass `limit` bytes (``TSPProtocol/joinedFrameLimit`` for a
  /// frame, ``TSPProtocol/joinedMessageLimit`` for any other message). The rest of its
  /// chunks are skipped.
  case overLimit(Int)
  /// No chunk arrived within ``TSPProtocol/chunkTimeout``.
  case timedOut
}

extension FramingError: CustomStringConvertible {
  /// The reason as an `error` event's `msg` carries it.
  public var description: String {
    switch self {
    case .chunksDropped(let verb, let chunk, let reason):
      "chunked \(verb) message c=\(chunk) dropped: \(reason)"
    case .malformedBody(let verb, let error):
      "malformed \(verb) body: \(error)"
    }
  }
}

extension ChunkDropReason: CustomStringConvertible {
  /// The reason as the reference words it: `interrupted`, `over 25165824 bytes` or
  /// `timed out`.
  public var description: String {
    switch self {
    case .interrupted:
      "interrupted"
    case .overLimit(let limit):
      "over \(limit) bytes"
    case .timedOut:
      "timed out"
    }
  }
}
