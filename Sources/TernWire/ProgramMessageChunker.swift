/// Why a message could not be encoded for the wire.
public enum ProgramEncodingError: Error, Equatable, Sendable {
  /// A blob of `size` bytes is over ``TSPProtocol/blobLimit``, which a terminal refuses.
  case blobTooLarge(size: Int)
}

extension ProgramMessage {
  /// Appends `ESC _ tsp;<verb>;<key>=<value>;…` to `bytes`: a string up to its body.
  static func appendHead(verb: String, parameters: [Parameter], to bytes: inout [UInt8]) {
    bytes.append(contentsOf: [0x1B, UInt8(ascii: "_")])
    bytes.append(contentsOf: TSPProtocol.identifier.utf8)
    bytes.append(UInt8(ascii: ";"))
    bytes.append(contentsOf: verb.utf8)
    bytes.append(UInt8(ascii: ";"))
    for parameter in parameters {
      bytes.append(contentsOf: parameter.key.utf8)
      bytes.append(UInt8(ascii: "="))
      bytes.append(contentsOf: parameter.value.utf8)
      bytes.append(UInt8(ascii: ";"))
    }
  }

  /// Appends `ESC \` to `bytes`: the end of a string.
  static func appendTail(to bytes: inout [UInt8]) {
    bytes.append(contentsOf: [0x1B, UInt8(ascii: "\\")])
  }

  /// How many bytes a string of `verb`, `parameters` and a body of `body` bytes is.
  static func stringCount(verb: String, parameters: [Parameter], body: Int) -> Int {
    body + verb.utf8.count + TerminalMessage.framingCount
      + parameters.reduce(0) { $0 + $1.key.utf8.count + $1.value.utf8.count + 2 }
  }

  /// The message as one APC string, `ESC _ tsp;<verb>;<key>=<value>;…<body> ESC \`, the
  /// bytes a program writes for it when its body fits the terminal's `apc` limit.
  ///
  /// It is never chunked and never checks a blob's size. To send a message under the
  /// `hello` reply's `apc` limit, take a ``ProgramMessageChunker`` from a
  /// ``ProgramMessageEncoder``. A blob's base64 is written straight from its bytes into
  /// the string, with no copy of it beside the string.
  ///
  /// An unknown message's body is written as it is, so one that starts with a
  /// parameter-shaped segment (`key=value;`) is read back with that segment as a
  /// parameter and the rest as the body. A message read from the wire cannot start that
  /// way.
  public func encoded() -> [UInt8] {
    var bytes: [UInt8] = []
    if case .blob(let blob) = self {
      let count = Base64.encodedCount(of: blob.bytes.count)
      bytes.reserveCapacity(
        Self.stringCount(verb: verb, parameters: parameters, body: count))
      Self.appendHead(verb: verb, parameters: parameters, to: &bytes)
      Base64.append(piece: 0, to: count, of: blob.bytes, into: &bytes)
    } else {
      let body = encodedBody()
      bytes.reserveCapacity(
        Self.stringCount(verb: verb, parameters: parameters, body: body.count))
      Self.appendHead(verb: verb, parameters: parameters, to: &bytes)
      bytes.append(copying: body.span)
    }
    Self.appendTail(to: &bytes)
    return bytes
  }
}

/// A message encoded under the terminal's `apc` limit, given one APC string at a time.
///
/// A message whose body fits the limit is one string, as ``ProgramMessage/encoded()``
/// writes it. A longer one is a sequence of strings, each carrying `c=<id>` and, on all
/// but the last, `m=1`; the first keeps the message's own parameters. The body is cut
/// into pieces of at most `limit` bytes (a limit of 0 cuts as 1), where a cut is safe: on
/// a UTF-8 boundary, and never where the next piece would begin with a parameter-shaped
/// segment (`key=value;`), which a terminal would read as a parameter. When no cut within
/// the limit is safe, the piece runs on to the next one that is, as Tern's `tsp_chunks`
/// does, and is longer than the limit. A body of an unknown message that itself starts
/// with a parameter-shaped segment is read as that parameter, as in
/// ``ProgramMessage/encoded()``.
///
/// ``next()`` returns one string and keeps no other: a blob's body is base64 written
/// straight from its bytes into each string, a piece at a time, so no copy of the blob or
/// of its base64 is made beside the string being written. It has one owner, since a copy
/// would write the same strings again under the same chunk id.
///
/// Write the strings back to back. Once a chunked message has given its first string, no
/// other string of the protocol may be written, not another message and not a string of
/// another chunker, until ``isFinished``: any other message between two chunks drops the
/// sequence, and a terminal reads the rest as a new one, so a blob cut short is read as a
/// whole blob. A message that fits the limit is one string and may be written at any time.
public struct ProgramMessageChunker: ~Copyable {
  /// What the body is written from.
  private enum Body: Equatable {
    /// The body's bytes: JSON, or an unknown message's body.
    case bytes([UInt8])
    /// A blob's bytes, written as base64 a piece at a time.
    case blob([UInt8])

    /// How many bytes the body is on the wire.
    var count: Int {
      switch self {
      case .bytes(let bytes): bytes.count
      case .blob(let bytes): Base64.encodedCount(of: bytes.count)
      }
    }
  }

  private let verb: String
  private let parameters: [Parameter]
  private let chunk: String
  private let body: Body
  private let limit: Int
  private let bodyCount: Int
  /// How many bytes of the body are written.
  private var written = 0
  private var isDone = false

  /// Whether the message is cut into several strings, each with a chunk id, rather than
  /// one: its body is over the limit.
  public let isChunked: Bool

  /// Whether ``next()`` has returned every string.
  public var isFinished: Bool {
    isDone
  }

  /// Whether the body is written from a blob's bytes a piece at a time, rather than from
  /// a copy of its base64 made up front.
  var writesBlobInPieces: Bool {
    if case .blob = body {
      true
    } else {
      false
    }
  }

  /// A chunker for `message` under `limit`, the body size in the `hello` reply's `apc`,
  /// whose strings carry the chunk id `chunk` when the body is over the limit. A limit
  /// below 0 is read as 0.
  ///
  /// A program takes a chunker from ``ProgramMessageEncoder/chunker(for:)``, which draws
  /// the id: one that is never reused and never malformed.
  ///
  /// - Throws: ``ProgramEncodingError/blobTooLarge(size:)`` for a blob over
  ///   ``TSPProtocol/blobLimit``.
  init(
    _ message: ProgramMessage, limit: Int, chunk: String
  ) throws(ProgramEncodingError) {
    let body: Body
    if case .blob(let blob) = message {
      guard blob.bytes.count <= TSPProtocol.blobLimit else {
        throw .blobTooLarge(size: blob.bytes.count)
      }
      body = .blob(blob.bytes)
    } else {
      body = .bytes(message.encodedBody())
    }
    self.verb = message.verb
    self.parameters = message.parameters
    self.chunk = chunk
    self.body = body
    self.limit = max(limit, 0)
    self.bodyCount = body.count
    self.isChunked = bodyCount > self.limit
  }

  // swiftlint:disable discouraged_optional_collection
  /// The next APC string, `ESC _ tsp;<verb>;…;<piece> ESC \`; `nil` once every string was
  /// returned. A message with an empty body is one string with an empty body.
  public mutating func next() -> [UInt8]? {
    guard !isDone else {
      return nil
    }
    let start = written
    let end: Int
    var parameters: [Parameter] = []
    if isChunked {
      end = Self.end(of: body, from: start, limit: limit)
      if start == 0 {
        parameters = self.parameters
      }
      parameters.append(Parameter(key: "c", value: chunk))
      if end < bodyCount {
        parameters.append(Parameter(key: "m", value: "1"))
      }
    } else {
      end = bodyCount
      parameters = self.parameters
    }
    written = end
    isDone = end >= bodyCount
    var bytes: [UInt8] = []
    bytes.reserveCapacity(
      ProgramMessage.stringCount(verb: verb, parameters: parameters, body: end - start))
    ProgramMessage.appendHead(verb: verb, parameters: parameters, to: &bytes)
    switch body {
    case .bytes(let body):
      bytes.append(copying: body.span.extracting(start..<end))
    case .blob(let blob):
      Base64.append(piece: start, to: end, of: blob, into: &bytes)
    }
    ProgramMessage.appendTail(to: &bytes)
    return bytes
  }
  // swiftlint:enable discouraged_optional_collection
}

#if compiler(>=6.4)
  extension ProgramMessageChunker: Equatable {}
#endif

extension ProgramMessageChunker {
  /// Where the piece of `body` that starts at `start` ends.
  private static func end(of piece: Body, from start: Int, limit: Int) -> Int {
    switch piece {
    case .bytes(let bytes):
      end(of: bytes, from: start, limit: limit)
    case .blob:
      // Base64 is ASCII and holds no `;`, so any cut is safe.
      min(piece.count, start + max(limit, 1))
    }
  }

  /// Where the piece of `body` that starts at `start` ends: the last safe cut within
  /// `limit` bytes, else the first one after.
  private static func end(of body: [UInt8], from start: Int, limit: Int) -> Int {
    let (target, overflow) = start.addingReportingOverflow(max(limit, 1))
    if overflow || target >= body.count {
      return body.count
    }
    var at = target
    while at > start {
      if isSafeCut(body, at: at) {
        return at
      }
      at -= 1
    }
    at = target + 1
    while at < body.count {
      if isSafeCut(body, at: at) {
        return at
      }
      at += 1
    }
    return body.count
  }

  /// Whether a piece may start at `index`: not inside a UTF-8 character, and not with a
  /// parameter-shaped segment.
  private static func isSafeCut(_ body: [UInt8], at index: Int) -> Bool {
    body[index] & 0xC0 != 0x80 && !leadsWithParameter(body, at: index)
  }

  /// Whether the bytes from `index`, placed after a message's parameters, would be read as
  /// one more parameter: a `key=value` segment with a `;` after it.
  private static func leadsWithParameter(_ body: [UInt8], at index: Int) -> Bool {
    var equals = index
    while equals < body.count, isKeyByte(body[equals]) {
      equals += 1
    }
    guard equals > index, equals < body.count, body[equals] == UInt8(ascii: "=") else {
      return false
    }
    var end = equals + 1
    while end < body.count, isValueByte(body[end]) {
      end += 1
    }
    return end < body.count && body[end] == UInt8(ascii: ";")
  }

  /// Whether `byte` may be in a parameter's key: `A–Z`, `a–z`, `0–9`, `_` or `-`.
  private static func isKeyByte(_ byte: UInt8) -> Bool {
    switch byte {
    case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"),
      UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "_"), UInt8(ascii: "-"):
      true
    default:
      false
    }
  }

  /// Whether `byte` may be in a parameter's value: printable ASCII other than `;`.
  private static func isValueByte(_ byte: UInt8) -> Bool {
    byte >= 0x21 && byte <= 0x7E && byte != UInt8(ascii: ";")
  }
}
