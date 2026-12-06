import CustomDump
import TernCore
import TernScripts
import TernWire
import Testing

/// The value's half of Go SDK session tests that no test of the other suites holds, played
/// on ``ProgramSession`` and read from its responses.
struct ProgramSessionGoPortTests {
  // MARK: Helpers

  /// Go's `helloReply`: the reply and the DA1 answer that follows it.
  private static let helloReply =
    reply(
      #"{"r":"hello","v":1,"term":"tern","ver":"0.4.3","kinds":["col","text","el"],"#
        + #""features":["flow","styles"],"apc":65536,"credits":2,"cols":120,"#
        + #""cell":{"w":8,"h":17},"dark":true,"reduceMotion":false}"#)
    + Array("\u{1B}[?62;52;c".utf8)

  private static func configuration(
    features: [ProgramFeature] = []
  ) -> ProgramSession.Configuration {
    ProgramSession.Configuration(
      hello: HelloQuery(versions: [1], app: "test", features: features))
  }

  private static func reply(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;r;\(body)\u{1B}\\".utf8)
  }

  private static func event(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;e;\(body)\u{1B}\\".utf8)
  }

  private static func ack(_ surface: String, _ sequence: Int) -> [UInt8] {
    event(#"{"ev":"ack","sf":"\#(surface)","s":\#(sequence)}"#)
  }

  /// A session whose handshake the terminal answered with Go's `helloReply`.
  private static func answered(
    features: [ProgramFeature] = []
  ) -> ProgramSession {
    var session = ProgramSession(configuration(features: features))
    _ = session.start()
    _ = session.read(helloReply)
    return session
  }

  private static func text(_ key: String, _ text: String) -> Node {
    Node(
      id: "", kind: Kind(rawValue: "text"),
      props: ["key": .string(key), "text": .string(text)], children: [])
  }

  /// Go's `view`: a `text` node for each string, keyed `a`, `b`, …
  private static func view(_ texts: String...) -> SurfaceRegions {
    let nodes = texts.enumerated().map { index, string in
      text(String(UnicodeScalar(UInt8(97 + index))), string)
    }
    return SurfaceRegions(
      main: Node(id: "", kind: Kind(rawValue: "col"), props: [:], children: nodes))
  }

  private static func region(_ nodes: [Node]) -> Node {
    Node(id: "", kind: Kind(rawValue: "col"), props: [:], children: nodes)
  }

  /// The messages `response` writes: verb and body.
  private static func messages(
    _ response: ProgramSessionResponse
  ) -> [(verb: String, body: JSONValue)] {
    SessionScripts.sent(response.writes).compactMap {
      if case .message(let verb, _, let body) = $0 { (verb, body) } else { nil }
    }
  }

  private static func frames(_ response: ProgramSessionResponse) -> [JSONValue] {
    messages(response).filter { $0.verb == "f" }.map(\.body)
  }

  private static func operations(of frame: JSONValue) -> [JSONValue] {
    if case .object(let fields) = frame, case .array(let operations)? = fields["ops"] {
      operations
    } else {
      []
    }
  }

  private static func sequence(of frame: JSONValue) -> JSONValue? {
    if case .object(let fields) = frame { fields["s"] } else { nil }
  }

  /// A text node as the frame's `add` carries it.
  private static func added(_ key: String, _ text: String) -> JSONValue {
    [
      "id": .string("main.\(key)"), "k": "text",
      "p": ["key": .string(key), "text": .string(text)],
    ]
  }

  // MARK: Handshake

  /// The value's half of Go's `TestConnectHandshake`; the tty layer's tests assert the rest.
  @Test
  func
    `the hello query carries the program's features and the reply sets the capabilities`()
    throws
  {
    var session = ProgramSession(Self.configuration(features: [.edit, .send]))
    let started = session.start()
    expectNoDifference(
      SessionScripts.sent(started.writes),
      [
        .message(
          verb: "q", parameters: [],
          body: [
            "q": "hello", "v": [.integer(1)], "app": "test",
            "features": ["edit", "send"],
          ]),
        .raw(Array("\u{1B}[c".utf8)),
      ])
    let before = session.capabilities
    #expect(before == nil)
    let response = session.read(Self.helloReply)
    let phase = session.phase
    #expect(phase == .answered)
    let current = session.capabilities
    let caps = try #require(current)
    #expect(caps.columns == 120)
    #expect(caps.dark == true)
    #expect(caps.credits == 2)
    #expect(caps.features.contains(.flow))
    #expect(caps.draws(Kind(rawValue: "el")))
    #expect(!caps.draws(Kind(rawValue: "img")))
    #expect(caps.hour12 == false)
    expectNoDifference(
      response.inputs, [.handshake(.answered), .capabilities(caps)])
    let closed = session.close()
    #expect(closed.writes.isEmpty)
  }

  /// The value's half of Go's `TestHandshakeArrivalAndTrailingInput`; the tty layer's tests assert the rest.
  @Test
  func `a DA1 answer before the reply ends the handshake, and a reply first goes on`()
    throws
  {
    var da1First = ProgramSession(Self.configuration())
    _ = da1First.start()
    let ended = da1First.read(Array("\u{1B}[?62c".utf8) + Self.helloReply)
    #expect(da1First.phase == .notTern(.deviceAttributesFirst))
    // The reply is not read as one; the DA1 answer that trails it is handed out as it is.
    expectNoDifference(
      ended.inputs,
      [
        .handshake(.notTern(.deviceAttributesFirst)),
        .deviceAttributes(Array("\u{1B}[?62;52;c".utf8)),
      ])

    var session = ProgramSession(Self.configuration())
    _ = session.start()
    let stream =
      Self.helloReply + Array("z".utf8)
      + Self.event(#"{"ev":"resize","cols":77}"#)
    let response = session.read(stream)
    let phase = session.phase
    #expect(phase == .answered)
    let current = session.capabilities
    let caps = try #require(current)
    #expect(caps.columns == 77)
    var first = caps
    first.columns = 120
    guard response.inputs.count == 5 else {
      Issue.record(
        "\(response.inputs.count) inputs: \(String(customDumping: response.inputs))")
      return
    }
    #expect(response.inputs[0] == .handshake(.answered))
    #expect(response.inputs[1] == .capabilities(first))
    #expect(response.inputs[2] == .bytes(Array("z".utf8)))
    #expect(response.inputs[3] == .capabilities(caps))
    guard case .event(let routed) = response.inputs[4] else {
      Issue.record("not an event: \(String(customDumping: response.inputs[4]))")
      return
    }
    #expect(routed.event == .resize(ResizeEvent(columns: 77)))
    #expect(routed.surface == nil)
  }

  /// The value's half of Go's `TestIdleFlushAndQueuedInputUnderExpiredDeadline`; the tty layer's tests assert the rest.
  @Test
  func `a lone escape comes back as bytes when the wait for the rest runs out`() {
    var session = Self.answered()
    let read = session.read([0x1B])
    expectNoDifference(read.inputs, [])
    expectNoDifference(
      read.waits,
      [
        ProgramSessionWait(
          reason: .undecidedInput, duration: ProgramSession.undecidedInputDelay)
      ])
    let flushed = session.timeOut(.undecidedInput)
    expectNoDifference(flushed.inputs, [.bytes([0x1B])])
    let waits = session.waits
    #expect(waits.isEmpty)
    // Input that comes after is handed out at once, whatever the owner's clock says.
    expectNoDifference(session.read(Array("q".utf8)).inputs, [.bytes(Array("q".utf8))])
  }

  // MARK: Surfaces

  /// The value's half of Go's `TestCreditsCoalesceOnAck`.
  @Test
  func `four renders under two credits go out as two frames and one coalesced`() throws {
    var session = Self.answered()
    let (surface, opened) = try session.openSurface(.init(mode: .flow))
    expectNoDifference(
      Self.messages(opened).map(\.body), [["id": "s1", "mode": "flow"]])
    var sent: [JSONValue] = []
    let views = [
      Self.view("1"), Self.view("1", "2"), Self.view("1", "2", "3"),
      Self.view("x", "2", "3", "4"),
    ]
    for view in views {
      sent += Self.frames(try session.render(view, on: surface))
    }
    #expect(sent.map(Self.sequence(of:)) == [.integer(1), .integer(2)])
    let blocked = session.isBlocked(surface)
    #expect(blocked)
    let acked = session.read(Self.ack("s1", 1))
    expectNoDifference(
      Self.frames(acked),
      [
        [
          "sf": "s1", "s": 3,
          "ops": [
            ["add", "main.d", "main", .null, Self.added("d", "4")],
            ["add", "main.c", "main", "main.d", Self.added("c", "3")],
            ["text", "main.a", "replace", "x"],
          ],
        ]
      ])
    #expect(acked.inputs.isEmpty)
    let stillBlocked = session.isBlocked(surface)
    #expect(stillBlocked)
    let freed = session.read(Self.ack("s1", 3))
    #expect(freed.writes.isEmpty)
    let free = session.isBlocked(surface)
    #expect(!free)
    let unchanged = try session.render(Self.view("x", "2", "3", "4"), on: surface)
    #expect(unchanged.writes.isEmpty)
    let focused = try session.focus("main.a", on: surface)
    expectNoDifference(
      Self.frames(focused), [["sf": "s1", "s": 4, "ops": [["focus", "main.a"]]]])
  }

  /// The value's half of Go's `TestListenFalseSendsAtOnce`.
  @Test
  func `a surface that does not listen sends every render at once and closes kept`()
    throws
  {
    var session = Self.answered()
    let (surface, opened) = try session.openSurface(
      .init(id: "ls", mode: .flow, listen: false))
    expectNoDifference(
      Self.messages(opened).map(\.body), [["id": "ls", "mode": "flow", "listen": false]])
    for (index, text) in ["a", "ab", "abc", "abcd"].enumerated() {
      let node = Node(
        id: "", kind: Kind(rawValue: "md"), props: ["text": .string(text)], children: [])
      let regions = SurfaceRegions(main: Self.region([node]))
      let sent = Self.frames(try session.render(regions, on: surface))
      #expect(sent.map(Self.sequence(of:)) == [.integer(index + 1)])
    }
    let closed = try session.closeSurface(surface)
    expectNoDifference(
      Self.messages(closed).map(\.body), [["id": "ls", "keep": true]])
  }

  /// The value's half of Go's `TestResizeAndGone`; the tty layer's tests assert the rest.
  @Test
  func `a resize updates the capabilities and a gone closes the surface`() throws {
    var session = Self.answered()
    let (surface, _) = try session.openSurface()
    let resized = session.read(
      Self.event(
        #"{"ev":"resize","sf":"s1","cols":80,"cell":{"w":9,"h":18},"visible":true}"#))
    let current = session.capabilities
    let caps = try #require(current)
    #expect(caps.columns == 80)
    #expect(caps.cell == CellSize(width: 9, height: 18))
    guard resized.inputs.count == 2, case .event(let routed) = resized.inputs[1] else {
      Issue.record("inputs: \(String(customDumping: resized.inputs))")
      return
    }
    #expect(resized.inputs[0] == .capabilities(caps))
    #expect(routed.surface == surface)
    guard case .resize(let resize) = routed.event else {
      Issue.record("not a resize: \(String(customDumping: routed.event))")
      return
    }
    #expect(resize.columns == 80)
    let gone = session.read(Self.event(#"{"ev":"gone","sf":"s1","ids":["s1"]}"#))
    #expect(gone.inputs.count == 2)
    #expect(gone.inputs.first == .surfaceGone(surface))
    do {
      _ = try session.render(Self.view(), on: surface)
      Issue.record("a surface that is gone was rendered")
    } catch {
      #expect(error == .surfaceClosed(surface))
    }
  }

  /// The value's half of Go's `TestCloseSequence`; the tty layer's tests assert the rest.
  @Test
  func
    `close sends the pending frame, then each surface's close in the order they opened`()
    throws
  {
    var session = Self.answered()
    let (first, _) = try session.openSurface()
    let (_, _) = try session.openSurface(.init(keep: false))
    var sent: [JSONValue] = []
    for count in 1...3 {
      let text = String(repeating: "x", count: count)
      sent += Self.frames(try session.render(Self.view(text), on: first))
    }
    #expect(sent.map(Self.sequence(of:)) == [.integer(1), .integer(2)])
    let closed = session.close()
    #expect(closed.writes.count == 3, "each message its own write")
    let messages = Self.messages(closed)
    #expect(messages.map(\.verb) == ["f", "x", "x"])
    #expect(Self.sequence(of: messages[0].body) == .integer(3))
    expectNoDifference(messages[1].body, ["id": "s1", "keep": true])
    expectNoDifference(messages[2].body, ["id": "s2", "keep": false])
  }

  /// The value's half of Go's `TestAckWriteFailureReachesNext`; the tty layer's tests assert the rest.
  @Test
  func `a refused ack frame is sent again, with the same sequence, by the next call`()
    throws
  {
    var session = Self.answered()
    let (surface, _) = try session.openSurface()
    for text in ["one", "two", "three"] {
      _ = try session.render(Self.view(text), on: surface)
    }
    let acked = session.read(Self.ack("s1", 1))
    let frame = try #require(Self.frames(acked).first)
    #expect(Self.sequence(of: frame) == .integer(3))
    let undone = session.writeRefused(try #require(acked.writes.first).id)
    #expect(undone.writes.isEmpty)
    let blockedAfter = session.isBlocked(surface)
    #expect(!blockedAfter)
    let retried = try session.send([], on: surface)
    expectNoDifference(Self.frames(retried), [frame])
  }

  /// The value's half of Go's `TestAdoptPreservesMainAndSequence`.
  @Test
  func
    `adopting keeps main and the sequence of a kept surface and resets an unknown one`()
    throws
  {
    var session = Self.answered()
    let (saved, _) = try session.openSurface(.init(id: "kept"))
    let regions = SurfaceRegions(
      main: Self.region([Self.text("a", "old")]),
      dock: Self.region([Self.text("ed", "draft")]),
      layer: Self.region([Self.text("popup", "open")]))
    _ = try session.render(regions, on: saved)
    _ = try session.closeSurface(saved, keep: true)
    let (adopted, _) = try session.openSurface(.init(id: "kept", adopt: true))
    let next = SurfaceRegions(
      main: Self.region([Self.text("a", "new")]),
      dock: Self.region([Self.text("ed", "new draft")]))
    let rendered = try session.render(next, on: adopted)
    let frame = try #require(Self.frames(rendered).first)
    #expect(Self.sequence(of: frame) == .integer(2))
    let operations = Self.operations(of: frame)
    #expect(operations.contains(["text", "main.a", "replace", "new"]))
    #expect(!operations.contains(["del", "main"]))
    #expect(!operations.contains(["del", "layer"]))
    for (region, added) in [("dock", true), ("main", false)] {
      #expect(
        operations.contains {
          if case .array(let operation) = $0 {
            operation.first == "add" && operation.dropFirst().first == .string(region)
          } else {
            false
          }
        } == added,
        "an add for \(region)")
    }
    let (unknown, _) = try session.openSurface(.init(id: "unknown", adopt: true))
    let fresh = try #require(
      Self.frames(
        try session.render(
          SurfaceRegions(main: Self.region([Self.text("a", "fresh")])), on: unknown)
      ).first)
    let reset = Self.operations(of: fresh)
    #expect(reset.first == ["del", "main"])
    guard case .array(let add)? = reset.dropFirst().first else {
      Issue.record("no add after the reset")
      return
    }
    #expect(add.first == "add")
    #expect(add.dropFirst().first == "main")
  }

  /// The value's half of Go's `TestFrameWriteFailureRetainsState`; the tty layer's tests assert the rest.
  @Test
  func `refused frames keep their view and focus, and the sequence is not spent`() throws
  {
    var session = Self.answered()
    let (surface, _) = try session.openSurface()
    let view = Self.view("hello")
    let failed = try session.render(view, on: surface)
    let firstFrame = try #require(Self.frames(failed).first)
    #expect(Self.sequence(of: firstFrame) == .integer(1))
    _ = session.writeRefused(try #require(failed.writes.first).id)
    // A focus while the frame is refused cannot go out without the view it follows.
    let focused = try session.focus("main.a", on: surface)
    let focusFrame = try #require(Self.frames(focused).first)
    _ = session.writeRefused(try #require(focused.writes.first).id)
    #expect(Self.sequence(of: focusFrame) == .integer(1))
    let retried = try session.render(view, on: surface)
    let retry = try #require(Self.frames(retried).first)
    #expect(Self.sequence(of: retry) == .integer(1))
    let retryOperations = Self.operations(of: retry)
    guard case .array(let add)? = retryOperations.first else {
      Issue.record("no operations in the retried frame")
      return
    }
    #expect(add.first == "add")
    #expect(add.dropFirst().first == "main")
    #expect(retryOperations.contains(["focus", "main.a"]))
    // A changed render refused leaves the sequence where it was.
    let changed = try session.render(Self.view("changed"), on: surface)
    let changedFrame = try #require(Self.frames(changed).first)
    #expect(Self.sequence(of: changedFrame) == .integer(2))
    _ = session.writeRefused(try #require(changed.writes.first).id)
    let again = try session.render(Self.view("changed"), on: surface)
    #expect(Self.frames(again).compactMap(Self.sequence(of:)) == [.integer(2)])
  }
}
