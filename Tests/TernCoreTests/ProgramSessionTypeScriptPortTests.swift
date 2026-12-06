import CustomDump
import TernCore
import TernScripts
import TernWire
import Testing

/// The TypeScript SDK's session tests, as the session's response decides them: the
/// writes, the inputs and the capabilities.
struct ProgramSessionTypeScriptPortTests {
  // MARK: Helpers

  private static let da1 = Array("\u{1B}[?62;22c".utf8)

  private static func configuration(
    hello: HelloQuery = HelloQuery(versions: [1], app: "test"),
    probe: ProgramSession.Probe = .withDeviceAttributes
  ) -> ProgramSession.Configuration {
    ProgramSession.Configuration(
      hello: hello, probe: probe,
      start: .afterReply(timeout: ProgramSession.helloTimeout))
  }

  private static func reply(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;r;\(body)\u{1B}\\".utf8)
  }

  private static func event(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;e;\(body)\u{1B}\\".utf8)
  }

  /// The `hello` reply of the TypeScript SDK's stand-in terminal, with `credits`.
  private static func hello(credits: Int = 2) -> [UInt8] {
    reply(
      #"{"r":"hello","v":1,"term":"tern","ver":"0.4.3","kinds":["col","text","el"],"#
        + #""features":["flow","styles"],"apc":65536,"credits":\#(credits),"cols":120,"#
        + #""cell":{"w":9,"h":17},"dark":true,"reduceMotion":false}"#)
  }

  /// A session whose reply granted `credits`, started and answered.
  private static func answered(credits: Int = 2) -> ProgramSession {
    var session = ProgramSession(configuration())
    _ = session.start()
    _ = session.read(hello(credits: credits))
    return session
  }

  /// A view whose `main` is one `text` node of the given key.
  private static func textView(_ text: String, key: String = "t") -> SurfaceRegions {
    SurfaceRegions(main: column([textNode(text, key: key)]))
  }

  private static func textNode(_ text: String, key: String) -> Node {
    Node(
      id: "", kind: Kind(rawValue: "text"),
      props: ["key": .string(key), "text": .string(text)], children: [])
  }

  private static func column(_ children: [Node]) -> Node {
    Node(id: "", kind: Kind(rawValue: "col"), props: [:], children: children)
  }

  /// The bodies of the messages with `verb` that `response` writes.
  private static func bodies(
    _ verb: String, _ response: ProgramSessionResponse
  ) -> [JSONValue] {
    SessionScripts.sent(response.writes).compactMap {
      if case .message(let sent, _, let body) = $0, sent == verb { body } else { nil }
    }
  }

  private static func field(_ key: String, of json: JSONValue) -> JSONValue? {
    if case .object(let fields) = json { fields[key] } else { nil }
  }

  private static func operations(of frame: JSONValue) -> [JSONValue] {
    if case .array(let operations)? = field("ops", of: frame) { operations } else { [] }
  }

  private static func frame(
    _ surface: String, _ sequence: Int, _ operations: [JSONValue]
  ) -> JSONValue {
    .object(["sf": .string(surface), "s": .integer(sequence), "ops": .array(operations)])
  }

  private static func append(_ text: String, to node: String = "main.t") -> JSONValue {
    ["text", .string(node), "append", .string(text)]
  }

  private static func ack(_ surface: String, _ sequence: Int) -> [UInt8] {
    event(#"{"ev":"ack","sf":"\#(surface)","s":\#(sequence)}"#)
  }

  // MARK: Connecting

  /// The value's half of TypeScript's `connect > a hello reply before DA1 connects, with its capabilities`; the tty layer's tests assert the rest.
  @Test
  func `a hello reply before DA1 connects the session and sets its capabilities`()
    throws
  {
    var session = ProgramSession(
      Self.configuration(
        hello: HelloQuery(
          versions: [1], app: "test", appVersion: "1.2.3", features: [.edit])))
    let started = session.start()
    expectNoDifference(
      SessionScripts.sent(started.writes),
      [
        .message(
          verb: "q", parameters: [],
          body: [
            "q": "hello", "v": [.integer(1)], "app": "test", "ver": "1.2.3",
            "features": ["edit"],
          ]),
        .raw(Array("\u{1B}[c".utf8)),
      ])
    #expect(started.writes.count == 1, "hello and DA1 go out in one write")
    let response = session.read(Self.hello())
    let current = session.capabilities
    let caps = try #require(current)
    expectNoDifference(response.inputs, [.handshake(.answered), .capabilities(caps)])
    #expect(caps.columns == 120)
    #expect(Set(caps.features.map(\.rawValue)) == ["flow", "styles"])
  }

  /// The value's half of TypeScript's `connect > handshake decides in arrival order and preserves trailing input`; the tty layer's tests assert the rest.
  @Test
  func `the reply, then a DA1 answer, an event and a key come out in arrival order`()
    throws
  {
    var session = ProgramSession(Self.configuration())
    _ = session.start()
    let batch =
      Self.hello() + Self.da1 + Self.event(#"{"ev":"theme","dark":false}"#)
      + Array("😀".utf8)
    let response = session.read(batch)
    let current = session.capabilities
    let caps = try #require(current)
    #expect(caps.dark == false)
    guard response.inputs.count == 5 else {
      Issue.record(
        "\(response.inputs.count) inputs: \(String(customDumping: response.inputs))")
      return
    }
    #expect(response.inputs[0] == .handshake(.answered))
    #expect(response.inputs[2] == .capabilities(caps))
    guard case .event(let routed) = response.inputs[3] else {
      Issue.record("no event: \(String(customDumping: response.inputs[3]))")
      return
    }
    #expect(routed.event == .theme(ThemeEvent(dark: false)))
    #expect(response.inputs[4] == .bytes(Array("😀".utf8)))

    // A DA1 answer that comes first means no TSP, whatever follows it.
    var plain = ProgramSession(Self.configuration())
    _ = plain.start()
    let first = plain.read(Self.da1 + Self.hello())
    expectNoDifference(first.inputs, [.handshake(.notTern(.deviceAttributesFirst))])
    #expect(plain.capabilities == nil)
  }

  /// The value's half of TypeScript's `connect > inside tmux > sends hello alone, ignores DA1 and restores titles on close`; the tty layer's tests assert the rest.
  @Test
  func `a hello alone writes no DA1 and connects past a DA1 answer that came first`()
    throws
  {
    var session = ProgramSession(Self.configuration(probe: .alone))
    let started = session.start()
    expectNoDifference(
      SessionScripts.sent(started.writes),
      [
        .message(
          verb: "q", parameters: [],
          body: ["q": "hello", "v": [.integer(1)], "app": "test"])
      ])
    let response = session.read(Self.da1 + Self.hello())
    expectNoDifference(
      Array(response.inputs.prefix(2)),
      [.deviceAttributes(Self.da1), .handshake(.answered)])
    #expect(session.phase == .answered)
  }

  /// The value's half of TypeScript's `input > the DA1 answer after the reply is swallowed`; the tty layer's tests assert the rest.
  @Test
  func `a DA1 answer after the reply is swallowed and the next key is the first input`() {
    var session = ProgramSession(Self.configuration())
    _ = session.start()
    _ = session.read(Self.hello())
    let swallowed = session.read(Self.da1)
    expectNoDifference(swallowed, ProgramSessionResponse())
    let key = session.read(Array("z".utf8))
    expectNoDifference(key.inputs, [.bytes(Array("z".utf8))])
  }

  // MARK: Surfaces

  @Test
  func `the first frame numbers 1 and adds main after the open message`() throws {
    var session = Self.answered()
    let (surface, opened) = try session.openSurface(
      .init(mode: .flow, title: "Build"))
    expectNoDifference(
      Self.bodies("o", opened),
      [["id": "s1", "mode": "flow", "title": "Build"]])
    let sent = try session.render(Self.textView("a"), on: surface)
    expectNoDifference(
      Self.bodies("f", sent),
      [
        Self.frame(
          "s1", 1,
          [
            [
              "add", "main", "s1", .null,
              [
                "id": "main", "k": "col",
                "c": [
                  [
                    "id": "main.t", "k": "text",
                    "p": ["key": "t", "text": "a"],
                  ]
                ],
              ],
            ]
          ])
      ])
  }

  @Test
  func `adopting keeps main and sequence but drops dock and layer`() throws {
    var session = Self.answered()
    let (saved, _) = try session.openSurface(.init(id: "saved"))
    var view = Self.textView("a")
    view.dock = Self.column([Self.textNode("dock", key: "d")])
    view.layer = Self.column([Self.textNode("layer", key: "l")])
    _ = try session.render(view, on: saved)
    _ = try session.closeSurface(saved, keep: true)
    let (adopted, _) = try session.openSurface(.init(id: "saved", adopt: true))
    var next = Self.textView("ab")
    next.dock = Self.column([Self.textNode("new", key: "d")])
    let frame = try #require(
      Self.bodies("f", try session.render(next, on: adopted)).first)
    #expect(Self.field("s", of: frame) == .integer(2))
    expectNoDifference(
      Self.operations(of: frame),
      [
        Self.append("b"),
        [
          "add", "dock", "saved", .null,
          [
            "id": "dock", "k": "col",
            "c": [["id": "dock.d", "k": "text", "p": ["key": "d", "text": "new"]]],
          ],
        ],
      ])

    // A surface the session never kept resets main in its first frame.
    let (unknown, _) = try session.openSurface(.init(id: "unknown", adopt: true))
    let first = try #require(
      Self.bodies("f", try session.render(Self.textView("fresh"), on: unknown)).first)
    #expect(Self.operations(of: first).first == ["del", "main"])
  }

  @Test
  func `an ack past the first frame sends the next one the view holds`() throws {
    var session = Self.answered(credits: 1)
    let (surface, _) = try session.openSurface()
    let first = try session.render(Self.textView("1"), on: surface)
    #expect(Self.bodies("f", first).count == 1)
    let second = try session.render(Self.textView("12"), on: surface)
    #expect(Self.bodies("f", second).isEmpty, "no credit, so no second frame")
    let acked = session.read(Self.ack("s1", 1))
    expectNoDifference(
      Self.bodies("f", acked), [Self.frame("s1", 2, [Self.append("2")])])
  }

  @Test
  func `a blocked focus on a node that was never sent is dropped with its node`()
    throws
  {
    var session = Self.answered()
    let (surface, _) = try session.openSurface()
    func view(_ text: String, modal: Bool = false) -> SurfaceRegions {
      var nodes = [Self.textNode(text, key: "a")]
      if modal { nodes.append(Self.textNode("modal", key: "m")) }
      return SurfaceRegions(main: Self.column(nodes))
    }
    var sent: [JSONValue] = []
    sent += Self.bodies("f", try session.render(view("a"), on: surface))
    sent += Self.bodies("f", try session.render(view("ab"), on: surface))
    let blockedNow = session.isBlocked(surface)
    #expect(blockedNow)
    _ = try session.render(view("ab", modal: true), on: surface)
    _ = try session.focus("main.m", on: surface)
    _ = try session.render(view("abc"), on: surface)
    _ = try session.focus("main.a", on: surface)
    let acked = session.read(Self.ack("s1", 1))
    expectNoDifference(
      Self.bodies("f", acked),
      [Self.frame("s1", 3, [Self.append("c", to: "main.a"), ["focus", "main.a"]])])
    #expect(sent.count == 2)
  }

  /// The value's half of TypeScript's `surfaces > failed frames retain sequence, sent view and queued ops for retry`; the tty layer's tests assert the rest.
  @Test
  func `a refused frame keeps its sequence, view and queued operations for the next`()
    throws
  {
    var session = Self.answered(credits: 1)
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.textView("a"), on: surface)
    _ = try session.render(Self.textView("ab"), on: surface)
    _ = try session.focus("main.t", on: surface)

    // The frame an ack releases is refused.
    let acked = session.read(Self.ack("s1", 1))
    let released = try #require(acked.writes.first)
    expectNoDifference(
      Self.bodies("f", acked),
      [Self.frame("s1", 2, [Self.append("b"), ["focus", "main.t"]])])
    _ = session.writeRefused(released.id)
    let blocked = session.isBlocked(surface)
    #expect(!blocked)
    let retry = try session.render(Self.textView("abc"), on: surface)
    expectNoDifference(
      Self.bodies("f", retry),
      [Self.frame("s1", 2, [Self.append("bc"), ["focus", "main.t"]])])

    // A frame sent straight from a render is refused too.
    _ = session.read(Self.ack("s1", 2))
    let direct = try session.render(Self.textView("abcd"), on: surface)
    expectNoDifference(
      Self.bodies("f", direct), [Self.frame("s1", 3, [Self.append("d")])])
    _ = session.writeRefused(try #require(direct.writes.first).id)
    let again = try session.render(Self.textView("abcde"), on: surface)
    expectNoDifference(
      Self.bodies("f", again), [Self.frame("s1", 3, [Self.append("de")])])
  }

  /// The value's half of TypeScript's `surfaces > a gone for the surface closes it`; the tty layer's tests assert the rest.
  @Test
  func `a surface that goes is closed, refuses a render and writes no x`() throws {
    var session = Self.answered()
    let (surface, _) = try session.openSurface()
    let response = session.read(Self.event(#"{"ev":"gone","sf":"s1","ids":["s1"]}"#))
    #expect(response.inputs.first == .surfaceGone(surface))
    guard case .event(let routed)? = response.inputs.last else {
      Issue.record("no event after the surface's going")
      return
    }
    #expect(routed.event == .gone(GoneEvent(surface: "s1", ids: ["s1"])))
    let open = session.isOpen(surface)
    #expect(!open)
    do {
      _ = try session.render(Self.textView("x"), on: surface)
      Issue.record("a surface that is gone was rendered")
    } catch {
      #expect(error == .surfaceClosed(surface))
    }
    let closed = session.close()
    #expect(Self.bodies("x", closed).isEmpty)
  }

  @Test
  func `resize, theme and motion events keep the capabilities current`() throws {
    var session = Self.answered()
    _ = session.read(
      Self.event(#"{"ev":"resize","sf":"s1","cols":90,"cell":{"w":9,"h":18}}"#))
    _ = session.read(Self.event(#"{"ev":"theme","dark":false}"#))
    let last = session.read(Self.event(#"{"ev":"motion","reduce":true}"#))
    let current = session.capabilities
    let caps = try #require(current)
    #expect(caps.columns == 90)
    #expect(caps.cell == CellSize(width: 9, height: 18))
    #expect(caps.dark == false)
    #expect(caps.reduceMotion)
    #expect(last.inputs.first == .capabilities(caps))
  }

  @Test
  func `a stylesheet goes out set and cleared`() throws {
    var session = Self.answered()
    let (surface, _) = try session.openSurface(.init(id: "pick", mode: .flow))
    let set = try session.setStylesheet("main", to: ".a{color:red}", on: surface)
    let cleared = try session.setStylesheet("main", to: nil, on: surface)
    expectNoDifference(
      Self.bodies("s", set) + Self.bodies("s", cleared),
      [
        ["sf": "pick", "name": "main", "css": ".a{color:red}"],
        ["sf": "pick", "name": "main"],
      ])
  }

  // MARK: Closing

  @Test
  func `a closed surface's pending view goes as a last frame before its x`() throws {
    var session = Self.answered(credits: 1)
    let (surface, _) = try session.openSurface(.init(mode: .flow))
    let first = try session.render(Self.textView("a"), on: surface)
    let blocked = try session.render(Self.textView("done"), on: surface)
    #expect(Self.bodies("f", first).count == 1)
    #expect(blocked.writes.isEmpty)
    let closed = try session.closeSurface(surface)
    expectNoDifference(
      SessionScripts.sent(closed.writes).compactMap { sent -> String? in
        if case .message(let verb, _, _) = sent { verb } else { nil }
      },
      ["f", "x"])
    expectNoDifference(
      Self.bodies("f", closed).map(Self.operations(of:)),
      [[["text", "main.t", "replace", "done"]]])
  }

  /// The value's half of TypeScript's `close > closes surfaces with keep, undoes the modes, drains, restores the tty`; the tty layer's tests assert the rest.
  @Test
  func `closing one surface without keep and then the session writes each x in order`()
    throws
  {
    var session = Self.answered()
    _ = try session.openSurface(.init(mode: .flow))
    let (other, _) = try session.openSurface(.init(mode: .inline))
    let closedOther = try session.closeSurface(other, keep: false)
    expectNoDifference(
      Self.bodies("x", closedOther), [["id": "s2", "keep": .bool(false)]])
    let closed = session.close()
    expectNoDifference(
      Self.bodies("x", closed), [["id": "s1", "keep": .bool(true)]])
    #expect(closed.writes.count == 1)
  }
}
