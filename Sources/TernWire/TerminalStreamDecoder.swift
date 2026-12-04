/// Reads the bytes a terminal writes to a program's pty, as the program reads them: the
/// terminal's replies and events taken out, and every other byte as it came, in order.
///
/// Feed it the pty's input in pieces of any size. A message is
/// `ESC _ tsp;<verb>[;<key>=<value>]*;<body>`, ended by ST (`ESC \`) or BEL. Through a
/// Windows ConPTY it arrives as `ESC ] 877;tsp;…` instead, the C1 code points of its body
/// written as their JSON escapes, and reads the same. A message comes out as
/// ``Item/message(_:)``, or as ``Item/failure(_:)`` when its body cannot be read for its
/// verb; a terminal's message has no parameters, so a segment shaped like one is skipped,
/// and a message with no verb is dropped silently. Inside a message an `ESC` that does
/// not begin ST is part of it, and so is an 8-bit C1 byte.
///
/// Every other byte passes through unchanged as ``Item/bytes(_:)``: keys, pastes,
/// clipboard packets (`OSC 5522`) and the terminal's other reports. A DA1 answer
/// (`ESC [ ? … c`) passes through as ``Item/deviceAttributes(_:)``, so a program sees
/// that the terminal answered its DA1 query, and whatever reads the other bytes can be
/// handed the answer too. The bytes of a bracketed paste, from `ESC [ 200 ~` to
/// `ESC [ 201 ~`, pass through unread, so pasted text never reads as a message or an
/// answer. The input is, in order, the bytes items, the DA1 answers, the messages taken
/// out and what ``flush()`` and ``finish()`` return, together with the messages dropped
/// without an item: those over the cap and those with no verb. The one exception is a
/// message over the cap that ``finish()`` finds not yet ended, which it gives back as
/// an introducer and a `;` the terminal never wrote. Any other message not yet ended at
/// ``finish()`` is given back there as it came.
///
/// A message whose bytes before its terminator, from its `ESC`, number more than
/// ``messageLimit`` is dropped silently, up to its terminator, however it is cut into
/// pieces.
///
/// Bytes that may yet begin a message or a DA1 answer (`ESC`, `ESC _ ts`, `ESC [ ? 6`, …)
/// are held until more bytes decide them, or until the owner calls ``flush()``. The Escape
/// key arrives as such a prefix, so the owner keeps a short timer, started after a feed
/// that leaves ``hasUndecidedBytes`` true, and flushes when it fires; the decoder has no
/// clock. A paste's partial end marker and a message not yet ended stay held through a
/// flush.
///
/// It holds the message it is reading, so it has one owner; two decoders are equal when
/// they are at the same place in the stream and hold the same bytes.
public struct TerminalStreamDecoder: ~Copyable {
  /// What a piece of the terminal's output gave, in order.
  public enum Item: Equatable, Sendable {
    /// Bytes that are not the protocol's, as the terminal wrote them: keys, pastes,
    /// clipboard packets and the terminal's other reports.
    case bytes([UInt8])
    /// A DA1 answer, `ESC [ ? <digits and ;> c`, as the terminal wrote it. Its bytes are
    /// passed through: they are part of the input that is not the protocol's, like a
    /// ``bytes(_:)`` item's.
    case deviceAttributes([UInt8])
    /// A message the terminal sent whose body could not be read for its verb, taken out of
    /// the stream; see ``FramingError/malformedBody(verb:_:)``.
    case failure(FramingError)
    /// A reply or an event the terminal sent, or a message whose verb this package does
    /// not know, taken out of the stream.
    case message(TerminalMessage)
  }

  /// Where the decoder is in the stream.
  private enum Scan: Equatable {
    /// Between messages.
    case bytes
    /// Holding `ESC [` and the parameter and intermediate bytes after it.
    case csi
    /// Holding an `ESC` between messages.
    case escape
    /// Holding `ESC _` or `ESC ]` and the first bytes of what follows it in a message.
    case introducer(Introducer)
    /// Inside a message, after its introducer.
    case message(Introducer)
    /// After an `ESC` inside a message.
    case messageEscape(Introducer)
    /// Inside a bracketed paste, holding what has arrived of its end marker.
    case paste
    /// Inside a message dropped for its size.
    case skipping(Introducer)
    /// After an `ESC` inside a message dropped for its size.
    case skippingEscape(Introducer)
  }

  /// What follows `ESC` in a message: `_ tsp;`, or `] 877;tsp;` through a ConPTY.
  private enum Introducer: Equatable {
    case apc
    case osc

    var bytes: [UInt8] {
      switch self {
      case .apc:
        TerminalStreamDecoder.apcIntroducer
      case .osc:
        TerminalStreamDecoder.oscIntroducer
      }
    }
  }

  /// The items of a feed, with the other bytes gathered into one item at a time.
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

  /// The most bytes a message from the terminal may hold before its terminator, counted
  /// from its `ESC` (32 MiB), as Stencil's SDKs read one.
  public static let messageLimit = 33_554_432

  private static let escape = UInt8(ascii: "\u{1B}")
  private static let semicolon = UInt8(ascii: ";")
  private static let bell = UInt8(ascii: "\u{07}")
  private static let apcIntroducer = Array("\u{1B}_\(TSPProtocol.identifier);".utf8)
  private static let oscIntroducer = Array("\u{1B}]877;\(TSPProtocol.identifier);".utf8)
  private static let pasteStart = Array("\u{1B}[200~".utf8)
  private static let pasteEnd = Array("\u{1B}[201~".utf8)

  private var scan = Scan.bytes
  /// The undecided prefix, or the part of a paste's end marker that has arrived.
  private var held: [UInt8] = []
  /// The message so far, after its introducer.
  private var message: [UInt8] = []
  /// How many more bytes the message may take before it passes ``messageLimit``.
  private var room = 0

  /// Whether the decoder holds bytes that may yet begin a message or a DA1 answer, which
  /// ``flush()`` would give as other bytes.
  public var hasUndecidedBytes: Bool {
    switch scan {
    case .csi, .escape, .introducer:
      true
    case .bytes, .message, .messageEscape, .paste, .skipping, .skippingEscape:
      false
    }
  }

  /// A decoder at the start of a terminal's output.
  public init() {}

  /// Whether `sequence`, a whole CSI sequence, is a DA1 answer: `ESC [ ?`, digits and
  /// `;`, then `c`.
  private static func isDeviceAttributes(_ sequence: [UInt8]) -> Bool {
    guard sequence.count >= 4, sequence[2] == UInt8(ascii: "?"),
      sequence[sequence.count - 1] == UInt8(ascii: "c")
    else {
      return false
    }
    return sequence[3..<(sequence.count - 1)].allSatisfy {
      $0 == UInt8(ascii: ";") || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0)
    }
  }

  /// Reads the next piece of the terminal's output, giving the messages, DA1 answers,
  /// failures and other bytes it completes, in order.
  public mutating func feed(_ bytes: Span<UInt8>) -> [Item] {
    var output = Output()
    var index = 0
    while index < bytes.count {
      index = take(bytes, from: index, &output)
    }
    output.flush()
    return output.items
  }

  /// Reads the next piece of the terminal's output; see ``feed(_:)-(Span<UInt8>)``.
  public mutating func feed(_ bytes: [UInt8]) -> [Item] {
    feed(bytes.span)
  }

  /// Gives the undecided prefix as other bytes, once the owner's timer decides that no
  /// more of it is coming; empty when ``hasUndecidedBytes`` is false.
  public mutating func flush() -> [UInt8] {
    guard hasUndecidedBytes else {
      return []
    }
    scan = .bytes
    var bytes: [UInt8] = []
    swap(&bytes, &held)
    return bytes
  }

  /// Ends the stream, giving the bytes held back, so that whatever reads the stream next
  /// is where this decoder was. The rule: a reader that has read every byte this decoder
  /// passed through so far (the bytes items and the DA1 answers, in order), then these
  /// bytes, then the rest of the stream, reads on as this decoder would have; a new
  /// decoder gives the items this one would have from here on. A reader that has not
  /// read the passed-through bytes is not where this decoder was: it does not know that
  /// it is inside a paste, and reads a message in the paste's rest as a message.
  ///
  /// An undecided prefix, or the part of a paste's end marker that arrived, comes as it
  /// was. A message not yet ended comes as the terminal wrote it so far: its
  /// introducer (`ESC _ tsp;`, or `ESC ] 877;tsp;` through a ConPTY), the bytes after
  /// it, and the `ESC` when one is pending inside it, so the next reader sees one
  /// string and no part of it as other bytes. A message dropped for its size has no
  /// bytes left: what comes is its introducer, a `;` that gives it no verb, and the
  /// pending `ESC` if there is one, so the next reader is inside a string too, and a
  /// new decoder drops it silently, as this one does. The next reader then sees the
  /// string shorter than the cap. A terminal's message is never chunked, so no chunk
  /// state is held.
  public consuming func finish() -> [UInt8] {
    switch scan {
    case .bytes, .csi, .escape, .introducer, .paste:
      return held
    case .message(let introducer):
      return introducer.bytes + message
    case .messageEscape(let introducer):
      return introducer.bytes + message + [Self.escape]
    case .skipping(let introducer):
      return introducer.bytes + [Self.semicolon]
    case .skippingEscape(let introducer):
      return introducer.bytes + [Self.semicolon, Self.escape]
    }
  }

  /// Reads the bytes from `start` that the decoder's place decides, giving where to go on.
  private mutating func take(
    _ bytes: Span<UInt8>, from start: Int, _ output: inout Output
  ) -> Int {
    switch scan {
    case .bytes:
      let end = bytes.firstIndex(from: start) { $0 == Self.escape }
      output.bytes.append(copying: bytes.extracting(start..<end))
      if end < bytes.count {
        held.append(Self.escape)
        scan = .escape
        return end + 1
      }
      return end
    case .paste where held.isEmpty:
      let end = bytes.firstIndex(from: start) { $0 == Self.escape }
      output.bytes.append(copying: bytes.extracting(start..<end))
      if end < bytes.count {
        held.append(Self.escape)
        return end + 1
      }
      return end
    case .paste:
      takeInPaste(bytes[start], &output)
      return start + 1
    case .csi, .escape, .introducer:
      return takeUndecided(bytes[start], &output) ? start + 1 : start
    case .message(let introducer):
      // Only the byte that passes the cap is looked for: a message past it is dropped, and
      // what follows is read once, in `.skipping`, from the byte after those looked at.
      let end = bytes.firstIndex(from: start, before: start + room + 1) {
        $0 == Self.escape || $0 == Self.bell
      }
      guard end - start <= room else {
        message = []
        scan = .skipping(introducer)
        return end
      }
      message.append(copying: bytes.extracting(start..<end))
      room -= end - start
      if end < bytes.count {
        if bytes[end] == Self.bell {
          complete(&output)
        } else {
          scan = .messageEscape(introducer)
        }
        return end + 1
      }
      return end
    case .messageEscape(let introducer):
      if bytes[start] == UInt8(ascii: "\\") {
        complete(&output)
        return start + 1
      }
      // An ESC that does not begin ST is the message's.
      guard room > 0 else {
        message = []
        scan = .skipping(introducer)
        return start
      }
      message.append(Self.escape)
      room -= 1
      scan = .message(introducer)
      return start
    case .skipping(let introducer):
      let end = bytes.firstIndex(from: start) {
        $0 == Self.escape || $0 == Self.bell
      }
      if end < bytes.count {
        scan = bytes[end] == Self.bell ? .bytes : .skippingEscape(introducer)
        return end + 1
      }
      return end
    case .skippingEscape(let introducer):
      if bytes[start] == UInt8(ascii: "\\") {
        scan = .bytes
        return start + 1
      }
      scan = .skipping(introducer)
      return start
    }
  }

  /// Reads `byte` after an undecided prefix; `false` when the prefix turned out to be
  /// other bytes and `byte` is still to be read.
  private mutating func takeUndecided(_ byte: UInt8, _ output: inout Output) -> Bool {
    switch scan {
    case .escape:
      switch byte {
      case UInt8(ascii: "_"):
        scan = .introducer(.apc)
      case UInt8(ascii: "]"):
        scan = .introducer(.osc)
      case UInt8(ascii: "["):
        scan = .csi
      default:
        // An ESC before anything else passes through alone.
        release(&output)
        return false
      }
      held.append(byte)
      return true
    case .introducer(let introducer):
      let expected = introducer.bytes
      guard byte == expected[held.count] else {
        release(&output)
        return false
      }
      held.append(byte)
      if held.count == expected.count {
        room = Self.messageLimit - held.count
        held.removeAll(keepingCapacity: true)
        scan = .message(introducer)
      }
      return true
    case .csi:
      switch byte {
      case 0x20...0x3F:
        held.append(byte)
        return true
      case 0x40...0x7E:
        held.append(byte)
        if Self.isDeviceAttributes(held) {
          var answer: [UInt8] = []
          swap(&answer, &held)
          scan = .bytes
          output.append(.deviceAttributes(answer))
        } else if held == Self.pasteStart {
          output.bytes.append(contentsOf: held)
          held.removeAll(keepingCapacity: true)
          scan = .paste
        } else {
          release(&output)
        }
        return true
      default:
        // Not a CSI byte: the sequence so far is other bytes.
        release(&output)
        return false
      }
    case .bytes, .message, .messageEscape, .paste, .skipping, .skippingEscape:
      return false
    }
  }

  /// Reads `byte` inside a paste once part of its end marker has arrived.
  private mutating func takeInPaste(_ byte: UInt8, _ output: inout Output) {
    if byte == Self.pasteEnd[held.count] {
      held.append(byte)
      if held.count == Self.pasteEnd.count {
        release(&output)
      }
      return
    }
    output.bytes.append(contentsOf: held)
    held.removeAll(keepingCapacity: true)
    // An `ESC` appears in the end marker only at its start.
    if byte == Self.escape {
      held.append(byte)
    } else {
      output.bytes.append(byte)
    }
  }

  /// Passes the held bytes through and goes back to reading other bytes.
  private mutating func release(_ output: inout Output) {
    output.bytes.append(contentsOf: held)
    held.removeAll(keepingCapacity: true)
    scan = .bytes
  }

  /// Reads the message just ended, then empties the buffer for the next one. The other
  /// bytes before a message end there, whether or not it gives an item.
  private mutating func complete(_ output: inout Output) {
    scan = .bytes
    output.flush()
    do {
      let span = message.span
      if let head = ProgramStreamDecoder.Head(span) {
        do {
          output.append(
            .message(
              try TerminalMessage(
                verb: head.verb, body: span.extracting(head.bodyStart...))
            ))
        } catch {
          output.append(.failure(.malformedBody(verb: head.verb, error)))
        }
      }
    }
    message.removeAll(keepingCapacity: true)
  }
}

#if compiler(>=6.4)
  extension TerminalStreamDecoder: Equatable {}
#endif
