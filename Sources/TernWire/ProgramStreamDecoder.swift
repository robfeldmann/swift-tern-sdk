/// Reads the bytes a program writes to its pty: the protocol's messages, chunked bodies
/// joined, and every other byte as it came, in order.
///
/// Feed it the program's output in pieces of any size. A message is
/// `ESC _ tsp;<verb>[;<key>=<value>]*;<body> ESC \`; a segment after the verb is a
/// parameter only when it is `key=value` and another `;` follows it, so a body holding
/// `;` or `=` stays whole. Chunks (`c=<id>`, `m=1` on all but the last) are joined byte
/// by byte, and the joined message keeps its first chunk's other parameters.
///
/// Nothing stops the stream. A body that cannot be read, and a chunked message dropped
/// before its last chunk, come out as ``Item/failure(_:)``. A message string longer than
/// ``TSPProtocol/stringLimit``, or one an `ESC` other than ST cuts short, is abandoned
/// silently, and what follows is read as other output. RIS (`ESC c`) drops a chunked
/// message silently. A string that ends at BEL rather than ST is read like one that
/// ends at ST.
///
/// It holds the message it is reading and the chunked message it is joining, so it has
/// one owner; two decoders are equal when they hold the same partial message, chunked
/// message and held bytes, and have read as many chunks. It has no clock and enforces no
/// timeout: its owner keeps the timer the reference gives a chunked message, restarting
/// it after each feed that changes ``chunksRead`` while ``isJoiningChunks`` is true, and
/// calls ``timeOut()`` once ``TSPProtocol/chunkTimeout`` passes with no chunk.
public struct ProgramStreamDecoder: ~Copyable {
  /// What a piece of the program's output gave, in order.
  public enum Item: Equatable, Sendable {
    /// Bytes that are not the protocol's: text and the other escape sequences, as the
    /// program wrote them, for the terminal's emulator.
    case bytes([UInt8])
    /// A message the stream dropped; see ``FramingError``.
    case failure(FramingError)
    /// One of the protocol's messages, chunks joined.
    case message(ProgramMessage)
  }

  /// Where the decoder is in the stream.
  private enum Scan: Equatable {
    /// Between messages.
    case bytes
    /// After an `ESC` between messages.
    case escape
    /// After `ESC _` and the first `matched` bytes of `tsp;`.
    case introducer(matched: Int)
    /// Inside a message, after `ESC _ tsp;`.
    case message
    /// After an `ESC` inside a message.
    case messageEscape
  }

  /// A chunked message being joined, or skipped once it passed its limit.
  private struct Sequence: Equatable {
    var verb: String
    var chunk: String
    /// The first chunk's parameters other than `c` and `m`.
    var parameters: [Parameter]
    var body: [UInt8]
    var isSkipping: Bool
  }

  /// The bytes of a feed's items, with the other output gathered into one item at a time.
  private struct Output {
    var items: [Item] = []
    var bytes: [UInt8] = []

    mutating func append(_ item: Item) {
      flush()
      items.append(item)
    }

    mutating func flush() {
      guard !bytes.isEmpty else {
        return
      }
      items.append(.bytes(bytes))
      bytes = []
    }
  }

  private static let escape = UInt8(ascii: "\u{1B}")
  private static let bell = UInt8(ascii: "\u{07}")
  /// `tsp;`, what follows `ESC _` in every message.
  private static let introducer = Array((TSPProtocol.identifier + ";").utf8)
  /// The most bytes a message holds after `ESC _ tsp;`.
  private static let messageLimit = TSPProtocol.stringLimit - introducer.count

  private var scan = Scan.bytes
  /// The message so far, after `ESC _ tsp;`.
  private var message: [UInt8] = []
  private var sequence: Sequence?

  /// How many chunks (messages with a `c`) this decoder has read, counting every one
  /// since it began. A change between two feeds means a chunk arrived, which restarts a
  /// chunked message's ``TSPProtocol/chunkTimeout``.
  public private(set) var chunksRead = 0

  /// Whether a chunked message waits for its next chunk, or one dropped for its size
  /// waits for its last.
  public var isJoiningChunks: Bool {
    sequence != nil
  }

  /// A decoder at the start of a program's output.
  public init() {}

  private static func joinedLimit(_ verb: String) -> Int {
    verb == "f" ? TSPProtocol.joinedFrameLimit : TSPProtocol.joinedMessageLimit
  }

  /// Reads the next piece of the program's output, giving the messages, failures and
  /// other bytes it completes, in order.
  ///
  /// Bytes that may begin a message (`ESC`, `ESC _ ts`, …) are held until the next piece
  /// shows whether they do.
  public mutating func feed(_ bytes: Span<UInt8>) -> [Item] {
    var output = Output()
    var index = 0
    while index < bytes.count {
      index = take(bytes, from: index, &output)
    }
    output.flush()
    return output.items
  }

  /// Reads the next piece of the program's output; see
  /// ``feed(_:)-(Span<UInt8>)``.
  public mutating func feed(_ bytes: [UInt8]) -> [Item] {
    feed(bytes.span)
  }

  /// Drops the chunked message waiting for its next chunk, as a terminal does once
  /// ``TSPProtocol/chunkTimeout`` passes without one, giving the failure to report; `nil`
  /// when none waits, or when the one waiting was already dropped for its size and
  /// reported then.
  public mutating func timeOut() -> FramingError? {
    guard let dropped = sequence.take(), !dropped.isSkipping else {
      return nil
    }
    return .chunksDropped(verb: dropped.verb, chunk: dropped.chunk, reason: .timedOut)
  }

  /// Ends the stream, giving the bytes held back in case they began a message. A message
  /// or chunked message not yet whole is dropped, since its program is gone.
  public consuming func finish() -> [UInt8] {
    switch scan {
    case .escape:
      [Self.escape]
    case .introducer(let matched):
      [Self.escape, UInt8(ascii: "_")] + Self.introducer[..<matched]
    case .bytes, .message, .messageEscape:
      []
    }
  }

  /// Reads the bytes from `start` that the decoder's place decides, giving where to go
  /// on: the other bytes between messages and the bytes of a message up to its next `ESC`
  /// or `BEL` are taken as a run, every other byte alone.
  private mutating func take(
    _ bytes: Span<UInt8>, from start: Int, _ output: inout Output
  ) -> Int {
    switch scan {
    case .bytes:
      let end = bytes.firstIndex(from: start) { $0 == Self.escape }
      output.bytes.append(copying: bytes.extracting(start..<end))
      if end < bytes.count {
        scan = .escape
        return end + 1
      }
      return end
    case .message:
      let end = bytes.firstIndex(from: start) { $0 == Self.escape || $0 == Self.bell }
      let room = Self.messageLimit - message.count
      guard end - start <= room else {
        // The byte that passes the limit is the first of the other bytes that follow.
        message.removeAll(keepingCapacity: true)
        scan = .bytes
        return start + room
      }
      message.append(copying: bytes.extracting(start..<end))
      if end < bytes.count {
        take(bytes[end], &output)
        return end + 1
      }
      return end
    case .escape, .introducer, .messageEscape:
      take(bytes[start], &output)
      return start + 1
    }
  }

  private mutating func take(_ byte: UInt8, _ output: inout Output) {
    switch scan {
    case .bytes:
      if byte == Self.escape {
        scan = .escape
      } else {
        output.bytes.append(byte)
      }
    case .escape:
      takeAfterEscape(byte, &output)
    case .introducer(let matched):
      if byte == Self.introducer[matched] {
        scan =
          matched + 1 == Self.introducer.count
          ? .message : .introducer(matched: matched + 1)
      } else {
        output.bytes.append(Self.escape)
        output.bytes.append(UInt8(ascii: "_"))
        output.bytes.append(contentsOf: Self.introducer[..<matched])
        scan = .bytes
        take(byte, &output)
      }
    case .message:
      if byte == Self.escape {
        scan = .messageEscape
      } else if byte == Self.bell {
        scan = .bytes
        complete(&output)
      } else if message.count == Self.messageLimit {
        message.removeAll(keepingCapacity: true)
        scan = .bytes
        take(byte, &output)
      } else {
        message.append(byte)
      }
    case .messageEscape:
      if byte == UInt8(ascii: "\\") {
        scan = .bytes
        complete(&output)
      } else {
        message.removeAll(keepingCapacity: true)
        takeAfterEscape(byte, &output)
      }
    }
  }

  /// Reads `byte` after an `ESC` that is not inside a message.
  private mutating func takeAfterEscape(_ byte: UInt8, _ output: inout Output) {
    switch byte {
    case UInt8(ascii: "_"):
      scan = .introducer(matched: 0)
    case Self.escape:
      output.bytes.append(Self.escape)
      scan = .escape
    default:
      output.bytes.append(Self.escape)
      output.bytes.append(byte)
      scan = .bytes
      if byte == UInt8(ascii: "c") {
        sequence = nil
      }
    }
  }

  /// Reads the message just ended, then empties the buffer for the next one.
  private mutating func complete(_ output: inout Output) {
    var bytes: [UInt8] = []
    swap(&bytes, &message)
    do {
      let span = bytes.span
      if let head = Head(span) {
        read(head, body: span.extracting(head.bodyStart...), &output)
      }
    }
    bytes.removeAll(keepingCapacity: true)
    message = bytes
  }

  /// Reads a message's verb and parameters, joining it to a chunked message or starting
  /// one when it has a `c`.
  private mutating func read(_ head: Head, body: Span<UInt8>, _ output: inout Output) {
    var chunk: String?
    var more = false
    var parameters: [Parameter] = []
    for parameter in head.parameters {
      switch parameter.key {
      case "c":
        chunk = parameter.value
      case "m":
        more = parameter.value == "1"
      default:
        parameters.append(parameter)
      }
    }
    if chunk != nil {
      chunksRead += 1
    }
    if let chunk, sequence?.verb == head.verb, sequence?.chunk == chunk {
      join(body, more: more, &output)
      return
    }
    if let interrupted = sequence.take(), !interrupted.isSkipping {
      output.append(
        .failure(
          .chunksDropped(
            verb: interrupted.verb, chunk: interrupted.chunk, reason: .interrupted)))
    }
    guard let chunk else {
      decode(head.verb, parameters, body, &output)
      return
    }
    let limit = Self.joinedLimit(head.verb)
    if body.count > limit {
      output.append(
        .failure(.chunksDropped(verb: head.verb, chunk: chunk, reason: .overLimit(limit)))
      )
      if more {
        sequence = Sequence(
          verb: head.verb, chunk: chunk, parameters: [], body: [], isSkipping: true)
      }
    } else if more {
      sequence = Sequence(
        verb: head.verb, chunk: chunk, parameters: parameters, body: Array(copying: body),
        isSkipping: false)
    } else {
      decode(head.verb, parameters, body, &output)
    }
  }

  /// Adds the next chunk's body to the chunked message, reading it when this chunk is
  /// the last.
  private mutating func join(_ body: Span<UInt8>, more: Bool, _ output: inout Output) {
    guard var joined = sequence.take() else {
      return
    }
    if joined.isSkipping {
      if more {
        sequence = joined
      }
      return
    }
    let limit = Self.joinedLimit(joined.verb)
    if joined.body.count + body.count > limit {
      output.append(
        .failure(
          .chunksDropped(
            verb: joined.verb, chunk: joined.chunk, reason: .overLimit(limit))))
      if more {
        sequence = Sequence(
          verb: joined.verb, chunk: joined.chunk, parameters: [], body: [],
          isSkipping: true)
      }
      return
    }
    joined.body.append(copying: body)
    if more {
      sequence = joined
    } else {
      decode(joined.verb, joined.parameters, joined.body.span, &output)
    }
  }

  private func decode(
    _ verb: String, _ parameters: [Parameter], _ body: Span<UInt8>, _ output: inout Output
  ) {
    do {
      output.append(
        .message(try ProgramMessage(verb: verb, parameters: parameters, body: body)))
    } catch {
      output.append(.failure(.malformedBody(verb: verb, error)))
    }
  }
}

#if compiler(>=6.4)
  extension ProgramStreamDecoder: Equatable {}
#endif

extension ProgramStreamDecoder {
  /// A message's verb and parameters, and where its body starts; the terminal's stream
  /// reads its messages' heads the same way.
  struct Head {
    var verb: String
    var parameters: [Parameter] = []
    var bodyStart: Int

    /// Reads the head of `bytes`, a message after `ESC _ tsp;` (or `ESC ] 877;tsp;`);
    /// `nil` when it has no verb, or one that is not UTF-8. A message with no `;` after
    /// its verb has an empty body.
    init?(_ bytes: Span<UInt8>) {
      var end = 0
      while end < bytes.count, bytes[end] != UInt8(ascii: ";") {
        end += 1
      }
      guard end > 0, let verb = Self.text(bytes, 0..<end) else {
        return nil
      }
      self.verb = verb
      bodyStart = min(end + 1, bytes.count)
      // A parameter's key and value are ASCII, so they are always text.
      while let parameter = Self.parameter(bytes, at: bodyStart),
        let key = Self.text(bytes, parameter.key),
        let value = Self.text(bytes, parameter.value)
      {
        parameters.append(Parameter(key: key, value: value))
        bodyStart = parameter.value.upperBound + 1
      }
    }

    /// The key and value of the `key=value;` segment at `start`, if one is there.
    private static func parameter(_ bytes: Span<UInt8>, at start: Int) -> (
      key: Range<Int>, value: Range<Int>
    )? {
      var equals = start
      while equals < bytes.count, isKeyByte(bytes[equals]) {
        equals += 1
      }
      guard equals > start, equals < bytes.count, bytes[equals] == UInt8(ascii: "=")
      else {
        return nil
      }
      var end = equals + 1
      while end < bytes.count, isValueByte(bytes[end]) {
        end += 1
      }
      guard end < bytes.count, bytes[end] == UInt8(ascii: ";") else {
        return nil
      }
      return (start..<equals, equals + 1..<end)
    }

    /// Whether `byte` may be in a parameter's key: `A–Z`, `a–z`, `0–9`, `_` or `-`.
    private static func isKeyByte(_ byte: UInt8) -> Bool {
      switch byte {
      case UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
        UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "_"), UInt8(ascii: "-"):
        true
      default:
        false
      }
    }

    /// Whether `byte` may be in a parameter's value: printable ASCII other than `;`.
    private static func isValueByte(_ byte: UInt8) -> Bool {
      byte >= 0x21 && byte <= 0x7E && byte != UInt8(ascii: ";")
    }

    /// The bytes in `range` as text; `nil` when they are not UTF-8.
    private static func text(_ bytes: Span<UInt8>, _ range: Range<Int>) -> String? {
      do {
        return String(copying: try UTF8Span(validating: bytes.extracting(range)))
      } catch {
        return nil
      }
    }
  }
}

extension Span<UInt8> {
  /// The index of the first byte from `start`, before `limit` when given, that `isMatch`
  /// accepts, or where the search ended.
  func firstIndex(
    from start: Int, before limit: Int? = nil, where isMatch: (UInt8) -> Bool
  ) -> Int {
    let end = Swift.min(limit ?? count, count)
    var index = start
    while index < end, !isMatch(self[index]) {
      index += 1
    }
    return index
  }
}

extension Array where Element == UInt8 {
  /// Appends a copy of the borrowed bytes, growing as `append` does: geometrically, so
  /// joining chunks of any size copies the joined body a logarithmic number of times.
  /// Reserving the exact size here would copy it on every chunk.
  ///
  /// The loop counts with an integer, not through `bytes.indices`, which a debug build
  /// walks at about five times the cost.
  ///
  /// No bytes append nothing: `append(addingCapacity: 0)` on an empty array writes its
  /// count into the empty array storage every empty array shares, a data race between
  /// two decoders on different threads.
  mutating func append(copying bytes: Span<UInt8>) {
    let added = bytes.count
    guard added > 0 else {
      return
    }
    if count + added > capacity {
      reserveCapacity(Swift.max(count + added, 2 * capacity))
    }
    append(addingCapacity: added) { (output: inout OutputSpan<UInt8>) in
      var index = 0
      while index < added {
        output.append(bytes[index])
        index += 1
      }
    }
  }
}
