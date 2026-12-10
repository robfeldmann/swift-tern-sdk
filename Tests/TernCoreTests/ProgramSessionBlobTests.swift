import CustomDump
import Foundation
import TernComputeBound
import TernCore
import TernScripts
import TernWire
import Testing

/// The blobs of ``ProgramSession``: the oracle's scripts that offer a blob or ask for
/// blobs, the value halves of the other ports' blob tests, and the edges of the
/// `blobs` query's wait.
struct ProgramSessionBlobTests {
  /// What a response holds, with its writes read as TSP messages.
  private struct Seen: Equatable {
    var writes: [SessionScripts.Sent] = []
    var inputs: [ProgramSessionInput] = []
    var waits: [ProgramSessionWait] = []

    init(
      writes: [SessionScripts.Sent] = [], inputs: [ProgramSessionInput] = [],
      waits: [ProgramSessionWait] = []
    ) {
      self.writes = writes
      self.inputs = inputs
      self.waits = waits
    }
    init(_ response: ProgramSessionResponse) {
      self.init(
        writes: SessionScripts.sent(response.writes), inputs: response.inputs,
        waits: response.waits)
    }
  }

  private static let hello = Array("hello".utf8)
  /// The id of `hello`: the lowercase hex SHA-256 of its bytes.
  private static let helloID =
    "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
  private static let helloWrite = SessionScripts.Sent.message(
    verb: "b", parameters: [["mime", "text/plain"]], body: "aGVsbG8=")
  private static let blobsWait = [
    ProgramSessionWait(reason: .blobsReply, duration: ProgramSession.blobsTimeout)
  ]

  private static func text(_ bytes: [UInt8]) -> String {
    String(validating: bytes, as: UTF8.self) ?? "not UTF-8"
  }

  private static func bytes(_ text: String) -> [UInt8] {
    Array(text.utf8)
  }

  private static func configuration(
    start: ProgramSession.Start = .afterReply(timeout: ProgramSession.helloTimeout)
  ) -> ProgramSession.Configuration {
    ProgramSession.Configuration(
      hello: HelloQuery(versions: [1], app: "demo"), start: start)
  }

  private static func helloReply(limit: Int = 65_536) -> [UInt8] {
    bytes(
      #"\#u{1B}_tsp;r;{"r":"hello","v":1,"term":"tern","kinds":["col","text"],"#
        + #""features":["blobs"],"apc":\#(limit),"credits":2}\#u{1B}\"#)
  }

  /// A session whose handshake the terminal answered.
  private static func answered(limit: Int = 65_536) -> ProgramSession {
    var session = ProgramSession(configuration())
    _ = session.start()
    _ = session.read(helloReply(limit: limit))
    return session
  }

  private static func blobsReply(_ have: [String]) -> [UInt8] {
    let ids = have.map { "\"\($0)\"" }.joined(separator: ",")
    return bytes("\u{1B}_tsp;r;{\"r\":\"blobs\",\"have\":[\(ids)]}\u{1B}\\")
  }

  private static func query(_ ids: [String]) -> SessionScripts.Sent {
    .message(
      verb: "q", parameters: [],
      body: ["q": "blobs", "ids": .array(ids.map(JSONValue.string))])
  }

  /// The scripts that offer a blob or ask for blobs.
  private static func blobScripts() throws -> [String] {
    try SessionScripts.all().filter { script in
      script.steps.contains { step in
        if case .string(let name)? = step.step["call"] {
          SessionScripts.blobCalls.contains(name)
        } else {
          false
        }
      }
    }.map(\.name)
  }

  @Test(.computeBound, arguments: try blobScripts())
  func `the script plays as the oracle recorded it`(name: String) throws {
    let script = try #require(try SessionScripts.all().first { $0.name == name })
    let outcome = try SessionScripts.play(script)
    if let leftOut = outcome.leftOut {
      // swiftlint:disable:next no_print
      print("left out: \(name), because of \(leftOut)")
    }
    #expect(outcome.differences.isEmpty, "\(outcome.differences.joined(separator: "\n"))")
  }

  @Test
  func `the blobs script is played whole`() throws {
    let script = try #require(try SessionScripts.all().first { $0.name == "blobs" })
    #expect(try SessionScripts.play(script).leftOut == nil)
  }

  @Test
  func `a blob is sent once per session and the terminal is asked what it holds`() {
    var session = Self.answered()
    let first = try? session.offer(Blob(mime: "text/plain", bytes: Self.hello))
    #expect(first?.id == Self.helloID)
    #expect(first?.id == Blob(bytes: Self.hello).id)
    expectNoDifference(
      first.map { Seen($0.response) }, Seen(writes: [Self.helloWrite]))
    expectNoDifference(
      first?.response.writes.map(\.message),
      [.blob(Blob(mime: "text/plain", bytes: Self.hello))])
    // The same bytes again take no write, whatever their MIME type.
    let again = try? session.offer(Blob(mime: "text/plain", bytes: Self.hello))
    #expect(again?.id == Self.helloID)
    expectNoDifference(again.map { Seen($0.response) }, Seen())
    let other = try? session.offer(Blob(mime: "image/png", bytes: Self.hello))
    #expect(other?.id == Self.helloID)
    expectNoDifference(other.map { Seen($0.response) }, Seen())

    let ids = [Self.helloID, "00"]
    let asked = try? session.askForBlobs(ids)
    expectNoDifference(
      asked.map(Seen.init), Seen(writes: [Self.query(ids)], waits: Self.blobsWait))
    expectNoDifference(
      asked?.writes.map(\.message), [.query(.blobs(BlobsQuery(ids: ids)))])
    let reply = session.read(Self.blobsReply([Self.helloID]))
    expectNoDifference(
      Seen(reply), Seen(inputs: [.blobs(.held([Self.helloID], asked: ids))]))
    #expect(session.waits.isEmpty)
  }

  @Test
  func `a blob larger than one chunk is sent in chunks under the terminal's limit`()
    throws
  {
    var session = Self.answered(limit: 64)
    let content = Array(String(repeating: "abcdefghij", count: 10).utf8)
    let offered = try session.offer(Blob(mime: "text/plain", bytes: content))
    #expect(offered.id == Blob(bytes: content).id)
    #expect(offered.response.writes.count == 1)
    let bytes = offered.response.bytes
    let strings = Self.text(bytes)
      .components(separatedBy: "\u{1B}\\").dropLast()
    #expect(strings.count == 3)
    for (index, piece) in strings.enumerated() {
      #expect(piece.hasPrefix("\u{1B}_tsp;b;"))
      #expect(piece.contains(";c=1;"))
      #expect(piece.contains(";m=1;") == (index < strings.count - 1))
      #expect(piece.utf8.count <= 64 + "\u{1B}_tsp;b;mime=text/plain;c=1;m=1;".utf8.count)
    }
    // The chunks put together are the whole message.
    let sent = SessionScripts.sent(offered.response.writes)
    expectNoDifference(
      sent,
      [
        .message(
          verb: "b", parameters: [["mime", "text/plain"]],
          body: .string(Data(content).base64EncodedString()))
      ])
    // The next chunked message draws its own chunk id.
    let next = try session.offer(Blob(mime: "text/plain", bytes: content + [0x21]))
    #expect(Self.text(next.response.bytes).contains(";c=2;"))
  }

  @Test
  func `a blob over the limit is refused and changes nothing`() throws {
    var session = Self.answered()
    let small = try session.offer(Blob(mime: "text/plain", bytes: Self.hello))
    let huge = Blob(bytes: [UInt8](repeating: 0, count: TSPProtocol.blobLimit + 1))
    #expect(throws: ProgramSessionError.encoding(.blobTooLarge(size: huge.bytes.count))) {
      try session.offer(huge)
    }
    // The write before it can still be refused: the failed call began no response.
    _ = session.writeRefused(small.response.writes[0].id)
    let again = try session.offer(Blob(mime: "text/plain", bytes: Self.hello))
    expectNoDifference(Seen(again.response), Seen(writes: [Self.helloWrite]))
  }

  @Test
  func `a second query while one waits is refused and changes nothing`() throws {
    var session = Self.answered()
    _ = try session.askForBlobs(["a"])
    #expect(throws: ProgramSessionError.blobsQueryPending) {
      try session.askForBlobs(["b"])
    }
    #expect(session.waits.map(\.reason) == [.blobsReply])
    let reply = session.read(Self.blobsReply(["a", "b"]))
    expectNoDifference(
      Seen(reply), Seen(inputs: [.blobs(.held(["a", "b"], asked: ["a"]))]))
    // The answer frees the next query.
    let next = try session.askForBlobs(["b"])
    expectNoDifference(
      Seen(next), Seen(writes: [Self.query(["b"])], waits: Self.blobsWait))
  }

  @Test
  func `a reply with no query waiting is ignored`() {
    var session = Self.answered()
    expectNoDifference(Seen(session.read(Self.blobsReply(["a"]))), Seen())
    expectNoDifference(Seen(session.timeOut(.blobsReply)), Seen())
  }

  @Test
  func `a refused offer is forgotten, so the same bytes are sent again`() throws {
    var session = Self.answered()
    let offered = try session.offer(Blob(mime: "text/plain", bytes: Self.hello))
    let undone = session.writeRefused(offered.response.writes[0].id)
    expectNoDifference(Seen(undone), Seen())
    let again = try session.offer(Blob(mime: "text/plain", bytes: Self.hello))
    #expect(again.id == offered.id)
    expectNoDifference(Seen(again.response), Seen(writes: [Self.helloWrite]))
    // Written this time, it is sent once.
    let third = try session.offer(Blob(mime: "text/plain", bytes: Self.hello))
    expectNoDifference(Seen(third.response), Seen())
  }

  @Test
  func `a refused offer leaves the blobs the response sent before it`() throws {
    var session = Self.answered()
    let one = Blob(mime: "text/plain", bytes: Self.hello)
    _ = try session.offer(one)
    // A later response's refusal does not reach the earlier write.
    let two = try session.offer(Blob(bytes: [1, 2, 3]))
    _ = session.writeRefused(two.response.writes[0].id)
    expectNoDifference(Seen(try session.offer(one).response), Seen())
    #expect(try !session.offer(Blob(bytes: [1, 2, 3])).response.writes.isEmpty)
  }

  @Test
  func `a refused query stops its wait and frees the next one`() throws {
    var session = Self.answered()
    let asked = try session.askForBlobs(["a"])
    let undone = session.writeRefused(asked.writes[0].id)
    expectNoDifference(Seen(undone), Seen(inputs: [.blobs(.unanswered(asked: ["a"]))]))
    let waits = session.waits
    #expect(waits.isEmpty)
    expectNoDifference(Seen(session.timeOut(.blobsReply)), Seen())
    expectNoDifference(Seen(session.read(Self.blobsReply(["a"]))), Seen())
    let next = try session.askForBlobs(["b"])
    expectNoDifference(
      Seen(next), Seen(writes: [Self.query(["b"])], waits: Self.blobsWait))
  }

  @Test
  func `a query whose wait ran out is unanswered, and a late reply is ignored`() throws {
    var session = Self.answered()
    _ = try session.askForBlobs(["a", "b"])
    let timedOut = session.timeOut(.blobsReply)
    expectNoDifference(
      Seen(timedOut), Seen(inputs: [.blobs(.unanswered(asked: ["a", "b"]))]))
    #expect(session.waits.isEmpty)
    expectNoDifference(Seen(session.read(Self.blobsReply(["a"]))), Seen())
    expectNoDifference(Seen(session.timeOut(.blobsReply)), Seen())
  }

  @Test
  func
    `a reply that comes after its query timed out is dropped, and the next query gets its own`()
    throws
  {
    // The value's half of Go's cancelled-reply test.
    var session = Self.answered()
    _ = try session.askForBlobs(["a"])
    _ = session.timeOut(.blobsReply)
    let second = try session.askForBlobs(["b"])
    expectNoDifference(
      Seen(second), Seen(writes: [Self.query(["b"])], waits: Self.blobsWait))
    let replies = session.read(Self.blobsReply(["a"]) + Self.blobsReply(["b"]))
    expectNoDifference(Seen(replies), Seen(inputs: [.blobs(.held(["b"], asked: ["b"]))]))
    #expect(session.waits.isEmpty)
  }

  @Test
  func `a query whose write was refused leaves no reply to drop`() throws {
    var session = Self.answered()
    let first = try session.askForBlobs(["a"])
    let undone = session.writeRefused(first.writes[0].id)
    expectNoDifference(Seen(undone), Seen(inputs: [.blobs(.unanswered(asked: ["a"]))]))
    _ = try session.askForBlobs(["b"])
    let reply = session.read(Self.blobsReply(["b"]))
    expectNoDifference(Seen(reply), Seen(inputs: [.blobs(.held(["b"], asked: ["b"]))]))
  }

  @Test
  func `two queries that timed out drop two replies`() throws {
    var session = Self.answered()
    _ = try session.askForBlobs(["a"])
    _ = session.timeOut(.blobsReply)
    _ = try session.askForBlobs(["b"])
    let second = session.timeOut(.blobsReply)
    expectNoDifference(Seen(second), Seen(inputs: [.blobs(.unanswered(asked: ["b"]))]))
    _ = try session.askForBlobs(["c"])
    let dropped = session.read(Self.blobsReply(["a"]) + Self.blobsReply(["b"]))
    expectNoDifference(Seen(dropped), Seen())
    #expect(session.waits.map(\.reason) == [.blobsReply])
    let answered = session.read(Self.blobsReply(["c"]))
    expectNoDifference(Seen(answered), Seen(inputs: [.blobs(.held(["c"], asked: ["c"]))]))
  }

  @Test
  func `the calls are refused until the reply, and after a session that is not Tern`()
    throws
  {
    var session = ProgramSession(Self.configuration())
    let blob = Blob(bytes: Self.hello)
    #expect(throws: ProgramSessionError.notRunning(.unstarted)) {
      try session.offer(blob)
    }
    #expect(throws: ProgramSessionError.notRunning(.unstarted)) {
      try session.askForBlobs(["a"])
    }
    _ = session.start()
    #expect(throws: ProgramSessionError.notRunning(.waiting)) { try session.offer(blob) }
    #expect(throws: ProgramSessionError.notRunning(.waiting)) {
      try session.askForBlobs(["a"])
    }
    _ = session.timeOut(.helloReply)
    let notTern = ProgramSession.Phase.notTern(.unanswered)
    #expect(throws: ProgramSessionError.notRunning(notTern)) { try session.offer(blob) }
    #expect(throws: ProgramSessionError.notRunning(notTern)) {
      try session.askForBlobs(["a"])
    }
  }

  @Test
  func `a session that assumes the terminal's capabilities offers blobs at once`() throws
  {
    let assumed = TerminalCapabilities(
      HelloReply(version: 1, terminal: "tern", kinds: [.col]))
    var session = ProgramSession(
      Self.configuration(start: .assuming(assumed, timeout: .seconds(1))))
    _ = session.start()
    let offered = try session.offer(Blob(mime: "text/plain", bytes: Self.hello))
    expectNoDifference(Seen(offered.response), Seen(writes: [Self.helloWrite]))
    let asked = try session.askForBlobs([offered.id])
    #expect(asked.waits == Self.blobsWait)
  }

  @Test
  func `keys and events that come while a query waits are handed out, the reply after`()
    throws
  {
    var session = Self.answered()
    _ = try session.askForBlobs(["a"])
    let key = session.read([UInt8(ascii: "k")])
    expectNoDifference(Seen(key), Seen(inputs: [.bytes([UInt8(ascii: "k")])]))
    #expect(session.waits.map(\.reason) == [.blobsReply])
    let theme = session.read(
      Array("\u{1B}_tsp;e;{\"ev\":\"theme\",\"dark\":false}\u{1B}\\".utf8))
    let current = session.capabilities
    let caps = try #require(current)
    #expect(caps.dark == false)
    expectNoDifference(
      Seen(theme),
      Seen(inputs: [
        .capabilities(caps),
        .event(
          RoutedEvent(surface: nil, node: nil, event: .theme(ThemeEvent(dark: false)))),
      ]))
    #expect(session.waits.map(\.reason) == [.blobsReply])
    expectNoDifference(
      Seen(session.read(Self.blobsReply([]))),
      Seen(inputs: [.blobs(.held([], asked: ["a"]))]))
    #expect(session.capabilities?.dark == false)
  }

  @Test
  func `a malformed blobs reply is its query's reply and answers it as unanswered`()
    throws
  {
    var session = Self.answered()
    _ = try session.askForBlobs(["a"])
    let malformed = session.read(Self.bytes(#"\#u{1B}_tsp;r;{"r":"blobs"}\#u{1B}\"#))
    expectNoDifference(
      Seen(malformed), Seen(inputs: [.blobs(.unanswered(asked: ["a"]))]))
    #expect(session.waits.isEmpty)
  }

  @Test
  func `a malformed blobs reply after a timeout is dropped as the late reply`() throws {
    var session = Self.answered()
    _ = try session.askForBlobs(["a"])
    _ = session.timeOut(.blobsReply)
    _ = try session.askForBlobs(["b"])
    let replies = session.read(
      Self.bytes(#"\#u{1B}_tsp;r;{"r":"blobs"}\#u{1B}\"#) + Self.blobsReply(["b"]))
    expectNoDifference(Seen(replies), Seen(inputs: [.blobs(.held(["b"], asked: ["b"]))]))
  }

  @Test
  func `a query the terminal never answers leaves each later query unanswered`() throws {
    var session = Self.answered()
    _ = try session.askForBlobs(["a"])
    _ = session.timeOut(.blobsReply)
    _ = try session.askForBlobs(["b"])
    // The terminal's reply to `b` is taken for the reply to `a`, which never came.
    expectNoDifference(Seen(session.read(Self.blobsReply(["b"]))), Seen())
    expectNoDifference(
      Seen(session.timeOut(.blobsReply)),
      Seen(inputs: [.blobs(.unanswered(asked: ["b"]))]))
    _ = try session.askForBlobs(["c"])
    expectNoDifference(Seen(session.read(Self.blobsReply(["c"]))), Seen())
    expectNoDifference(
      Seen(session.timeOut(.blobsReply)),
      Seen(inputs: [.blobs(.unanswered(asked: ["c"]))]))
  }

  @Test
  func `a query asked while assumed is unanswered when the session turns out not Tern`()
    throws
  {
    let assumed = TerminalCapabilities(
      HelloReply(version: 1, terminal: "tern", kinds: [.col]))
    var session = ProgramSession(
      Self.configuration(start: .assuming(assumed, timeout: .seconds(1))))
    _ = session.start()
    _ = try session.askForBlobs(["a"])
    let failed = session.timeOut(.helloReply)
    expectNoDifference(
      Seen(failed),
      Seen(inputs: [
        .handshake(.notTern(.unanswered)), .blobs(.unanswered(asked: ["a"])),
      ]))
    let waits = session.waits
    #expect(waits.isEmpty)
    expectNoDifference(Seen(session.timeOut(.blobsReply)), Seen())
  }
}
