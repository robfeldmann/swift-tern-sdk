import CustomDump
import TernCore
import TernWire
import Testing

/// The value's halves of Rust session tests that no other suite of ``ProgramSession``
/// asserts, and the one test that closes a line whole.
struct ProgramSessionRustPortTests {
  private static let da1 = Array("\u{1B}[?62;52;c".utf8)

  /// A session whose handshake the terminal answered.
  private static func answered() -> ProgramSession {
    var session = ProgramSession(
      ProgramSession.Configuration(
        hello: HelloQuery(versions: [1], app: "demo"), probe: .withDeviceAttributes,
        start: .afterReply(timeout: ProgramSession.helloTimeout)))
    _ = session.start()
    _ = session.read(
      Array(
        (#"\#u{1B}_tsp;r;{"r":"hello","v":1,"term":"tern","kinds":["col","text"],"#
          + #""features":["flow"],"credits":2,"cols":100}\#u{1B}\"#).utf8))
    return session
  }

  /// The value's half of Rust's `handshake_reads_the_reply_and_enables_modes`; the tty
  /// layer's tests assert the rest.
  @Test
  func `the handshake reads the reply and gives its capabilities`() throws {
    var session = ProgramSession(
      ProgramSession.Configuration(
        hello: HelloQuery(versions: [1], app: "demo"), probe: .withDeviceAttributes,
        start: .afterReply(timeout: ProgramSession.helloTimeout)))
    let started = session.start()
    // The query, then DA1, and nothing else: enabling the modes is the tty's.
    #expect(
      String(validating: started.bytes, as: UTF8.self)
        == #"\#u{1B}_tsp;q;{"app":"demo","q":"hello","v":[1]}\#u{1B}\\#u{1B}[c"#)
    expectNoDifference(
      started.waits,
      [ProgramSessionWait(reason: .helloReply, duration: ProgramSession.helloTimeout)])
    let reply = Array(
      (#"\#u{1B}_tsp;r;{"r":"hello","v":1,"term":"tern","kinds":["col","text","el"],"#
        + #""features":["flow","styles"],"apc":65536,"credits":3,"cols":100,"#
        + #""dark":false,"reduceMotion":false}\#u{1B}\"#).utf8)
    let response = session.read(reply + Self.da1)
    #expect(session.phase == .answered)
    let current = session.capabilities
    let capabilities = try #require(current)
    #expect(capabilities.credits == 3)
    #expect(capabilities.columns == 100)
    #expect(capabilities.features.contains(.flow))
    #expect(response.inputs.first == .handshake(.answered))
    #expect(response.writes.isEmpty)
  }

  /// The value's half of Rust's `a_lone_escape_becomes_a_key_after_quiet`; the tty
  /// layer's tests assert the rest.
  @Test
  func `a lone escape is held for the quiet wait and then handed out as bytes`() throws {
    var session = Self.answered()
    let held = session.read([0x1B])
    #expect(held.inputs.isEmpty)
    #expect(session.waits.contains { $0.reason == .undecidedInput })
    expectNoDifference(session.timeOut(.undecidedInput).inputs, [.bytes([0x1B])])
  }

  /// The value's half of Rust's `recording_logs_both_directions`; the tty layer's tests
  /// assert the rest.
  @Test
  func `the writes carry their messages in order and the inputs carry the events`()
    throws
  {
    var session = Self.answered()
    var verbs: [String] = []
    let (surface, opened) = try session.openSurface(.init(mode: .flow))
    verbs += opened.writes.map(\.message.verb)
    let text = Node(
      id: "", kind: Kind(rawValue: "text"),
      props: ["key": .string("t"), "text": .string("x")], children: [])
    let view = SurfaceRegions(
      main: Node(id: "", kind: Kind(rawValue: "col"), props: [:], children: [text]))
    verbs += try session.render(view, on: surface).writes.map(\.message.verb)
    let theme = session.read(
      Array(#"\#u{1B}_tsp;e;{"ev":"theme","dark":true}\#u{1B}\"#.utf8))
    guard case .event(let routed)? = theme.inputs.last else {
      Issue.record("no event")
      return
    }
    #expect(routed.event == .theme(ThemeEvent(dark: true)))
    verbs += session.close().writes.map(\.message.verb)
    #expect(verbs == ["o", "f", "x"])
  }
}
