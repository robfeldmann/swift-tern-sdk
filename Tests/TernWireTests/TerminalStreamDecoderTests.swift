import CustomDump
import TernComputeBound
import TernWire
import Testing

/// Reading a terminal's output as a program reads its pty, as `protocol/transport.md`
/// says: the terminal's messages taken out, DA1 answers reported, and every other byte
/// passed through unchanged.
@Suite(.timeLimit(.minutes(2)))
struct TerminalStreamDecoderTests {
  /// A small seeded generator (xorshift64*), so a failing stream can be replayed.
  private struct Generator {
    var state: UInt64

    mutating func next() -> UInt64 {
      state ^= state >> 12
      state ^= state << 25
      state ^= state >> 27
      return state &* 2_685_821_657_736_338_717
    }

    mutating func next(below bound: Int) -> Int {
      Int(next() % UInt64(bound))
    }
  }

  private static let ack = #"{"ev":"ack","sf":"s1","s":3}"#
  private static let answer = Array("\u{1B}[?62;52;c".utf8)

  /// The pieces arbitrary streams are made of: the bytes that begin, end and fill
  /// messages, DA1 answers and pastes, so that they meet in every order.
  private static let fragments: [[UInt8]] = [
    "\u{1B}", "_", "]", "[", "tsp;", "877;", "e;", "r;", "q;", ack, "{", "\u{07}", "\\",
    "?62;c", "?", "200~", "201~", "5522;", "a", ";", "c", "c=k;", "\u{9C}",
  ].map { Array($0.utf8) }

  private static func event(_ body: String) throws -> TerminalStreamDecoder.Item {
    .message(try TerminalMessage(verb: "e", body: Array(body.utf8)))
  }

  private static func apc(_ verb: String, _ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;\(verb);\(body)\u{1B}\\".utf8)
  }

  /// Feeds `input` cut at `cuts`, giving every item and what `finish` gives.
  private static func decode(
    _ input: [UInt8], cuts: [Int] = []
  ) -> (items: [TerminalStreamDecoder.Item], rest: [UInt8]) {
    var decoder = TerminalStreamDecoder()
    var items: [TerminalStreamDecoder.Item] = []
    var start = 0
    for end in cuts + [input.count] {
      items += decoder.feed(input.span.extracting(start..<end))
      start = end
    }
    return (items, decoder.finish())
  }

  /// The items with the other bytes of neighbouring items joined, so that two ways of
  /// cutting a stream compare.
  private static func joined(
    _ items: [TerminalStreamDecoder.Item]
  ) -> [TerminalStreamDecoder.Item] {
    var result: [TerminalStreamDecoder.Item] = []
    for item in items {
      if case .bytes(let bytes) = item, case .bytes(let before) = result.last {
        result[result.count - 1] = .bytes(before + bytes)
      } else {
        result.append(item)
      }
    }
    return result
  }

  /// The bytes the items pass through, DA1 answers included.
  private static func passed(_ items: [TerminalStreamDecoder.Item]) -> [UInt8] {
    items.flatMap { item -> [UInt8] in
      switch item {
      case .bytes(let bytes), .deviceAttributes(let bytes):
        bytes
      case .failure, .message:
        []
      }
    }
  }

  /// Where the message at `start` of `input` ends, after its terminator, or the input's end
  /// when it has none; `nil` when no message starts there.
  private static func messageEnd(_ input: ArraySlice<UInt8>, at start: Int) -> Int? {
    let introducers = [Array("\u{1B}_tsp;".utf8), Array("\u{1B}]877;tsp;".utf8)]
    guard let introducer = introducers.first(where: { input[start...].starts(with: $0) })
    else {
      return nil
    }
    var index = start + introducer.count
    while index < input.endIndex {
      if input[index] == 0x07 {
        return index + 1
      }
      if input[index] == 0x1B, index + 1 < input.endIndex,
        input[index + 1] == UInt8(ascii: "\\")
      {
        return index + 2
      }
      index += 1
    }
    return input.endIndex
  }

  /// Whether the bytes passed through and the messages taken out add up to `input`: each
  /// run of passed bytes is the input's next bytes, and what lies between two runs is
  /// whole messages, from introducer to terminator, as many as the items taken out or
  /// more (a message with no verb is dropped silently).
  private static func addsUp(
    _ input: [UInt8], _ items: [TerminalStreamDecoder.Item], rest: [UInt8]
  ) -> Bool {
    var runs: [[UInt8]] = items.compactMap { item in
      switch item {
      case .bytes(let bytes), .deviceAttributes(let bytes):
        bytes
      case .failure, .message:
        nil
      }
    }
    runs.append(rest)
    let slice = input[...]
    var cursor = 0
    var taken = 0
    for run in runs where !run.isEmpty {
      while !slice[cursor...].starts(with: run) {
        guard let end = messageEnd(slice, at: cursor) else {
          return false
        }
        cursor = end
        taken += 1
      }
      cursor += run.count
    }
    while cursor < input.count {
      guard let end = messageEnd(slice, at: cursor) else {
        return false
      }
      cursor = end
      taken += 1
    }
    let takenOut = items.count {
      switch $0 {
      case .failure, .message:
        true
      case .bytes, .deviceAttributes:
        false
      }
    }
    return takenOut <= taken
  }

  // MARK: - Messages, DA1 answers and other bytes

  @Test
  func `a message between keys comes out between them`() throws {
    let input = Array("x".utf8) + Self.apc("e", Self.ack) + Array("y".utf8)

    expectNoDifference(
      Self.decode(input).items,
      [.bytes(Array("x".utf8)), try Self.event(Self.ack), .bytes(Array("y".utf8))])
  }

  @Test
  func `keys before and after an event pass through for the key decoder`() throws {
    let input = Array("a".utf8) + Self.apc("e", Self.ack) + Array("\u{1B}[1;5C".utf8)

    expectNoDifference(
      Self.decode(input).items,
      [
        .bytes(Array("a".utf8)), try Self.event(Self.ack),
        .bytes(Array("\u{1B}[1;5C".utf8)),
      ])
  }

  @Test
  func `a DA1 answer split across feeds is reported once and passed through`() {
    let input = Array("a".utf8) + Self.answer + Array("b".utf8)
    for cut in 1..<input.count {
      expectNoDifference(
        Self.joined(Self.decode(input, cuts: [cut]).items),
        [
          .bytes(Array("a".utf8)), .deviceAttributes(Self.answer),
          .bytes(Array("b".utf8)),
        ],
        "cut at \(cut)")
    }
  }

  @Test
  func `a CSI that is not a DA1 answer passes through as other bytes`() {
    for sequence in ["\u{1B}[?62 c", "\u{1B}[>0;95;0c", "\u{1B}[62c", "\u{1B}[?1;2u"] {
      let input = Array(sequence.utf8)

      expectNoDifference(Self.decode(input).items, [.bytes(input)], "\(sequence)")
    }
  }

  @Test
  func `a body that cannot be read is a failure and an unknown verb is kept`() throws {
    let input = Self.apc("e", "[1]") + Self.apc("later", #"{"x":1}"#)
    let items = Self.decode(input).items

    #expect(items.count == 2)
    guard case .failure(.malformedBody(verb: "e", _)) = items.first else {
      Issue.record("\(items) does not start with a failure")
      return
    }
    expectNoDifference(
      items.last,
      .message(try TerminalMessage(verb: "later", body: Array(#"{"x":1}"#.utf8))))
  }

  // MARK: - OSC 877 through a ConPTY

  @Test
  func `OSC 877 ended by BEL or by ST reads as the same message in APC`() throws {
    // A ConPTY's terminal writes the C1 code points in a body as their JSON escapes.
    let body = #"{"ev":"ack","sf":"s1","s":3,"t":"a\u009cb"}"#
    let expected = Self.decode(Self.apc("e", body)).items
    #expect(expected == [try Self.event(body)])

    for end in ["\u{07}", "\u{1B}\\"] {
      let input = Array("\u{1B}]877;tsp;e;\(body)\(end)".utf8)
      for cut in 0...input.count {
        expectNoDifference(
          Self.decode(input, cuts: [cut]).items, expected, "end \(end.utf8), cut \(cut)")
      }
    }
  }

  @Test
  func `a raw U+009C in a body is the message's, in APC and in OSC 877`() throws {
    // U+009C is ST as a C1 code point; written as UTF-8 (`C2 9C`) it ends nothing.
    let body = "{\"ev\":\"ack\",\"sf\":\"s1\",\"s\":3,\"t\":\"a\u{9C}b\"}"
    #expect(Array(body.utf8).contains(0x9C))
    let expected = [try Self.event(body)]
    let inputs = [
      Self.apc("e", body), Array("\u{1B}]877;tsp;e;\(body)\u{07}".utf8),
      Array("\u{1B}]877;tsp;e;\(body)\u{1B}\\".utf8),
    ]
    for input in inputs {
      for cut in 0...input.count {
        expectNoDifference(Self.decode(input, cuts: [cut]).items, expected, "cut \(cut)")
      }
    }
  }

  // MARK: - Clipboard packets and pastes

  @Test
  func `a clipboard packet split across feeds passes through whole and in order`() {
    let input = Array("a\u{1B}]5522;type=read;Zm9v\u{1B}\\b".utf8)
    let decoded = Self.decode(input, cuts: [5])

    #expect(Self.passed(decoded.items) == input)
    #expect(decoded.items.allSatisfy { if case .bytes = $0 { true } else { false } })
  }

  @Test
  func `a clipboard packet inside a paste passes through as the paste's bytes`() {
    let input = Array("\u{1B}[200~\u{1B}]5522;x\u{07}\u{1B}[201~".utf8)

    expectNoDifference(Self.decode(input).items, [.bytes(input)])
  }

  @Test
  func `a paste that holds a whole message and a DA1 answer passes them through unread`()
    throws
  {
    let pasted =
      Array("\u{1B}[200~".utf8) + Self.apc("e", Self.ack)
      + Array("\u{1B}]877;tsp;e;\(Self.ack)\u{07}".utf8) + Self.answer
      + Array("\u{1B}[201~".utf8)
    let input = pasted + Self.apc("e", Self.ack)
    for cut in 0...input.count {
      expectNoDifference(
        Self.joined(Self.decode(input, cuts: [cut]).items),
        [.bytes(pasted), try Self.event(Self.ack)], "cut at \(cut)")
    }
  }

  @Test
  func `a paste's partial end marker stays held through a flush`() {
    let pasteEnd = Array("\u{1B}[201~".utf8)
    let pasted = Array("\u{1B}[200~\u{1B}_tsp;e;{\"ev\":\"forged\"}\u{07}".utf8)
    let real = Array("\u{1B}_tsp;e;{\"ev\":\"real\"}\u{07}".utf8)
    for split in 0..<pasteEnd.count {
      var decoder = TerminalStreamDecoder()
      var items = decoder.feed(pasted + pasteEnd[..<split])
      let holds = decoder.hasUndecidedBytes
      #expect(!holds)
      #expect(decoder.flush().isEmpty)
      items += decoder.feed(Array(pasteEnd[split...]) + real)
      let events = items.compactMap { item -> TerminalMessage? in
        if case .message(let message) = item { message } else { nil }
      }

      #expect(Self.passed(items) == pasted + pasteEnd, "split \(split)")
      #expect(events.map(\.verb) == ["e"], "split \(split)")
      #expect(events.first?.encodedBody() == Array(#"{"ev":"real"}"#.utf8))
    }
  }

  @Test
  func `a paste's partial end marker waits for the rest of it`() {
    var decoder = TerminalStreamDecoder()
    let first = decoder.feed(Array("\u{1B}[200~ab\u{1B}_tsp;e;{}\u{1B}\\\u{1B}[20".utf8))
    let second = decoder.feed(Array("1~\u{1B}_tsp;e;{\"ev\":\"ack\"}\u{1B}\\".utf8))

    #expect(Self.passed(first) == Array("\u{1B}[200~ab\u{1B}_tsp;e;{}\u{1B}\\".utf8))
    #expect(second.first == .bytes(Array("\u{1B}[201~".utf8)))
  }

  @Test
  func `an ESC after a partial end marker may begin the paste's end`() throws {
    let pasted = Array("\u{1B}[200~ab\u{1B}[20\u{1B}[201~".utf8)
    let input = pasted + Self.apc("e", Self.ack)
    for cut in 0...input.count {
      expectNoDifference(
        Self.joined(Self.decode(input, cuts: [cut]).items),
        [.bytes(pasted), try Self.event(Self.ack)], "cut at \(cut)")
    }
  }

  // MARK: - The size cap

  @Test(.computeBound)
  func `a message over the cap is dropped whole however it is cut`() {
    let input =
      Array("\u{1B}_tsp;e;{\"ev\":\"future\",\"text\":\"".utf8)
      + [UInt8](repeating: UInt8(ascii: "x"), count: TerminalStreamDecoder.messageLimit)
      + Array("\"}\u{1B}\\q".utf8)
    for cut in [0, TerminalStreamDecoder.messageLimit + 1] {
      #expect(Self.decode(input, cuts: [cut]).items == [.bytes(Array("q".utf8))])
    }
  }

  @Test(.computeBound)
  func `what follows a message dropped for its size is read`() {
    var decoder = TerminalStreamDecoder()
    var items = decoder.feed(
      Array("\u{1B}_tsp;e;".utf8)
        + [UInt8](repeating: UInt8(ascii: "x"), count: TerminalStreamDecoder.messageLimit)
    )
    items += decoder.feed(Array("yyyyyyyyyy\u{1B}\\ok\u{1B}[?1c".utf8))

    #expect(
      items == [.bytes(Array("ok".utf8)), .deviceAttributes(Array("\u{1B}[?1c".utf8))])
  }

  /// An `ESC` that ends nothing, before the terminator of a message dropped for its size,
  /// leaves the next byte to be read: here a second `ESC` that begins ST, or a BEL.
  @Test(.serialized, .computeBound, arguments: ["\u{1B}\u{1B}\\", "\u{1B}\u{07}"])
  func `a dropped message ended after a stray ESC lets the next message be read`(
    end: String
  ) throws {
    let head = Array("\u{1B}_tsp;e;".utf8)
    let input =
      head
      + [UInt8](repeating: UInt8(ascii: "x"), count: TerminalStreamDecoder.messageLimit)
      + Array(end.utf8) + Self.apc("e", Self.ack)
    let strayEscape = head.count + TerminalStreamDecoder.messageLimit
    for cuts in [[], [strayEscape + 1], [strayEscape + 1, strayEscape + 2]] {
      #expect(
        Self.decode(input, cuts: cuts).items == [try Self.event(Self.ack)], "\(cuts)")
    }
  }

  @Test(.computeBound)
  func `a message whose bytes reach the cap exactly is read`() throws {
    let head = Array("\u{1B}_tsp;e;{\"ev\":\"big\"".utf8)
    let spaces = TerminalStreamDecoder.messageLimit - head.count - 1
    let body =
      Array("{\"ev\":\"big\"".utf8) + [UInt8](repeating: UInt8(ascii: " "), count: spaces)
      + Array("}".utf8)
    let input =
      head + [UInt8](repeating: UInt8(ascii: " "), count: spaces) + Array("}\u{07}".utf8)

    #expect(
      Self.decode(input).items == [.message(try TerminalMessage(verb: "e", body: body))])
  }

  // MARK: - Undecided prefixes

  @Test
  func `an undecided prefix is held until more bytes decide it or a flush gives it`() {
    var decoder = TerminalStreamDecoder()
    var holds = decoder.hasUndecidedBytes
    #expect(!holds)

    var items = decoder.feed(Array("a\u{1B}".utf8))
    holds = decoder.hasUndecidedBytes
    #expect(items == [.bytes(Array("a".utf8))])
    #expect(holds)
    items = decoder.feed(Array("[A".utf8))
    holds = decoder.hasUndecidedBytes
    #expect(items == [.bytes(Array("\u{1B}[A".utf8))])
    #expect(!holds)

    for prefix in ["\u{1B}", "\u{1B}_ts", "\u{1B}]877;ts", "\u{1B}[?62;5", "\u{1B}[20"] {
      items = decoder.feed(Array(prefix.utf8))
      holds = decoder.hasUndecidedBytes
      let flushed = decoder.flush()
      let holdsAfter = decoder.hasUndecidedBytes
      #expect(items.isEmpty, "\(prefix.utf8)")
      #expect(holds, "\(prefix.utf8)")
      #expect(flushed == Array(prefix.utf8))
      #expect(!holdsAfter)
    }

    // A message begun is no prefix: a flush leaves it held, to be read when it ends.
    items = decoder.feed(Array("\u{1B}_tsp;e;{\"ev\":".utf8))
    holds = decoder.hasUndecidedBytes
    let flushed = decoder.flush()
    #expect(items.isEmpty)
    #expect(!holds)
    #expect(flushed.isEmpty)
    items = decoder.feed(Array("\"ack\",\"sf\":\"s1\",\"s\":3}\u{1B}\\".utf8))
    #expect(items.count == 1)
  }

  // MARK: - Finishing a stream

  @Test(arguments: [
    "", "a", "\u{1B}", "\u{1B}_ts", "\u{1B}]877;ts", "\u{1B}[?62;5", "\u{1B}[20",
    "\u{1B}[200~ab\u{1B}[20", "\u{1B}_tsp;", "\u{1B}]877;tsp;", "\u{1B}_tsp;e;{\"ev\":",
    "\u{1B}_tsp;e;{\"ev\":\u{1B}", "\u{1B}]877;tsp;e;{\"ev\":\"a\u{1B}",
    "\u{1B}_tsp;e;\u{1B}\u{1B}",
  ])
  func `finish gives the bytes of a message not yet ended as the terminal wrote them`(
    prefix: String
  ) {
    var decoder = TerminalStreamDecoder()
    let items = decoder.feed(Array(prefix.utf8))

    #expect(Self.passed(items) + decoder.finish() == Array(prefix.utf8))
  }

  @Test(arguments: [
    ("\u{1B}_tsp;", "\u{1B}\\"), ("\u{1B}_tsp;", "\u{07}"),
    ("\u{1B}]877;tsp;", "\u{1B}\\"), ("\u{1B}]877;tsp;", "\u{07}"),
  ])
  func
    `a decoder that read the bytes passed through and finish's reads on as the old one`(
      introducer: String, end: String
    )
  {
    func message(_ verb: String, _ body: String) -> [UInt8] {
      Array("\(introducer)\(verb);\(body)\(end)".utf8)
    }
    let input =
      Array("ab\u{1B}[A".utf8) + message("e", Self.ack) + Array("c".utf8) + Self.answer
      + Array("\u{1B}[200~a".utf8) + message("e", Self.ack) + Array("b\u{1B}[201~".utf8)
      + message("later", "x\u{1B}y\u{1B}\u{1B}z") + Array("d".utf8)
    let whole = Self.decode(input)
    #expect(whole.items.count >= 6)

    for cut in 0...input.count {
      var first = TerminalStreamDecoder()
      var items = first.feed(Array(input[..<cut]))
      var second = TerminalStreamDecoder()
      // What the first passed through is read again, and its items are not new.
      _ = second.feed(Self.passed(items))
      items += second.feed(first.finish() + Array(input[cut...]))

      expectNoDifference(Self.joined(items), Self.joined(whole.items), "cut at \(cut)")
      #expect(second.finish() == whole.rest, "cut at \(cut)")
    }
  }

  @Test(.serialized, .computeBound, arguments: ["\u{1B}_tsp;", "\u{1B}]877;tsp;"])
  func `finish gives a message dropped for its size as an introducer with no verb`(
    introducer: String
  ) {
    let dropped =
      Array(introducer.utf8)
      + [UInt8](repeating: UInt8(ascii: "x"), count: TerminalStreamDecoder.messageLimit)
    for pending in ["", "\u{1B}"] {
      var first = TerminalStreamDecoder()
      #expect(first.feed(dropped + Array(pending.utf8)).isEmpty)
      let given = first.finish()
      #expect(
        given == Array((introducer + ";" + pending).utf8), "pending \(pending.utf8)")

      // The rest of the message is inside a string, and the new decoder drops it
      // silently, as the old one did; what follows it is read.
      var second = TerminalStreamDecoder()
      let rest = pending.isEmpty ? "yy\u{1B}\\" : "\\"
      let items = second.feed(given + Array((rest + "ok\u{1B}[?1c").utf8))
      #expect(
        items == [.bytes(Array("ok".utf8)), .deviceAttributes(Array("\u{1B}[?1c".utf8))])
    }
  }

  // MARK: - Arbitrary bytes

  @Test(arguments: 0..<4)
  func `arbitrary bytes pass through or come out as whole messages however they are cut`(
    seed: UInt64
  ) {
    var generator = Generator(state: 0x9E37_79B9_7F4A_7C15 &+ seed)
    for _ in 0..<150 {
      var input: [UInt8] = []
      for _ in 0..<generator.next(below: 48) {
        if generator.next(below: 4) == 0 {
          input.append(UInt8(truncatingIfNeeded: generator.next()))
        } else {
          input += Self.fragments[generator.next(below: Self.fragments.count)]
        }
      }
      let whole = Self.decode(input)
      #expect(Self.addsUp(input, whole.items, rest: whole.rest), "\(input)")

      let everyByte = Self.decode(input, cuts: input.indices.dropFirst().map(\.self))
      var random: [Int] = []
      for index in input.indices.dropFirst() where generator.next(below: 3) == 0 {
        random.append(index)
      }
      for (name, cut) in [
        ("every byte", everyByte), ("random", Self.decode(input, cuts: random)),
      ] {
        #expect(Self.joined(cut.items) == Self.joined(whole.items), "\(name): \(input)")
        #expect(cut.rest == whole.rest, "\(name): \(input)")
      }
    }
  }
}
