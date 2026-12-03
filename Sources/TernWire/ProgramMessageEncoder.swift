/// Encodes a program's messages under the terminal's `apc` limit, numbering the chunked
/// ones.
///
/// A body over the limit is sent as chunks that share a chunk id (`c=<id>`); the ids count
/// up in lowercase base 36 (`1`, `2`, … `z`, `10`, …), and one is drawn only for a message
/// that is chunked. The encoder is the one owner of that count for a session, so it cannot
/// be copied: two copies would issue the same id to two messages in flight.
///
/// It returns each message as a ``ProgramMessageChunker``, which gives the strings to
/// write one at a time.
public struct ProgramMessageEncoder: ~Copyable {
  /// The largest body in one APC string: the `hello` reply's `apc` (``HelloReply``'s
  /// `bodyLimit`), or ``TSPProtocol/defaultBodyLimit`` until a terminal replied. A message
  /// whose body is longer is chunked.
  public var limit: Int

  /// The next chunk id, as a number.
  private var nextChunk: UInt64 = 1

  /// An encoder that chunks bodies over `limit` bytes.
  public init(limit: Int = TSPProtocol.defaultBodyLimit) {
    self.limit = limit
  }

  /// `number` in lowercase base 36.
  static func base36(_ number: UInt64) -> String {
    String(number, radix: 36)
  }

  /// The strings of `message` under the current ``limit``. When its body is over the limit,
  /// the chunker carries the next chunk id, and the count goes on.
  ///
  /// - Throws: ``ProgramEncodingError/blobTooLarge(size:)`` for a blob over
  ///   ``TSPProtocol/blobLimit``; no id is drawn then.
  public mutating func chunker(
    for message: ProgramMessage
  ) throws(ProgramEncodingError) -> ProgramMessageChunker {
    let chunker = try ProgramMessageChunker(
      message, limit: limit, chunk: Self.base36(nextChunk))
    if chunker.isChunked {
      nextChunk += 1
    }
    return chunker
  }
}

#if compiler(>=6.4)
  extension ProgramMessageEncoder: Equatable {}
#endif
