import CustomDump
import Foundation
import TernCore
import TernScripts
import TernWire
import Testing

/// Python SDK session tests held against ``ProgramSession``: the ones the value decides
/// whole, and the value's half of the ones a tty also decides.
struct ProgramSessionPythonPortTests {
  // MARK: Helpers

  private static func configuration(
    hello: HelloQuery = HelloQuery(versions: [1], app: "demo")
  ) -> ProgramSession.Configuration {
    ProgramSession.Configuration(hello: hello)
  }

  private static func reply(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;r;\(body)\u{1B}\\".utf8)
  }

  /// The reply of a terminal that draws every kind the tests use, with `credits`, a
  /// body limit of `limit` bytes, `columns` columns, and a dark theme unless `dark`.
  private static func hello(
    credits: Int = 2, limit: Int = 65_536, columns: Int = 120, dark: Bool = true
  ) -> [UInt8] {
    reply(
      #"{"r":"hello","v":1,"term":"tern","ver":"0.4.3","kinds":["col","text","md","el"],"#
        + #""features":["flow","styles","blobs"],"apc":\#(limit),"credits":\#(credits),"#
        + #""cols":\#(columns),"cell":{"w":8,"h":17},"dark":\#(dark),"reduceMotion":false}"#
    )
  }

  private static func event(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;e;\(body)\u{1B}\\".utf8)
  }

  private static func ack(_ surface: String, _ sequence: Int) -> [UInt8] {
    event(#"{"ev":"ack","sf":"\#(surface)","s":\#(sequence)}"#)
  }

  /// A session whose `hello` reply granted `credits` and a body limit of `limit`.
  private static func answered(
    credits: Int = 2, limit: Int = 65_536
  ) -> ProgramSession {
    var session = ProgramSession(configuration())
    _ = session.start()
    _ = session.read(hello(credits: credits, limit: limit))
    return session
  }

  private static func node(_ kind: String, _ props: [String: JSONValue] = [:]) -> Node {
    Node(id: "", kind: Kind(rawValue: kind), props: props, children: [])
  }

  /// A view whose `main` is one node of `kind` with `text`, named by `key` `t`.
  private static func view(_ text: String, kind: String = "text") -> SurfaceRegions {
    SurfaceRegions(
      main: Node(
        id: "", kind: Kind(rawValue: "col"), props: [:],
        children: [node(kind, ["key": "t", "text": .string(text)])]))
  }

  /// The messages `response` writes: verb and body.
  private static func messages(
    _ response: ProgramSessionResponse
  ) -> [(verb: String, body: JSONValue)] {
    SessionScripts.sent(response.writes).compactMap {
      if case .message(let verb, _, let body) = $0 { (verb, body) } else { nil }
    }
  }

  /// The bodies of the messages of `verb` that `response` writes.
  private static func bodies(
    _ verb: String, _ response: ProgramSessionResponse
  ) -> [JSONValue] {
    messages(response).filter { $0.verb == verb }.map(\.body)
  }

  private static func sequences(_ response: ProgramSessionResponse) -> [JSONValue] {
    bodies("f", response).compactMap {
      if case .object(let fields) = $0 { fields["s"] } else { nil }
    }
  }

  private static func contains(_ text: String, in json: JSONValue) -> Bool {
    switch json {
    case .string(let string): string == text
    case .array(let elements): elements.contains { contains(text, in: $0) }
    case .object(let fields): fields.values.contains { contains(text, in: $0) }
    default: false
    }
  }

  // MARK: Handshake

  /// The value's half of Python's `test_handshake_writes_hello_then_da1_and_enables_modes`; the tty layer's tests assert the rest.
  @Test
  func `the handshake writes hello with DA1 in one write and keeps what the reply says`()
    throws
  {
    var session = ProgramSession(
      Self.configuration(
        hello: HelloQuery(
          versions: [1], app: "demo", appVersion: "1.2", features: [.send])))
    let started = session.start()
    #expect(started.writes.count == 1)
    expectNoDifference(
      SessionScripts.sent(started.writes),
      [
        .message(
          verb: "q", parameters: [],
          body: [
            "app": "demo", "features": ["send"], "q": "hello",
            "v": [.integer(1)], "ver": "1.2",
          ]),
        .raw(Array("\u{1B}[c".utf8)),
      ])
    let answered = session.read(
      Self.hello(credits: 3, limit: 1_000, columns: 99, dark: false))
    let held = session.capabilities
    let capabilities = try #require(held)
    #expect(capabilities.credits == 3)
    #expect(capabilities.bodyLimit == 1_000)
    #expect(capabilities.columns == 99)
    #expect(capabilities.dark == false)
    #expect(capabilities.features.contains(TerminalFeature(rawValue: "flow")))
    #expect(capabilities.draws(Kind(rawValue: "el")))
    expectNoDifference(
      answered.inputs, [.handshake(.answered), .capabilities(capabilities)])
  }

  /// The value's half of Python's `test_input_before_the_reply_is_kept`; the tty layer's tests assert the rest.
  @Test
  func `bytes that came before the reply are handed out once`() throws {
    var session = ProgramSession(Self.configuration())
    _ = session.start()
    let before = session.read([UInt8(ascii: "x")])
    let after = session.read(Self.hello())
    let held = session.capabilities
    let capabilities = try #require(held)
    let inputs = before.inputs + after.inputs
    var bytes: [UInt8] = []
    for case .bytes(let more) in inputs { bytes += more }
    #expect(bytes == [UInt8(ascii: "x")])
    #expect(inputs.contains(.handshake(.answered)))
    #expect(inputs.contains(.capabilities(capabilities)))
    #expect(inputs.count == 3)
  }

  // MARK: Surfaces and frames

  /// `test_surface_ids_count_up_and_open_says_mode`.
  @Test
  func `surface ids count up and the open message says the mode`() throws {
    var session = Self.answered()
    let (first, opened) = try session.openSurface(
      .init(mode: .flow, title: "T", role: "r.x"))
    let (second, next) = try session.openSurface(.init(listen: false))
    #expect(first.wireID == "s1")
    #expect(second.wireID == "s2")
    expectNoDifference(
      Self.bodies("o", opened),
      [["id": "s1", "mode": "flow", "title": "T", "role": "r.x"]])
    expectNoDifference(
      Self.bodies("o", next),
      [["id": "s2", "mode": "inline", "listen": .bool(false)]])
  }

  /// `test_credits_block_and_one_frame_carries_the_difference`.
  @Test
  func
    `no credit holds renders and a focus, and the ack sends one frame of the difference`()
    throws
  {
    var session = Self.answered(credits: 2)
    let (surface, _) = try session.openSurface(.init(mode: .flow))
    var sent: [JSONValue] = []
    for number in 0..<4 {
      sent += Self.sequences(
        try session.render(Self.view("line \(number)"), on: surface))
    }
    #expect(sent == [.integer(1), .integer(2)])
    let blocked = session.isBlocked(surface)
    #expect(blocked)
    let focused = try session.focus("main.t", on: surface)
    #expect(focused.writes.isEmpty)
    let acked = session.read(Self.ack("s1", 1))
    #expect(acked.inputs.isEmpty)
    expectNoDifference(
      Self.bodies("f", acked),
      [
        [
          "sf": "s1", "s": 3,
          "ops": [["text", "main.t", "replace", "line 3"], ["focus", "main.t"]],
        ]
      ])
  }

  /// `test_an_ack_covers_every_frame_up_to_it`.
  @Test
  func `an ack covers every frame up to it`() throws {
    var session = Self.answered(credits: 2)
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.view("a"), on: surface)
    _ = try session.render(Self.view("b"), on: surface)
    let full = session.isBlocked(surface)
    #expect(full)
    _ = session.read(Self.ack("s1", 2))
    let free = session.isBlocked(surface)
    #expect(!free)
    var sent: [JSONValue] = []
    for text in ["c", "d"] {
      sent += Self.sequences(try session.render(Self.view(text), on: surface))
    }
    #expect(sent == [.integer(3), .integer(4)])
  }

  /// `test_direct_failed_frame_can_retry`.
  @Test
  func `a frame the terminal refused goes out again with the next render`() throws {
    var session = Self.answered(credits: 2)
    let (surface, _) = try session.openSurface()
    let failed = try session.render(Self.view("a"), on: surface)
    #expect(Self.sequences(failed) == [.integer(1)])
    let undone = session.writeRefused(try #require(failed.writes.first).id)
    #expect(undone.writes.isEmpty)
    let retry = try session.render(Self.view("a"), on: surface)
    #expect(Self.sequences(retry) == [.integer(1)])
    let operations = try #require(Self.bodies("f", retry).first)
    guard case .object(let fields) = operations, case .array(let ops)? = fields["ops"],
      case .array(let add)? = ops.first
    else {
      Issue.record("no operations in the retried frame")
      return
    }
    #expect(Array(add.prefix(2)) == ["add", "main"])
  }

  /// `test_a_frame_without_ops_is_never_sent`.
  @Test
  func `a frame without operations is never sent`() throws {
    var session = Self.answered(credits: 2)
    let (surface, _) = try session.openSurface()
    var sent: [JSONValue] = []
    sent += Self.sequences(try session.render(Self.view("same"), on: surface))
    sent += Self.sequences(try session.render(Self.view("same"), on: surface))
    let empty = try session.send([], on: surface)
    #expect(empty.writes.isEmpty)
    #expect(sent == [.integer(1)])
  }

  /// `test_close_flushes_pending_view_then_closes`.
  @Test
  func `closing a surface sends its held view, then x, and refuses it afterwards`()
    throws
  {
    var session = Self.answered(credits: 2)
    let (surface, _) = try session.openSurface(.init(mode: .flow))
    for text in ["0", "1", "2"] {
      _ = try session.render(Self.view(text), on: surface)
    }
    let closed = try session.closeSurface(surface)
    let sent = Self.messages(closed)
    #expect(sent.map(\.verb) == ["f", "x"])
    expectNoDifference(
      sent.map(\.body),
      [
        ["sf": "s1", "s": 3, "ops": [["text", "main.t", "replace", "2"]]],
        ["id": "s1", "keep": .bool(true)],
      ])
    do {
      _ = try session.render(Self.view("after"), on: surface)
      Issue.record("a surface that was closed was rendered")
    } catch {
      #expect(error == .surfaceClosed(surface))
    }
  }

  /// The value's half of Python's `test_close_sequence`; the tty layer's tests assert the rest.
  @Test
  func
    `close writes x for each open surface with its own keep, and no frame after an ack`()
    throws
  {
    var session = Self.answered(credits: 2)
    _ = try session.openSurface(.init(mode: .flow))
    let (kept, _) = try session.openSurface(.init(keep: false))
    _ = try session.render(Self.view("x"), on: kept)
    _ = session.read(Self.ack("s2", 1))
    let closed = session.close()
    #expect(closed.writes.count == 2, "each x its own write")
    let sent = Self.messages(closed)
    #expect(sent.map(\.verb) == ["x", "x"])
    expectNoDifference(
      sent.map(\.body),
      [["id": "s1", "keep": .bool(true)], ["id": "s2", "keep": .bool(false)]])
  }

  /// `test_large_frames_are_chunked_at_the_negotiated_limit`.
  @Test
  func `a large frame is chunked at the negotiated limit and joins into one message`()
    throws
  {
    var session = Self.answered(limit: 64)
    let (surface, _) = try session.openSurface(.init(listen: false))
    let text = String(repeating: "x", count: 500)
    let response = try session.render(Self.view(text, kind: "md"), on: surface)
    #expect(response.writes.count == 1)
    let pieces = (String(validating: response.bytes, as: UTF8.self) ?? "")
      .components(separatedBy: "\u{1B}\\").dropLast()
    #expect(pieces.count > 1)
    #expect(pieces.contains { $0.contains(";c=1;m=1;") })
    #expect(pieces.allSatisfy { $0.utf8.count <= 64 + 40 })
    let frames = Self.bodies("f", response)
    #expect(frames.count == 1)
    #expect(frames.allSatisfy { Self.contains(text, in: $0) })
    #expect(Self.messages(response).count == 1)
  }

  // MARK: Reads that hold an ack, a refused query

  /// The value's half of Python's `test_buffered_keys_do_not_starve_pending_frame_acks`;
  /// the tty layer's tests assert the rest.
  @Test
  func `an ack read together with keys sends its frame and hands the keys out`() throws {
    var session = Self.answered(credits: 2)
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.view("first"), on: surface)
    _ = try session.render(Self.view("second"), on: surface)
    let held = try session.render(Self.view("coalesced"), on: surface)
    #expect(held.writes.isEmpty)
    let focused = try session.focus("main.t", on: surface)
    #expect(focused.writes.isEmpty)
    let response = session.read(Self.ack("s1", 2) + Array("abc".utf8))
    expectNoDifference(
      Self.bodies("f", response),
      [
        [
          "sf": "s1", "s": 3,
          "ops": [["text", "main.t", "replace", "coalesced"], ["focus", "main.t"]],
        ]
      ])
    var bytes: [UInt8] = []
    for case .bytes(let more) in response.inputs { bytes += more }
    #expect(bytes == Array("abc".utf8))
  }

  /// The value's half of Python's `test_tmux_refusing_titles_off_means_no_tsp`; the tty
  /// layer's tests assert the rest.
  @Test
  func `a refused write of the hello query ends the handshake as not Tern`() throws {
    var session = ProgramSession(Self.configuration())
    let started = session.start()
    let refused = session.writeRefused(try #require(started.writes.first).id)
    #expect(session.phase == .notTern(.queryRefused))
    #expect(session.capabilities == nil)
    expectNoDifference(refused.inputs, [.handshake(.notTern(.queryRefused))])
    #expect(refused.writes.isEmpty)
    #expect(session.waits.isEmpty)
  }

  // MARK: Events

  /// The value's half of Python's `test_events_for_other_surfaces_or_unknown_ids_reach_the_loop`; the tty layer's tests assert the rest.
  @Test
  func `an event for another surface reaches the program with the surface it names`()
    throws
  {
    var session = Self.answered()
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.view("Go", kind: "text"), on: surface)
    let response = session.read(
      Self.event(#"{"ev":"action","sf":"s9","id":"main","act":"click"}"#))
    #expect(response.inputs.count == 1)
    guard case .event(let routed)? = response.inputs.first else {
      Issue.record("no event")
      return
    }
    #expect(routed.surface == nil)
    #expect(routed.node == "main")
    guard case .action(let action) = routed.event else {
      Issue.record("not an action")
      return
    }
    #expect(action.surface == "s9")
    #expect(action.act == "click")
  }

  /// The value's half of Python's `test_capability_events_update_and_still_arrive`; the tty layer's tests assert the rest.
  @Test
  func `resize, theme and motion events update the capabilities and still arrive`()
    throws
  {
    var session = Self.answered()
    let resized = session.read(
      Self.event(
        #"{"ev":"resize","sf":"s1","cols":80,"cell":{"w":9,"h":18},"visible":true}"#))
    let themed = session.read(Self.event(#"{"ev":"theme","dark":false}"#))
    let moved = session.read(Self.event(#"{"ev":"motion","reduce":true}"#))
    for response in [resized, themed, moved] {
      #expect(response.inputs.count == 2)
      guard case .capabilities? = response.inputs.first,
        case .event? = response.inputs.last
      else {
        Issue.record("the update does not come just before its event")
        continue
      }
    }
    guard case .event(let first)? = resized.inputs.last,
      case .event(let second)? = themed.inputs.last
    else {
      Issue.record("no event")
      return
    }
    guard case .resize = first.event, case .theme = second.event else {
      Issue.record("the events are not a resize and a theme")
      return
    }
    let held = session.capabilities
    let capabilities = try #require(held)
    #expect(capabilities.columns == 80)
    #expect(capabilities.dark == false)
    #expect(capabilities.reduceMotion)
    #expect(capabilities.cell?.width == 9)
  }
}
