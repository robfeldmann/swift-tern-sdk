import CustomDump
import Foundation
import TernComputeBound
import Testing

@testable import TernWire

/// A program's messages encoded for the wire: whole, and chunked under the terminal's
/// `apc` limit.
@Suite(.timeLimit(.minutes(2)))
struct ProgramMessageEncodingTests {
  private static let fixtureLimits = Recording.fixtureNames.flatMap { name in
    [1, 7, 64, 1_000, 65_536].map { (name: name, limit: $0) }
  }

  /// A fixture's messages: those of its recorded bytes.
  private static func messages(of name: String) throws -> [ProgramMessage] {
    let raw = Array(try Data(contentsOf: try Recording.fixture(name, "raw")))
    return Stream.decode(raw, in: .whole).compactMap { item -> ProgramMessage? in
      guard case .message(let message) = item else {
        return nil
      }
      return message
    }
  }

  // MARK: The oracle's vectors

  @Test
  func `every vector line's chunks equal the Rust SDK's byte for byte`() throws {
    let lines = try EncodedMessages.vectorLines
    var different: [String] = []
    for line in lines {
      let message = try EncodedMessages.message(of: line)
      var encoder = ProgramMessageEncoder(limit: line.limit)
      var chunk = line.chunk ?? "k7"
      if line.isEncoder {
        // The encoder numbers its chunk sequences from the messages chunked before.
        for _ in 0..<line.earlier {
          let filler = [UInt8](repeating: UInt8(ascii: "a"), count: line.limit + 1)
          _ = try encoder.chunker(for: EncodedMessages.message("f", filler))
        }
        chunk = String(line.earlier + 1, radix: 36)
      }
      let chunker =
        line.isEncoder
        ? try encoder.chunker(for: message)
        : try ProgramMessageChunker(message, limit: line.limit, chunk: chunk)
      let isChunked = chunker.isChunked
      let strings = EncodedMessages.strings(chunker)
      let pieces = EncodedMessages.pieces(
        of: strings, verb: line.verb, parameters: line.parameters, chunk: chunk,
        isChunked: isChunked)
      var problems: [String] = []
      if EncodedMessages.joined(strings) != line.encoded {
        problems.append("bytes")
      }
      // The oracle lists no piece for an empty body, where its one string has an empty one.
      if pieces != (line.body.isEmpty ? [[]] : line.pieces) {
        problems.append("pieces")
      }
      if isChunked != (line.body.count > line.limit) {
        problems.append("whether chunked")
      }
      if !isChunked, message.encoded() != line.encoded {
        problems.append("whole")
      }
      if !problems.isEmpty {
        different.append(
          "line \(line.number) (\(line.name), limit \(line.limit)): \(problems)")
      }
    }

    #expect(lines.count == 2_290)
    #expect(
      different.isEmpty, "\(different.count) differ, the first: \(different.prefix(5))")
  }

  // MARK: Whole

  @Test
  func `an open is one string with its body as compact JSON`() throws {
    let message = ProgramMessage.open(Open(id: "s1"))

    #expect(message.encoded() == Array("\u{1B}_tsp;o;{\"id\":\"s1\"}\u{1B}\\".utf8))
    #expect(
      try EncodedMessages.strings(
        message, limit: TSPProtocol.defaultBodyLimit, chunk: "1")
        == [message.encoded()])
  }

  @Test
  func `a blob is one string with its MIME type as a parameter and its bytes as base64`()
  {
    let message = ProgramMessage.blob(Blob(mime: "image/png", bytes: [0, 1, 2, 255]))

    #expect(
      message.encoded() == Array("\u{1B}_tsp;b;mime=image/png;AAEC/w==\u{1B}\\".utf8))
  }

  @Test
  func `a message with an unknown verb is written as it arrived`() {
    let message = EncodedMessages.message(
      "t", Array("\u{1}body;k=v".utf8), parameters: [Parameter(key: "x", value: "1")])

    #expect(message.encoded() == Array("\u{1B}_tsp;t;x=1;\u{1}body;k=v\u{1B}\\".utf8))
  }

  // MARK: Chunks

  @Test
  func `a limit of 0 cuts as 1`() throws {
    let strings = try EncodedMessages.strings(
      EncodedMessages.message("f", Array("abc".utf8)), limit: 0)

    #expect(
      strings == [
        Array("\u{1B}_tsp;f;c=k7;m=1;a\u{1B}\\".utf8),
        Array("\u{1B}_tsp;f;c=k7;m=1;b\u{1B}\\".utf8),
        Array("\u{1B}_tsp;f;c=k7;c\u{1B}\\".utf8),
      ])
  }

  @Test
  func `a body within the limit is one string without a chunk id`() throws {
    let strings = try EncodedMessages.strings(
      EncodedMessages.message("f", Array("0123456789".utf8)), limit: 10)

    #expect(strings == [Array("\u{1B}_tsp;f;0123456789\u{1B}\\".utf8)])
  }

  @Test(arguments: [0, 1, 64])
  func `an empty body is one string with an empty body`(limit: Int) throws {
    let strings = try EncodedMessages.strings(
      EncodedMessages.message("f", []), limit: limit)

    #expect(strings == [Array("\u{1B}_tsp;f;\u{1B}\\".utf8)])
  }

  @Test
  func `a body one byte over the limit is two strings, the first with m=1`() throws {
    let strings = try EncodedMessages.strings(
      EncodedMessages.message("f", Array("0123456789a".utf8)), limit: 10, chunk: "z")

    #expect(
      strings == [
        Array("\u{1B}_tsp;f;c=z;m=1;0123456789\u{1B}\\".utf8),
        Array("\u{1B}_tsp;f;c=z;a\u{1B}\\".utf8),
      ])
  }

  @Test
  func `the first chunk keeps the message's parameters and the others have none`() throws
  {
    let bytes = [UInt8](0..<30)
    let base64 = Array(Data(bytes).base64EncodedString().utf8)

    let strings = try EncodedMessages.strings(
      .blob(Blob(mime: "image/png", bytes: bytes)), limit: 16)

    let end: [UInt8] = [0x1B, 0x5C]
    let first = Array("\u{1B}_tsp;b;mime=image/png;c=k7;m=1;".utf8) + base64[0..<16] + end
    let second = Array("\u{1B}_tsp;b;c=k7;m=1;".utf8) + base64[16..<32] + end
    let third = Array("\u{1B}_tsp;b;c=k7;".utf8) + base64[32...] + end
    #expect(strings == [first, second, third])
  }

  @Test
  func `a cut falls on a scalar boundary, between a letter and its combining mark`()
    throws
  {
    let body = Array("e\u{301}a\u{308}".utf8)

    let pieces = EncodedMessages.pieces(
      of: try EncodedMessages.strings(EncodedMessages.message("f", body), limit: 1),
      verb: "f", parameters: [], chunk: "k7", isChunked: true)

    #expect(pieces == [[0x65], [0xCC, 0x81], [0x61], [0xCC, 0x88]])
  }

  @Test
  func `a limit too small for a character cuts after it`() throws {
    let body = Array("😀a".utf8)

    let pieces = EncodedMessages.pieces(
      of: try EncodedMessages.strings(EncodedMessages.message("f", body), limit: 2),
      verb: "f", parameters: [], chunk: "k7", isChunked: true)

    #expect(pieces == [Array("😀".utf8), [0x61]])
  }

  @Test
  func `a cut moves back from a place where the next chunk would start with a parameter`()
    throws
  {
    let body = Array("aa;k=v;bb".utf8)

    let pieces = EncodedMessages.pieces(
      of: try EncodedMessages.strings(EncodedMessages.message("f", body), limit: 3),
      verb: "f", parameters: [], chunk: "k7", isChunked: true)

    #expect(pieces == ["aa", ";k=", "v;b", "b"].map { Array($0.utf8) })
  }

  @Test(arguments: 1...64)
  func `no chunk after the first starts with a parameter or a continuation byte`(
    limit: Int
  ) throws {
    for body in EncodedMessages.trickyBodies {
      let strings = try EncodedMessages.strings(
        EncodedMessages.message("z", body), limit: limit)
      let pieces = EncodedMessages.pieces(
        of: strings, verb: "z", parameters: [], chunk: "k7", isChunked: body.count > limit
      )

      #expect(EncodedMessages.joined(pieces) == body)
      for piece in pieces.dropFirst() {
        #expect(piece.first.map { $0 & 0xC0 != 0x80 } ?? false)
        #expect(!EncodedMessages.startsWithParameter(piece))
      }
    }
  }

  @Test(arguments: 1...64)
  func
    `the chunks of a body with parameter shapes and multibyte text decode to the message`(
      limit: Int
    ) throws
  {
    for body in EncodedMessages.trickyBodies {
      let message = EncodedMessages.message("z", body)
      let bytes = EncodedMessages.joined(
        try EncodedMessages.strings(message, limit: limit))

      #expect(Stream.decode(bytes, in: .whole) == [.message(message)])
      #expect(Stream.decode(bytes, in: .bytes) == [.message(message)])
    }
  }

  @Test(arguments: [1, 5, 16, 64, 500])
  func `the chunks of a frame with parameter shapes and multibyte text decode to it`(
    limit: Int
  ) throws {
    let text = "Grüße ;k=v; 世界 👋🏽 m=1; e\u{301} c=2;"
    let message = ProgramMessage.frame(
      Frame(
        surface: "s1", sequence: 3,
        operations: [
          .add(
            id: "a", parent: "main", before: nil,
            node: Node(id: "a", kind: "text", props: ["text": .string(text)])),
          .text(id: "a", mode: .append, text: text),
        ]))
    let bytes = EncodedMessages.joined(try EncodedMessages.strings(message, limit: limit))

    #expect(Stream.decode(bytes, in: .whole) == [.message(message)])
  }

  // MARK: Recordings

  @Test(.computeBound, arguments: fixtureLimits)
  func `a fixture's messages encoded again decode to the same messages`(
    name: String, limit: Int
  ) throws {
    let messages = try Self.messages(of: name)
    var chunked: [UInt8] = []
    var encoder = ProgramMessageEncoder(limit: limit)
    for message in messages {
      chunked += EncodedMessages.joined(
        EncodedMessages.strings(try encoder.chunker(for: message)))
    }
    let expected = messages.map(ProgramStreamDecoder.Item.message)

    // Each comparison is made before anything reflects it: `#expect` reflects the operands
    // of a comparison it is given, and a fixture's messages are many and deep. A difference
    // is diffed only when there is one.
    let chunkedWhole = Stream.decode(chunked, in: .whole)
    if chunkedWhole != expected {
      expectNoDifference(chunkedWhole, expected, "\(name) at \(limit)")
    }
    let chunkedRandom = Stream.decode(chunked, in: .random(seed: 1))
    if chunkedRandom != expected {
      expectNoDifference(chunkedRandom, expected, "\(name) at \(limit), random cuts")
    }
    #expect(!messages.isEmpty)
  }

  @Test(arguments: Recording.fixtureNames)
  func `a fixture's messages encoded whole decode to the same messages`(
    name: String
  ) throws {
    let messages = try Self.messages(of: name)
    var whole: [UInt8] = []
    for message in messages {
      whole += message.encoded()
    }
    let expected = messages.map(ProgramStreamDecoder.Item.message)

    let wholeWhole = Stream.decode(whole, in: .whole)
    if wholeWhole != expected {
      expectNoDifference(wholeWhole, expected, "\(name), whole")
    }
    #expect(!messages.isEmpty)
  }

  // MARK: Blobs

  @Test(arguments: 1...70)
  func `a blob's chunks, cut anywhere in its base64, decode to the blob`(limit: Int)
    throws
  {
    for count in [0, 1, 2, 3, 4, 100] {
      let message = ProgramMessage.blob(
        EncodedMessages.blob(count: count, mime: "image/png"))
      let bytes = EncodedMessages.joined(
        try EncodedMessages.strings(message, limit: limit))

      #expect(Stream.decode(bytes, in: .whole) == [.message(message)])
    }
  }

  @Test(.computeBound)
  func `a blob's chunker returns one chunk at a time and its chunks decode to the blob`()
    throws
  {
    let limit = TSPProtocol.defaultBodyLimit
    let blob = EncodedMessages.blob(count: TSPProtocol.blobLimit, mime: "image/png")
    // The first string holds `ESC _ tsp;b;mime=image/png;c=1;m=1;` and `ESC \` beside its
    // piece; every other string holds less.
    let framing = "\u{1B}_tsp;b;mime=image/png;c=1;m=1;".utf8.count + 2
    let base64Count = (TSPProtocol.blobLimit + 2) / 3 * 4
    var encoder = ProgramMessageEncoder(limit: limit)
    var chunker = try encoder.chunker(for: .blob(blob))
    var decoder = ProgramStreamDecoder()
    var largest = 0
    var strings = 0
    var items: [ProgramStreamDecoder.Item] = []

    let isChunked = chunker.isChunked
    while let string = chunker.next() {
      largest = max(largest, string.count)
      strings += 1
      items += decoder.feed(string)
    }

    #expect(largest <= limit + framing)
    #expect(strings == (base64Count + limit - 1) / limit)
    let isFinished = chunker.isFinished
    #expect(isChunked)
    #expect(isFinished)
    #expect(chunker.next() == nil)
    #expect(items == [.message(.blob(blob))])
    #expect(decoder.finish().isEmpty)
  }

  @Test
  func `a blob over 16 MiB is refused, and a refused blob draws no chunk id`() throws {
    var encoder = ProgramMessageEncoder(limit: 8)
    let size = TSPProtocol.blobLimit + 1

    #expect(throws: ProgramEncodingError.blobTooLarge(size: size)) {
      _ = try encoder.chunker(for: .blob(Blob(bytes: [UInt8](repeating: 0, count: size))))
    }
    let strings = EncodedMessages.strings(
      try encoder.chunker(for: EncodedMessages.message("f", Array("0123456789".utf8))))

    #expect(strings.first == Array("\u{1B}_tsp;f;c=1;m=1;01234567\u{1B}\\".utf8))
  }

  // MARK: Chunk ids

  @Test
  func `an encoder numbers chunked messages in base 36 and short ones not at all`() throws
  {
    var encoder = ProgramMessageEncoder(limit: 4)
    var ids: [String] = []

    for _ in 0..<37 {
      let short = EncodedMessages.strings(
        try encoder.chunker(for: EncodedMessages.message("f", Array("ab".utf8))))
      #expect(short == [Array("\u{1B}_tsp;f;ab\u{1B}\\".utf8)])

      let first = try #require(
        EncodedMessages.strings(
          try encoder.chunker(for: EncodedMessages.message("f", Array("abcdefgh".utf8)))
        ).first)
      let text = EncodedMessages.text(first)
      ids.append(
        String(
          try #require(text.split(separator: ";").first { $0.hasPrefix("c=") }).dropFirst(
            2)))
    }

    #expect(Array(ids.prefix(10)) == ["1", "2", "3", "4", "5", "6", "7", "8", "9", "a"])
    #expect(ids[34] == "z")
    #expect(Array(ids.suffix(2)) == ["10", "11"])
  }

  @Test
  func `an encoder takes a new limit for the next message`() throws {
    var encoder = ProgramMessageEncoder()
    #expect(encoder.limit == 65_536)
    encoder.limit = 3

    let strings = EncodedMessages.strings(
      try encoder.chunker(for: EncodedMessages.message("f", Array("abcdef".utf8))))

    #expect(
      strings == [
        Array("\u{1B}_tsp;f;c=1;m=1;abc\u{1B}\\".utf8),
        Array("\u{1B}_tsp;f;c=1;def\u{1B}\\".utf8),
      ])
  }

  // MARK: Writing the strings

  @Test
  func `a message between two chunks of a blob drops the blob`() throws {
    let blob = ProgramMessage.blob(EncodedMessages.blob(count: 100, mime: "image/png"))
    let between = EncodedMessages.message("z", Array("between".utf8))
    let strings = try EncodedMessages.strings(blob, limit: 40, chunk: "k7")
    #expect(strings.count > 2)

    let bytes = EncodedMessages.joined(
      [strings[0]] + [between.encoded()] + strings.dropFirst())
    let items = Stream.decode(bytes, in: .whole)

    #expect(
      items.first
        == .failure(.chunksDropped(verb: "b", chunk: "k7", reason: .interrupted)))
    #expect(items.contains(.message(between)))
    #expect(!items.contains(.message(blob)))
  }

  @Test
  func `two chunkers written by turns drop both messages`() throws {
    let first = ProgramMessage.blob(EncodedMessages.blob(count: 100, mime: "image/png"))
    let second = ProgramMessage.blob(EncodedMessages.blob(count: 90, mime: "image/jpeg"))
    var encoder = ProgramMessageEncoder(limit: 40)
    var one = try encoder.chunker(for: first)
    var two = try encoder.chunker(for: second)
    var bytes: [UInt8] = []
    while !one.isFinished || !two.isFinished {
      bytes += one.next() ?? []
      bytes += two.next() ?? []
    }

    let items = Stream.decode(bytes, in: .whole)

    #expect(
      items.contains(
        .failure(.chunksDropped(verb: "b", chunk: "1", reason: .interrupted))))
    #expect(
      items.contains(
        .failure(.chunksDropped(verb: "b", chunk: "2", reason: .interrupted))))
    #expect(!items.contains(.message(first)))
    #expect(!items.contains(.message(second)))
  }

  @Test
  func `a chunker writes a blob's base64 from its bytes a piece at a time`() throws {
    let blob = ProgramMessage.blob(EncodedMessages.blob(count: 100, mime: nil))
    let other = EncodedMessages.message("z", Array("body".utf8))

    #expect(try ProgramMessageChunker(blob, limit: 10, chunk: "1").writesBlobInPieces)
    #expect(try ProgramMessageChunker(blob, limit: 1_000, chunk: "1").writesBlobInPieces)
    #expect(try !ProgramMessageChunker(other, limit: 10, chunk: "1").writesBlobInPieces)
  }

  @Test
  func `an unknown message whose body starts like a parameter is read back with it`() {
    let message = ProgramMessage.other(
      UnknownMessage(verb: "z", body: Array("k=v;x".utf8)))

    #expect(
      Stream.decode(message.encoded(), in: .whole)
        == [
          .message(
            .other(
              UnknownMessage(
                verb: "z", parameters: [Parameter(key: "k", value: "v")],
                body: Array("x".utf8))))
        ])
  }
}
