import CustomDump
import TernComputeBound
import TernCore
import TernScripts
import TernWire
import Testing

/// The surfaces and frames of ``ProgramSession``: the oracle's scripts that open,
/// render into and close surfaces, the value halves of the Rust SDK's surface tests,
/// and what a scripted terminal makes of them.
struct ProgramSessionSurfaceTests {
  // MARK: Script selection

  /// The scripts this suite plays: every one that holds a surface call and no blob
  /// call, which the blobs' suite plays.
  private static func surfaceScripts() throws -> [String] {
    try SessionScripts.all().filter { script in
      let calls = script.steps.compactMap { step -> String? in
        if case .string(let name)? = step.step["call"] { name } else { nil }
      }
      return calls.contains(where: SessionScripts.surfaceCalls.contains)
        && !calls.contains(where: SessionScripts.blobCalls.contains)
    }.map(\.name)
  }

  // MARK: Helpers

  private static func configuration(
    start: ProgramSession.Start = .afterReply(timeout: ProgramSession.helloTimeout)
  ) -> ProgramSession.Configuration {
    ProgramSession.Configuration(
      hello: HelloQuery(versions: [1], app: "test"), probe: .withDeviceAttributes,
      start: start)
  }

  private static func reply(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;r;\(body)\u{1B}\\".utf8)
  }

  private static func hello(credits: Int) -> [UInt8] {
    reply(
      #"{"r":"hello","v":1,"term":"tern","ver":"0.4.3","kinds":["col","text","el"],"#
        + #""features":["flow","styles"],"apc":65536,"credits":\#(credits),"cols":100,"#
        + #""dark":false,"reduceMotion":false}"#)
  }

  private static func event(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;e;\(body)\u{1B}\\".utf8)
  }

  private static func ack(_ surface: String, _ sequence: Int) -> [UInt8] {
    event(#"{"ev":"ack","sf":"\#(surface)","s":\#(sequence)}"#)
  }

  /// A session whose `hello` reply granted `credits`.
  private static func answered(credits: Int) -> ProgramSession {
    var session = ProgramSession(configuration())
    _ = session.start()
    _ = session.read(hello(credits: credits))
    return session
  }

  /// A view whose `main` is one `text` node, which `key` `t` names.
  private static func textView(_ text: String) -> SurfaceRegions {
    SurfaceRegions(main: column([textNode(text)]))
  }

  private static func textNode(_ text: String, key: String = "t") -> Node {
    Node(
      id: "", kind: Kind(rawValue: "text"),
      props: ["key": .string(key), "text": .string(text)],
      children: [])
  }

  private static func column(_ children: [Node]) -> Node {
    Node(id: "", kind: Kind(rawValue: "col"), props: [:], children: children)
  }

  /// The messages `response` writes: verb and body.
  private static func messages(
    _ response: ProgramSessionResponse
  ) -> [(verb: String, body: JSONValue)] {
    SessionScripts.sent(response.writes).compactMap {
      if case .message(let verb, _, let body) = $0 { (verb, body) } else { nil }
    }
  }

  /// The bodies of the frames `response` writes.
  private static func frames(_ response: ProgramSessionResponse) -> [JSONValue] {
    messages(response).filter { $0.verb == "f" }.map(\.body)
  }

  private static func field(_ key: String, of json: JSONValue) -> JSONValue? {
    if case .object(let fields) = json { fields[key] } else { nil }
  }

  private static func operations(of frame: JSONValue) -> [JSONValue] {
    if case .array(let operations)? = field("ops", of: frame) { operations } else { [] }
  }

  /// A frame body whose operations are `operations`.
  private static func frame(_ surface: String, _ sequence: Int, _ operations: [JSONValue])
    -> JSONValue
  {
    .object([
      "sf": .string(surface), "s": .integer(sequence), "ops": .array(operations),
    ])
  }

  private static func append(_ text: String) -> JSONValue {
    ["text", "main.t", "append", .string(text)]
  }

  // MARK: Scripts played

  @Test(.computeBound, arguments: try surfaceScripts())
  func `the script plays as the oracle recorded it`(name: String) throws {
    let script = try #require(try SessionScripts.all().first { $0.name == name })
    let outcome = try SessionScripts.play(script)
    if let leftOut = outcome.leftOut {
      // swiftlint:disable:next no_print
      print("left out: \(name), because of \(leftOut)")
    }
    #expect(outcome.differences.isEmpty, "\(outcome.differences.joined(separator: "\n"))")
  }

  @Test(.computeBound)
  func `the scripts of this suite are not all left out`() throws {
    var played = 0
    for name in try Self.surfaceScripts() {
      let script = try #require(try SessionScripts.all().first { $0.name == name })
      if try SessionScripts.play(script).leftOut == nil { played += 1 }
    }
    #expect(played >= 20)
  }

  // MARK: The Rust SDK's tests, on the value

  @Test
  func `renders while blocked coalesce into one frame on ack`() throws {
    var session = Self.answered(credits: 2)
    let (surface, _) = try session.openSurface(.init(mode: .flow))
    var sent: [JSONValue] = []
    for text in ["a", "ab"] {
      sent += Self.frames(try session.render(Self.textView(text), on: surface))
    }
    let blockedNow = session.isBlocked(surface)
    #expect(blockedNow)
    let blocked = [
      try session.render(Self.textView("abc"), on: surface),
      try session.render(Self.textView("abcd"), on: surface),
      try session.focus("main.t", on: surface),
    ]
    #expect(blocked.allSatisfy { $0.writes.isEmpty && $0.inputs.isEmpty })
    #expect(sent.count == 2, "two credits, two frames")
    #expect(Self.field("s", of: sent[0]) == .integer(1))
    expectNoDifference(Self.operations(of: sent[1]), [Self.append("b")])

    let acked = session.read(Self.ack("s1", 1))
    #expect(acked.inputs.isEmpty, "acks are consumed")
    expectNoDifference(
      Self.frames(acked),
      [
        Self.frame(
          "s1", 3, [Self.append("cd"), ["focus", "main.t"]])
      ])

    // An unchanged view sends no frame, even with credit.
    let second = session.read(Self.ack("s1", 3))
    #expect(second.writes.isEmpty)
    let unchanged = try session.render(Self.textView("abcd"), on: surface)
    #expect(unchanged.writes.isEmpty)
  }

  @Test
  func `listen false sends without acks`() throws {
    var session = Self.answered(credits: 1)
    let (surface, opened) = try session.openSurface(.init(mode: .flow, listen: false))
    var sent = Self.messages(opened)
    for text in ["a", "ab", "abc"] {
      sent += Self.messages(try session.render(Self.textView(text), on: surface))
    }
    expectNoDifference(
      sent[0].body, ["id": "s1", "mode": "flow", "listen": .bool(false)])
    #expect(
      sent.dropFirst().compactMap { Self.field("s", of: $0.body) } == [
        .integer(1), .integer(2), .integer(3),
      ])
    let check1 = session.isBlocked(surface)
    #expect(!check1)
  }

  @Test
  func `sans font goes out in the open message`() throws {
    var session = Self.answered(credits: 1)
    let (_, first) = try session.openSurface(.init(mode: .screen, font: .sans))
    let (_, second) = try session.openSurface(.init(mode: .screen))
    expectNoDifference(
      Self.messages(first).map(\.body),
      [["id": "s1", "mode": "screen", "font": "sans"]])
    expectNoDifference(
      Self.messages(second).map(\.body), [["id": "s2", "mode": "screen"]])
  }

  @Test
  func `duplicate ids reject the view and send nothing`() throws {
    var session = Self.answered(credits: 2)
    let (surface, _) = try session.openSurface(.init(mode: .flow))
    let view = SurfaceRegions(
      main: Self.column([Self.textNode("1", key: "a"), Self.textNode("2", key: "a")]))
    do {
      _ = try session.render(view, on: surface)
      Issue.record("a view with two siblings of one id was rendered")
    } catch {
      #expect(error == .view(.duplicateID(parent: "main", key: "a")))
    }
    // Nothing changed: the next view is the first frame.
    let next = try session.render(Self.textView("ok"), on: surface)
    #expect(Self.frames(next).compactMap { Self.field("s", of: $0) } == [.integer(1)])
  }

  @Test
  func `gone closes the surface`() throws {
    var session = Self.answered(credits: 2)
    let (surface, _) = try session.openSurface(.init())
    let response = session.read(Self.event(#"{"ev":"gone","sf":"s1","ids":["s1"]}"#))
    #expect(response.inputs.count == 2)
    #expect(response.inputs.first == .surfaceGone(surface))
    guard case .event(let routed)? = response.inputs.last else {
      Issue.record("no event after the surface's going")
      return
    }
    #expect(routed.surface == nil)
    let check2 = session.isOpen(surface)
    #expect(!check2)
    do {
      _ = try session.render(Self.textView("x"), on: surface)
      Issue.record("a surface that is gone was rendered")
    } catch {
      #expect(error == .surfaceClosed(surface))
    }
  }

  @Test
  func `close flushes closes surfaces in order`() throws {
    var session = Self.answered(credits: 1)
    let (first, _) = try session.openSurface(.init(mode: .flow))
    _ = try session.openSurface(.init(id: "full", mode: .screen, keep: false))
    _ = try session.render(Self.textView("1"), on: first)
    let blocked = try session.render(Self.textView("12"), on: first)
    #expect(blocked.writes.isEmpty)
    let closed = session.close()
    let sent = Self.messages(closed)
    #expect(closed.writes.count == 3, "each message its own write")
    #expect(sent.map(\.verb) == ["f", "x", "x"], "the stored view goes out before x")
    expectNoDifference(Self.operations(of: sent[0].body), [Self.append("2")])
    expectNoDifference(sent[1].body, ["id": "s1", "keep": .bool(true)])
    expectNoDifference(sent[2].body, ["id": "full", "keep": .bool(false)])
  }

  @Test
  func `default surface listens and is kept`() throws {
    var session = Self.answered(credits: 1)
    let (surface, _) = try session.openSurface()
    var count = 0
    for text in ["a", "ab"] {
      count += Self.frames(try session.render(Self.textView(text), on: surface)).count
    }
    #expect(count == 1)
    let check3 = session.isBlocked(surface)
    #expect(check3)
    let sent = Self.messages(session.close())
    expectNoDifference(sent.last?.body, ["id": "s1", "keep": .bool(true)])
    #expect(sent.last?.verb == "x")
  }

  @Test
  func `adopting reuses main and sequence but not live regions`() throws {
    var session = Self.answered(credits: 2)
    let (saved, _) = try session.openSurface(.init(id: "saved"))
    var view = Self.textView("a")
    view.dock = Self.column([Self.textNode("dock", key: "d")])
    view.layer = Self.column([Self.textNode("layer", key: "l")])
    _ = try session.render(view, on: saved)
    _ = try session.closeSurface(saved, keep: true)
    let (adopted, _) = try session.openSurface(.init(id: "saved", adopt: true))
    var next = Self.textView("ab")
    next.dock = Self.column([Self.textNode("new dock", key: "d")])
    let frame = try #require(Self.frames(try session.render(next, on: adopted)).first)
    let operations = Self.operations(of: frame)
    #expect(Self.field("s", of: frame) == .integer(2))
    #expect(operations.count == 2)
    #expect(operations.first == Self.append("b"))
    guard case .array(let add)? = operations.last, add.count > 1 else {
      Issue.record("no operation for the dock")
      return
    }
    #expect(add[0] == "add")
    #expect(add[1] == "dock")
  }

  @Test
  func `adopting unknown surface resets main once`() throws {
    var session = Self.answered(credits: 2)
    let (surface, _) = try session.openSurface(.init(id: "unknown", adopt: true))
    let first = try #require(
      Self.frames(try session.render(Self.textView("a"), on: surface)).first)
    let second = try #require(
      Self.frames(try session.render(Self.textView("ab"), on: surface)).first)
    #expect(Self.field("s", of: first) == .integer(1))
    let operations = Self.operations(of: first)
    #expect(operations.first == ["del", "main"])
    guard case .array(let add)? = operations.dropFirst().first else {
      Issue.record("no add after the reset")
      return
    }
    #expect(add.first == "add")
    expectNoDifference(Self.operations(of: second), [Self.append("b")])
  }

  @Test
  func `failed frame preserves view ops sequence and credit`() throws {
    var session = Self.answered(credits: 1)
    let (surface, _) = try session.openSurface(.init(mode: .flow))
    let failed = try session.render(Self.textView("a"), on: surface)
    #expect(Self.frames(failed).compactMap { Self.field("s", of: $0) } == [.integer(1)])
    let undone = session.writeRefused(try #require(failed.writes.first).id)
    #expect(undone.writes.isEmpty)
    let retry = try #require(Self.frames(try session.focus("main.t", on: surface)).first)
    #expect(Self.field("s", of: retry) == .integer(1))
    let operations = Self.operations(of: retry)
    guard case .array(let add)? = operations.first else {
      Issue.record("no add in the retried frame")
      return
    }
    #expect(add.first == "add")
    #expect(operations.dropFirst().first == ["focus", "main.t"])

    _ = try session.render(Self.textView("ab"), on: surface)
    _ = try session.focus(nil, on: surface)
    let acked = session.read(Self.ack("s1", 1))
    #expect(Self.frames(acked).compactMap { Self.field("s", of: $0) } == [.integer(2)])
    _ = session.writeRefused(try #require(acked.writes.first).id)
    let retried = try session.send([], on: surface)
    expectNoDifference(
      Self.frames(retried),
      [Self.frame("s1", 2, [Self.append("b"), ["focus", .null]])])
  }

  @Test
  func `close writes the held frame and the x as separate writes`() throws {
    var session = Self.answered(credits: 1)
    let (surface, _) = try session.openSurface(.init(mode: .flow))
    _ = try session.render(Self.textView("a"), on: surface)
    _ = try session.render(Self.textView("ab"), on: surface)
    let closed = session.close()
    let sent = Self.messages(closed)
    // The owner writes every write; one the terminal refuses does not stop the next.
    #expect(closed.writes.count == 2)
    #expect(sent.map(\.verb) == ["f", "x"])
  }

  // MARK: What the value adds

  @Test
  func `a surface name from before a close and reopen under the same id is refused`()
    throws
  {
    var session = Self.answered(credits: 2)
    let (old, _) = try session.openSurface(.init(id: "a"))
    _ = try session.closeSurface(old)
    let (reopened, _) = try session.openSurface(.init(id: "a"))
    #expect(old != reopened)
    #expect(old.wireID == reopened.wireID)
    let check4 = session.isOpen(old)
    #expect(!check4)
    let check5 = session.isOpen(reopened)
    #expect(check5)
    do {
      _ = try session.render(Self.textView("x"), on: old)
      Issue.record("a surface of an earlier opening was rendered")
    } catch {
      #expect(error == .surfaceClosed(old))
    }
    let frame = try session.render(Self.textView("x"), on: reopened)
    #expect(Self.frames(frame).count == 1)
  }

  @Test
  func `an open id is refused and changes nothing`() throws {
    var session = Self.answered(credits: 2)
    let (surface, _) = try session.openSurface(.init(id: "a"))
    do {
      _ = try session.openSurface(.init(id: "a"))
      Issue.record("a second surface opened under an id that is open")
    } catch {
      #expect(error == .surfaceAlreadyOpen("a"))
    }
    let check6 = session.isOpen(surface)
    #expect(check6)
    let (next, _) = try session.openSurface()
    #expect(next.wireID == "s1")
  }

  @Test
  func `credits assumed before the reply give way to the reply's`() throws {
    var assumed = TerminalCapabilities(
      HelloReply(version: 1, terminal: "tern", kinds: nil, credits: 1))
    assumed.columns = 40
    var session = ProgramSession(
      Self.configuration(start: .assuming(assumed, timeout: .seconds(1))))
    _ = session.start()
    let (surface, _) = try session.openSurface(.init(mode: .flow))
    #expect(Self.frames(try session.render(Self.textView("a"), on: surface)).count == 1)
    #expect(Self.frames(try session.render(Self.textView("ab"), on: surface)).isEmpty)
    let check7 = session.isBlocked(surface)
    #expect(check7, "one credit assumed")
    _ = session.read(Self.hello(credits: 3))
    #expect(session.phase == .answered)
    let check8 = session.isBlocked(surface)
    #expect(!check8, "three credits granted")
    expectNoDifference(
      Self.frames(try session.render(Self.textView("abc"), on: surface)),
      [Self.frame("s1", 2, [Self.append("bc")])])
  }

  @Test
  func `an event for a surface that is not open is routed without one`() throws {
    var session = Self.answered(credits: 2)
    let (surface, _) = try session.openSurface(.init())
    let unknown = session.read(
      Self.event(#"{"ev":"action","sf":"zz","id":"main.t","act":"click"}"#))
    #expect(unknown.inputs.count == 1)
    guard case .event(let routed)? = unknown.inputs.first else {
      Issue.record("no event")
      return
    }
    #expect(routed.surface == nil)
    #expect(routed.node == "main.t")
    let known = session.read(
      Self.event(#"{"ev":"action","sf":"s1","id":"main.t","act":"click"}"#))
    guard case .event(let routed)? = known.inputs.first else {
      Issue.record("no event")
      return
    }
    #expect(routed.surface == surface)
  }

  @Test
  func `surface calls are refused before the handshake ends`() throws {
    var session = ProgramSession(Self.configuration())
    do {
      _ = try session.openSurface()
      Issue.record("a surface opened before start")
    } catch {
      #expect(error == .notRunning(.unstarted))
    }
    _ = session.start()
    do {
      _ = try session.openSurface()
      Issue.record("a surface opened while waiting for the reply")
    } catch {
      #expect(error == .notRunning(.waiting))
    }
  }

  @Test
  func `a stylesheet goes out at once even without credit`() throws {
    var session = Self.answered(credits: 1)
    let (surface, _) = try session.openSurface(.init(mode: .flow))
    _ = try session.render(Self.textView("a"), on: surface)
    let check9 = session.isBlocked(surface)
    #expect(check9)
    let sheet = try session.setStylesheet("base", to: "col { gap: 1 }", on: surface)
    #expect(Self.messages(sheet).map(\.verb) == ["s"])
  }
}
