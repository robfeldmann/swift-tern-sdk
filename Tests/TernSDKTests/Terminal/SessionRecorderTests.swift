import CustomDump
import TernWire
import Testing

@testable import TernCore
@testable import TernSDK

/// The recorder alone: what it writes for what the program sent and what the terminal
/// said, read back as the fixtures' lists are, with the line's own keys.
@Suite
struct SessionRecorderTests {
  /// One line of a recording, read back.
  struct Line: Equatable {
    var time: Int
    var direction: String
    var verb: String
    var parameters: JSONValue
    var body: JSONValue
  }

  /// A line that is not a recorded message.
  struct Unreadable: Error {
    var line: String
  }

  /// The lines a recorder wrote, and the clock it reads: each line is stamped with the
  /// number of lines before it, so a test sees which call stamped which line.
  final class Sink {
    var lines: [String] = []
    var now = 1_000
  }

  /// A `hello` reply with a field this package does not read.
  static let helloReply =
    #"\#u{1B}_tsp;r;{"r":"hello","v":1,"term":"tern","kinds":["col","text"],"#
    + #""features":["blobs"],"apc":65536,"credits":2,"future":[1,2]}\#u{1B}\"#

  /// A recorder that writes to `sink`, stamping each line with `sink.now`, which then
  /// moves on by one.
  private static func recorder(_ sink: Sink) -> SessionRecorder {
    SessionRecorder(
      write: { sink.lines.append($0) },
      milliseconds: {
        defer { sink.now += 1 }
        return sink.now
      })
  }

  /// The lines as JSON, read the way a fixture's list is: by `verb`, `params` and `body`.
  static func read(_ lines: [String]) throws -> [Line] {
    try lines.map { text in
      guard case .object(let fields) = try JSONValue(parsing: Array(text.utf8)),
        case .integer(let time)? = fields["t"],
        case .string(let direction)? = fields["dir"],
        case .string(let verb)? = fields["verb"], let parameters = fields["params"],
        let body = fields["body"]
      else {
        throw Unreadable(line: text)
      }
      return Line(
        time: time, direction: direction, verb: verb, parameters: parameters, body: body)
    }
  }

  static func bytes(_ text: String) -> [UInt8] {
    Array(text.utf8)
  }

  private static func configuration() -> ProgramSession.Configuration {
    ProgramSession.Configuration(hello: HelloQuery(versions: [1], app: "demo"))
  }

  /// The writes of a session that is started and answered, then opens a surface, offers
  /// a blob and renders a page: a `hello` query, an `o`, a `b` and an `f`.
  static func writes() throws -> [ProgramSessionWrite] {
    var session = ProgramSession(configuration())
    var writes = session.start().writes
    _ = session.read(bytes(helloReply))
    let (surface, opened) = try session.openSurface()
    writes += opened.writes
    writes += try session.offer(Blob(mime: "image/png", bytes: [1, 2, 3])).response.writes
    let text = Node(id: "", kind: "text", props: ["text": "hi"], children: [])
    let view = SurfaceRegions(
      main: Node(id: "", kind: "col", props: [:], children: [text]))
    writes += try session.render(view, on: surface).writes
    return writes
  }

  @Test
  func `every write is a line with the verb, the parameters and the body it sent`()
    throws
  {
    let sink = Sink()
    var recorder = Self.recorder(sink)
    let writes = try Self.writes()
    for write in writes {
      recorder.sent(write)
    }
    let lines = try Self.read(sink.lines)
    expectNoDifference(
      lines.map { [$0.direction, $0.verb] }, writes.map { ["out", $0.message.verb] })
    expectNoDifference(lines.map(\.time), Array(1_000..<(1_000 + writes.count)))
    for (line, write) in zip(lines, writes) {
      switch write.message {
      case .blob:
        expectNoDifference(line.parameters, .object(["mime": .string("image/png")]))
        expectNoDifference(line.body, .string("AQID"))
      default:
        expectNoDifference(line.parameters, .object([:]))
        expectNoDifference(line.body, try JSONValue(parsing: write.message.encodedBody()))
      }
    }
  }

  @Test
  func `a line holds the keys in the order the SDKs write them and no line break`()
    throws
  {
    let sink = Sink()
    var recorder = Self.recorder(sink)
    for write in try Self.writes().prefix(1) {
      recorder.sent(write)
    }
    let text = try #require(sink.lines.first)
    #expect(text.hasPrefix(#"{"t":1000,"dir":"out","verb":"q","params":{},"body":{"#))
    #expect(!text.contains("\n"))
  }

  @Test
  func `the terminal's replies and events are lines with every field they carried`()
    throws
  {
    let sink = Sink()
    var recorder = Self.recorder(sink)
    recorder.received(Self.bytes(Self.helloReply))
    recorder.received(
      Self.bytes(#"\#u{1B}_tsp;e;{"ev":"ack","sf":"s1","s":3,"x-new":true}\#u{1B}\"#))
    let lines = try Self.read(sink.lines)
    expectNoDifference(
      lines,
      [
        Line(
          time: 1_000, direction: "in", verb: "r", parameters: .object([:]),
          body: try JSONValue(
            parsing: Self.bytes(
              #"{"r":"hello","v":1,"term":"tern","kinds":["col","text"],"#
                + #""features":["blobs"],"apc":65536,"credits":2,"future":[1,2]}"#))),
        Line(
          time: 1_001, direction: "in", verb: "e", parameters: .object([:]),
          body: .object([
            "ev": .string("ack"), "sf": .string("s1"), "s": .integer(3),
            "x-new": .bool(true),
          ])),
      ])
  }

  @Test
  func `a message that arrives in pieces is one line, stamped when it ends`() {
    let sink = Sink()
    var recorder = Self.recorder(sink)
    let message = Self.bytes(Self.helloReply)
    for byte in message.dropLast() {
      recorder.received([byte])
    }
    #expect(sink.lines.isEmpty)
    #expect(sink.now == 1_000)
    recorder.received([message[message.count - 1]])
    #expect(sink.lines.count == 1)
    #expect(sink.now == 1_001)
  }

  @Test
  func `messages and other bytes in one piece give a line for each message`() throws {
    let sink = Sink()
    var recorder = Self.recorder(sink)
    var bytes = Self.bytes("ab")
    bytes += Self.bytes(#"\#u{1B}_tsp;e;{"ev":"ack","sf":"s1","s":1}\#u{1B}\"#)
    bytes += Self.bytes("\u{1B}[A")
    bytes += Self.bytes(#"\#u{1B}_tsp;e;{"ev":"ack","sf":"s1","s":2}\#u{07}"#)
    recorder.received(bytes)
    let lines = try Self.read(sink.lines)
    expectNoDifference(
      lines.map(\.body),
      [
        .object(["ev": .string("ack"), "sf": .string("s1"), "s": .integer(1)]),
        .object(["ev": .string("ack"), "sf": .string("s1"), "s": .integer(2)]),
      ])
  }

  @Test
  func `bytes that are not a message are not recorded`() {
    let sink = Sink()
    var recorder = Self.recorder(sink)
    // Keys, a DA1 answer, a clipboard packet, and a paste that holds a message.
    recorder.received(Self.bytes("hello \u{1B}[A \u{1B}[?62;4c"))
    recorder.received(Self.bytes("\u{1B}]5522;type=read;Zm9v\u{1B}\\"))
    recorder.received(
      Self.bytes(
        "\u{1B}[200~" + #"\#u{1B}_tsp;e;{"ev":"ack","sf":"s1","s":1}\#u{1B}\"#
          + "\u{1B}[201~"))
    #expect(sink.lines.isEmpty)
  }

  @Test
  func `a message of an unknown verb, and one whose body is not JSON, are not recorded`()
  {
    let sink = Sink()
    var recorder = Self.recorder(sink)
    recorder.received(Self.bytes(#"\#u{1B}_tsp;z;{"z":1}\#u{1B}\"#))
    recorder.received(Self.bytes("\u{1B}_tsp;e;not json\u{1B}\\"))
    recorder.received(Self.bytes("\u{1B}_tsp;r;[1,2]\u{1B}\\"))
    #expect(sink.lines.isEmpty)
  }

  @Test
  func `a recorder that sees an undecided prefix records the message that completes it`()
    throws
  {
    let sink = Sink()
    var recorder = Self.recorder(sink)
    recorder.received([0x1B])
    recorder.received(Self.bytes(#"_tsp;e;{"ev":"ack","sf":"s1","s":1}\#u{1B}\"#))
    #expect(try Self.read(sink.lines).map(\.verb) == ["e"])
  }

  @Test
  func `a reply or an event this package does not know is recorded as it came`() throws {
    let sink = Sink()
    var recorder = Self.recorder(sink)
    recorder.received(Self.bytes(#"\#u{1B}_tsp;r;{"r":"future","n":[1]}\#u{1B}\"#))
    recorder.received(Self.bytes(#"\#u{1B}_tsp;e;{"ev":"tomorrow","x":{"y":2}}\#u{1B}\"#))
    expectNoDifference(
      try Self.read(sink.lines).map { [JSONValue.string($0.verb), $0.body] },
      [
        [.string("r"), .object(["r": .string("future"), "n": .array([.integer(1)])])],
        [
          .string("e"),
          .object(["ev": .string("tomorrow"), "x": .object(["y": .integer(2)])]),
        ],
      ])
  }

  @Test
  func `a reply or an event with a field of the wrong type is recorded with every field`()
    throws
  {
    let sink = Sink()
    var recorder = Self.recorder(sink)
    recorder.received(
      Self.bytes(#"\#u{1B}_tsp;r;{"r":"hello","v":"one","extra":true}\#u{1B}\"#))
    recorder.received(
      Self.bytes(#"\#u{1B}_tsp;e;{"ev":"resize","cols":"x","b":1}\#u{1B}\"#))
    recorder.received(Self.bytes(#"\#u{1B}_tsp;e;[1]\#u{1B}\"#))
    expectNoDifference(
      try Self.read(sink.lines).map { [JSONValue.string($0.verb), $0.body] },
      [
        [
          .string("r"),
          .object(["r": .string("hello"), "v": .string("one"), "extra": .bool(true)]),
        ],
        [
          .string("e"),
          .object(["ev": .string("resize"), "cols": .string("x"), "b": .integer(1)]),
        ],
      ])
  }

  @Test
  func `a message of an unknown verb the program sent is one line, JSON or not`() throws {
    let sink = Sink()
    var recorder = Self.recorder(sink)
    for body in ["{\"a\":\n[1,\r\n2]}", "plain\ntext"] {
      let message = ProgramMessage.other(
        UnknownMessage(verb: "t", parameters: [], body: Self.bytes(body)))
      recorder.sent(
        ProgramSessionWrite(
          id: ProgramSessionWrite.ID(value: 0), message: message, bytes: []))
    }
    #expect(sink.lines.allSatisfy { !$0.contains("\n") && !$0.contains("\r") })
    expectNoDifference(
      try Self.read(sink.lines).map(\.body),
      [
        .object(["a": .array([.integer(1), .integer(2)])]),
        .string("plain\ntext"),
      ])
  }

  @Test
  func `a recorder runs its release once, when it goes`() {
    final class Count: @unchecked Sendable {
      var releases = 0
    }
    let count = Count()
    var recorder: SessionRecorder? = SessionRecorder(
      write: { _ in }, milliseconds: { 0 }, release: { count.releases += 1 })
    #expect(count.releases == 0)
    recorder?.received([])
    recorder = nil
    #expect(count.releases == 1)
    _ = recorder
  }
}
