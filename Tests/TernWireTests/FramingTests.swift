import CustomDump
import TernComputeBound
import TernWire
import Testing

/// Reading a program's stream as `protocol/transport.md` says, and writing a terminal's
/// messages. Every input is fed whole, one byte at a time and in random pieces, and must
/// give the same items each way.
@Suite(.timeLimit(.minutes(1)))
struct FramingTests {
  /// How a chunked message dropped for its size ends.
  enum OversizedEnd: CaseIterable, Sendable {
    case interrupted
    case lastChunk
    case timedOut
  }

  private static let escape: UInt8 = 0x1B
  private static let close = #"{"id":"s1"}"#
  private static let frame =
    #"{"sf":"s1","s":1,"ops":[["text","a","append","k=v; x=1;y"]]}"#

  private static let oversizedPiece = [UInt8](
    repeating: UInt8(ascii: "A"), count: 200_000)

  /// The chunks of one message that pass its limit, built once for the three ends.
  private static let oversizedChunks: [UInt8] = {
    var chunks: [UInt8] = []
    for _ in 0..<(TSPProtocol.joinedMessageLimit / oversizedPiece.count + 4) {
      chunks += Stream.message(Array("b;c=big;m=1;".utf8) + oversizedPiece)
    }
    return chunks
  }()

  /// The items `bytes` gives, the same however it is cut into pieces.
  private static func decode(_ bytes: [UInt8]) -> [ProgramStreamDecoder.Item] {
    let whole = Stream.decode(bytes, in: .whole)
    for pieces in [Pieces.bytes, .random(seed: 7), .random(seed: 8)] {
      expectNoDifference(Stream.decode(bytes, in: pieces), whole, "\(pieces)")
    }
    return whole
  }

  private static func program(
    _ verb: String, _ body: String, parameters: [Parameter] = []
  ) throws -> ProgramStreamDecoder.Item {
    .message(
      try ProgramMessage(verb: verb, parameters: parameters, body: Array(body.utf8)))
  }

  // MARK: - Messages and other bytes

  @Test
  func `bytes before, between and after messages come out unchanged and in order`() throws
  {
    let before = Array("before \u{1B}[31m".utf8)
    let between = Array("\u{1B}]0;title\u{07}between\r\n".utf8)
    let after = Array("\u{1B}[0m after".utf8)
    let bytes =
      before + Stream.message("x;\(Self.close)") + between
      + Stream.message("f;\(Self.frame)") + after

    expectNoDifference(
      Self.decode(bytes),
      [
        .bytes(before), try Self.program("x", Self.close), .bytes(between),
        try Self.program("f", Self.frame), .bytes(after),
      ])
  }

  @Test
  func `an APC string that is not the protocol's passes through unchanged`() {
    let bytes = Array("\u{1B}_Gi=31,a=q;AAAA\u{1B}\\\u{1B}_tsx\u{1B}_ts".utf8) + [0x41]

    expectNoDifference(Self.decode(bytes), [.bytes(bytes)])
  }

  @Test
  func `bytes that may begin a message are held until the stream shows they do not`() {
    var decoder = ProgramStreamDecoder()

    expectNoDifference(decoder.feed(Array("a\u{1B}".utf8)), [.bytes(Array("a".utf8))])
    expectNoDifference(decoder.feed(Array("_ts".utf8)), [])
    expectNoDifference(decoder.feed(Array("x".utf8)), [.bytes(Array("\u{1B}_tsx".utf8))])
    expectNoDifference(decoder.feed(Array("\u{1B}_t".utf8)), [])
    #expect(decoder.finish() == Array("\u{1B}_t".utf8))
  }

  @Test
  func `an escape before a message passes through and the message still reads`() throws {
    let bytes = [Self.escape] + Stream.message("x;\(Self.close)")

    expectNoDifference(
      Self.decode(bytes), [.bytes([Self.escape]), try Self.program("x", Self.close)])
  }

  // MARK: - Parameters

  @Test
  func `a JSON body holding semicolons and equals signs stays whole`() throws {
    let query = #"{"q":"hello","v":[1],"app":"a=1;b=2;"}"#
    let bytes = Stream.message("f;\(Self.frame)") + Stream.message("q;\(query)")

    expectNoDifference(
      Self.decode(bytes),
      [try Self.program("f", Self.frame), try Self.program("q", query)])
  }

  @Test
  func `parameters are the key=value segments that another semicolon follows`() {
    let bytes =
      Stream.message("t;a=1;b-_9=x=y;e=;rest;more")
      + Stream.message("t;a=1") + Stream.message("t;k=a b;body") + Stream.message("t")

    expectNoDifference(
      Self.decode(bytes),
      [
        .message(
          .other(
            UnknownMessage(
              verb: "t",
              parameters: [
                Parameter(key: "a", value: "1"), Parameter(key: "b-_9", value: "x=y"),
                Parameter(key: "e", value: ""),
              ],
              body: Array("rest;more".utf8)))),
        .message(.other(UnknownMessage(verb: "t", body: Array("a=1".utf8)))),
        .message(.other(UnknownMessage(verb: "t", body: Array("k=a b;body".utf8)))),
        .message(.other(UnknownMessage(verb: "t", body: []))),
      ])
  }

  @Test
  func `a blob reads its mime parameter and base64 body`() {
    let bytes = Stream.message("b;mime=image/png;aGk=")

    expectNoDifference(
      Self.decode(bytes),
      [.message(.blob(Blob(mime: "image/png", bytes: Array("hi".utf8))))])
  }

  @Test
  func `the chunking parameters are the framing's, never the message's`() {
    let bytes = Stream.message("t;m=1;x=2;body") + Stream.message("t;c=k1;x=3;whole")

    expectNoDifference(
      Self.decode(bytes),
      [
        .message(
          .other(
            UnknownMessage(
              verb: "t", parameters: [Parameter(key: "x", value: "2")],
              body: Array("body".utf8)))),
        .message(
          .other(
            UnknownMessage(
              verb: "t", parameters: [Parameter(key: "x", value: "3")],
              body: Array("whole".utf8)))),
      ])
  }

  @Test
  func `a message with no verb gives nothing`() {
    let bytes = Stream.message("") + Stream.message(";{}") + Stream.message([0xFF, 0x3B])

    expectNoDifference(Self.decode(bytes), [])
  }

  // MARK: - Chunks

  @Test
  func `a body cut into chunks as the reference cuts it joins to the original`() throws {
    var operations: [String] = []
    for index in 0..<40 {
      operations.append(#"["text","t\#(index)","append","é😀 k\#(index)=v;x=1;"]"#)
    }
    let body = #"{"sf":"s1","s":3,"ops":["# + operations.joined(separator: ",") + "]}"
    let bytes = Stream.chunked("f", Array(body.utf8), limit: 16)

    #expect(Stream.messageStrings(bytes) > 100)
    expectNoDifference(Self.decode(bytes), [try Self.program("f", body)])
  }

  @Test
  func `a chunk may end inside a UTF-8 character`() throws {
    let body = Array(#"{"sf":"s1","s":1,"ops":[["text","a","append","😀"]]}"#.utf8)
    let split = try #require(body.firstIndex(of: 0xF0)) + 2
    let bytes =
      Stream.message(Array("f;c=u;m=1;".utf8) + body[..<split])
      + Stream.message(Array("f;c=u;".utf8) + body[split...])

    expectNoDifference(
      Self.decode(bytes),
      [.message(try ProgramMessage(verb: "f", parameters: [], body: body))])
  }

  @Test
  func `a chunked message keeps its first chunk's other parameters`() {
    let bytes =
      Stream.chunked(
        "b", Array("aGVsbG8sIHdvcmxk".utf8), limit: 4, chunk: "z",
        parameters: "mime=text/plain;")
      + Stream.message("b;c=q;m=1;mime=a/b;aGk=") + Stream.message("b;c=q;mime=c/d;")

    expectNoDifference(
      Self.decode(bytes),
      [
        .message(.blob(Blob(mime: "text/plain", bytes: Array("hello, world".utf8)))),
        .message(.blob(Blob(mime: "a/b", bytes: Array("hi".utf8)))),
      ])
  }

  @Test
  func `a chunk leading with a parameter-shaped segment loses it, as the reference says`()
  {
    let bytes = Stream.message("t;c=k;m=1;ab") + Stream.message("t;c=k;x=1;cd")

    expectNoDifference(
      Self.decode(bytes),
      [.message(.other(UnknownMessage(verb: "t", body: Array("abcd".utf8))))])
  }

  @Test
  func `other bytes between chunks pass through without interrupting them`() throws {
    let bytes =
      Stream.message(#"x;c=k;m=1;{"id""#) + Array("text".utf8)
      + Stream.message(#"x;c=k;:"s1"}"#)

    expectNoDifference(
      Self.decode(bytes), [.bytes(Array("text".utf8)), try Self.program("x", Self.close)])
  }

  // MARK: - What does not stop the stream

  @Test
  func `a body that is not JSON gives a failure and the stream goes on`() throws {
    let bytes =
      Stream.message("f;{oops") + Stream.message("b;mime=image/png;@@@@")
      + Stream.message("x;\(Self.close)")
    let notJSON: WireError
    do {
      _ = try ProgramMessage(verb: "f", parameters: [], body: Array("{oops".utf8))
      Issue.record("{oops reads as JSON")
      return
    } catch {
      notJSON = error
    }

    let items = Self.decode(bytes)

    expectNoDifference(
      items,
      [
        .failure(.malformedBody(verb: "f", notJSON)),
        .failure(.malformedBody(verb: "b", .invalidBase64)),
        try Self.program("x", Self.close),
      ])
    #expect(
      "\(FramingError.malformedBody(verb: "b", .invalidBase64))"
        == "malformed b body: invalid base64")
    #expect(
      "\(FramingError.malformedBody(verb: "f", notJSON))".hasPrefix("malformed f body: "))
  }

  @Test
  func `an unknown verb is a message, not a failure`() {
    expectNoDifference(
      Self.decode(Stream.message("z;k=v;anything")),
      [
        .message(
          .other(
            UnknownMessage(
              verb: "z", parameters: [Parameter(key: "k", value: "v")],
              body: Array("anything".utf8))))
      ])
  }

  @Test(arguments: [
    ("no c", "x", "x;\(close)", close),
    ("another c", "f", #"f;c=k8;\#(frame)"#, frame),
    ("another verb", "x", #"x;c=k7;\#(close)"#, close),
  ])
  func `an interrupted chunked message is dropped and the interrupting one still reads`(
    _ interruption: String, _ verb: String, _ inner: String, _ body: String
  ) throws {
    let bytes = Stream.message(#"f;c=k7;m=1;{"sf":"s1","#) + Stream.message(inner)

    expectNoDifference(
      Self.decode(bytes),
      [
        .failure(.chunksDropped(verb: "f", chunk: "k7", reason: .interrupted)),
        try Self.program(verb, body),
      ],
      "\(interruption)")
  }

  @Test
  func `a dropped chunked message is reported in the reference's words`() {
    #expect(
      "\(FramingError.chunksDropped(verb: "f", chunk: "k7", reason: .interrupted))"
        == "chunked f message c=k7 dropped: interrupted")
    #expect(
      "\(FramingError.chunksDropped(verb: "b", chunk: "k7", reason: .timedOut))"
        == "chunked b message c=k7 dropped: timed out")
    #expect(
      "\(FramingError.chunksDropped(verb: "b", chunk: "k7", reason: .overLimit(25_165_824)))"
        == "chunked b message c=k7 dropped: over 25165824 bytes")
  }

  @Test
  func `a chunk with another chunk id starts its own chunked message`() throws {
    let bytes =
      Stream.message(#"f;c=k7;m=1;{"sf":"s1","#) + Stream.message(#"x;c=k8;m=1;{"id""#)
      + Stream.message(#"x;c=k8;:"s1"}"#)

    expectNoDifference(
      Self.decode(bytes),
      [
        .failure(.chunksDropped(verb: "f", chunk: "k7", reason: .interrupted)),
        try Self.program("x", Self.close),
      ])
  }

  @Test
  func `a chunked message waiting past the timeout is dropped`() {
    var decoder = ProgramStreamDecoder()
    #expect(decoder.timeOut() == nil)

    _ = decoder.feed(Stream.message(#"f;c=k7;m=1;{"sf":"s1","#))

    let joining = decoder.isJoiningChunks
    #expect(joining)
    #expect(
      decoder.timeOut() == .chunksDropped(verb: "f", chunk: "k7", reason: .timedOut))
    let stillJoining = decoder.isJoiningChunks
    #expect(!stillJoining)
    #expect(decoder.timeOut() == nil)
  }

  @Test
  func `every chunk counts, so the owner restarts its timer only when one arrives`() {
    var decoder = ProgramStreamDecoder()
    let atStart = decoder.chunksRead

    _ = decoder.feed(Stream.message(#"f;c=k7;m=1;{"sf":"s1","#))
    let afterFirst = decoder.chunksRead
    _ = decoder.feed(Stream.message(#"f;c=k7;m=1;"s":1,"#))
    let afterSecond = decoder.chunksRead
    _ = decoder.feed(Array("other bytes, and no chunk\u{1B}[0m".utf8))
    let afterOther = decoder.chunksRead

    #expect([atStart, afterFirst, afterSecond, afterOther] == [0, 1, 2, 2])
    #expect(
      decoder.timeOut() == .chunksDropped(verb: "f", chunk: "k7", reason: .timedOut))
    _ = decoder.feed(Stream.message(#"f;c=k8;m=1;{"#))
    let afterAnother = decoder.chunksRead
    #expect(afterAnother == 3)
  }

  @Test(.serialized, .computeBound, arguments: OversizedEnd.allCases)
  func `a chunked message past its limit is dropped once and its other chunks skipped`(
    end: OversizedEnd
  ) throws {
    let piece = Self.oversizedPiece
    let oversized = Self.oversizedChunks
    let close = Stream.message("x;\(Self.close)")
    let dropped = ProgramStreamDecoder.Item.failure(
      .chunksDropped(
        verb: "b", chunk: "big", reason: .overLimit(TSPProtocol.joinedMessageLimit)))
    var decoder = ProgramStreamDecoder()

    expectNoDifference(decoder.feed(oversized), [dropped])
    switch end {
    case .interrupted:
      // Another message ends the skipping with no second failure, and still reads.
      expectNoDifference(decoder.feed(close), [try Self.program("x", Self.close)])
    case .lastChunk:
      // The last chunk ends the skipping on its own, and the next message reads.
      expectNoDifference(decoder.feed(Stream.message(Array("b;c=big;".utf8) + piece)), [])
      let stillJoining = decoder.isJoiningChunks
      #expect(!stillJoining)
      expectNoDifference(decoder.feed(close), [try Self.program("x", Self.close)])
    case .timedOut:
      // The timeout ends the skipping with no second failure.
      #expect(decoder.timeOut() == nil)
      let stillJoining = decoder.isJoiningChunks
      #expect(!stillJoining)
    }
  }

  @Test
  func `RIS drops a chunked message silently`() throws {
    let bytes =
      Stream.message(#"f;c=k7;m=1;{"sf":"s1","#) + Array("\u{1B}c".utf8)
      + Stream.message("x;\(Self.close)")

    expectNoDifference(
      Self.decode(bytes),
      [.bytes(Array("\u{1B}c".utf8)), try Self.program("x", Self.close)])
  }

  @Test(.computeBound)
  func `a message string at the string limit reads`() {
    let body = [UInt8](
      repeating: UInt8(ascii: "a"), count: TSPProtocol.stringLimit - "tsp;t;".utf8.count)

    expectNoDifference(
      Self.decode(Stream.message(Array("t;".utf8) + body)),
      [.message(.other(UnknownMessage(verb: "t", body: body)))])
  }

  @Test(.computeBound)
  func `a message string past the string limit is abandoned and the rest is other bytes`()
  {
    let body = [UInt8](
      repeating: UInt8(ascii: "a"),
      count: TSPProtocol.stringLimit - "tsp;t;".utf8.count + 5)

    expectNoDifference(
      Self.decode(Stream.message(Array("t;".utf8) + body)),
      [.bytes(Array("aaaaa\u{1B}\\".utf8))])
  }

  @Test
  func `an escape inside a message abandons it and starts what follows`() throws {
    let bytes =
      Array(#"\#u{1B}_tsp;f;{"sf"\#u{1B}[31m red"#.utf8)
      + Array(#"\#u{1B}_tsp;f;{\#u{1B}_tsp;x;{"id":"s1"}\#u{1B}\"#.utf8)

    expectNoDifference(
      Self.decode(bytes),
      [.bytes(Array("\u{1B}[31m red".utf8)), try Self.program("x", Self.close)])
  }

  @Test
  func `a message that ends at BEL reads like one that ends at ST`() throws {
    let bytes = Array("\u{1B}_tsp;x;\(Self.close)\u{07}after".utf8)

    expectNoDifference(
      Self.decode(bytes),
      [try Self.program("x", Self.close), .bytes(Array("after".utf8))])
  }

  // MARK: - A terminal's messages

  @Test
  func `an encoded event equals the reference's example`() throws {
    // `protocol/documents.md` and `protocol/index.md`.
    let examples: [(TerminalMessage, String)] = [
      (
        .event(
          .error(
            ErrorEvent(surface: "s1", sequence: 2, operation: 1, message: "unknown id t7")
          )),
        #"{"ev":"error","sf":"s1","s":2,"op":1,"msg":"unknown id t7"}"#
      ),
      (
        .event(.ack(AckEvent(surface: "pick", sequence: 1))),
        #"{"ev":"ack","sf":"pick","s":1}"#
      ),
      (
        .reply(.blobs(BlobsReply(have: ["9f86d0…"]))),
        #"{"r":"blobs","have":["9f86d0…"]}"#
      ),
    ]
    for (message, body) in examples {
      let encoded = message.encoded()
      let head = Array("\u{1B}_tsp;\(message.verb);".utf8)
      let tail = Array("\u{1B}\\".utf8)

      #expect(encoded.starts(with: head))
      #expect(encoded.suffix(2).elementsEqual(tail))
      #expect(
        try JSONValue(parsing: Array(encoded.dropFirst(head.count).dropLast(tail.count)))
          == JSONValue(parsing: Array(body.utf8)))
    }
  }

  @Test
  func `an encoded event never holds the escape that would end it`() {
    let event = TerminalMessage.event(
      .send(SendEvent(surface: "s1", id: "e", text: "\u{1B}\u{07}\u{9C}line")))
    let encoded = event.encoded()

    #expect(encoded.dropFirst(2).dropLast(2).allSatisfy { $0 != 0x1B && $0 != 0x07 })
  }
}
