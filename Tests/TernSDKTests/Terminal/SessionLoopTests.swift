import Clocks
import CustomDump
import TernCore
import TernSDKTesting
import TernWire
import Testing

@testable import TernSDK

/// What the sessions of the read loop's tests send, and how they are made.
enum SessionLoop {
  /// What the pages send.
  enum Action: Equatable, Sendable {
    case activate(String)
    case approve(String)
    case changed
    case clicked
    case copy
    case go
    case held
    case menu
    case notify(Bool)
    case refresh
    case rerun
    case select(String)
  }

  /// What a test sees of an input.
  enum Seen: Equatable {
    /// A handler took the event on `node` and gave `action`.
    case action(Action, node: String?)
    /// A clipboard packet.
    case clipboard([UInt8])
    /// An `action` event of `act` on `node` of the surface `surface` (its wire id) that
    /// no handler took, routed to an open surface or not.
    case event(act: String, node: String, surface: String, routed: Bool)
    /// Any other input.
    case input(ProgramSessionInput)
    /// A key, by its name.
    case key(String)

    /// What a test sees of `input`.
    init(_ input: SessionInput<Action>) {
      switch input {
      case .action(let action, let event):
        self = .action(action, node: event.node)
      case .clipboard(let packet):
        self = .clipboard(packet.payload)
      case .input(.event(let routed)):
        guard case .action(let event) = routed.event else {
          self = .input(.event(routed))
          return
        }
        self = .event(
          act: event.act, node: event.id, surface: event.surface,
          routed: routed.surface != nil)
      case .input(let input):
        self = .input(input)
      case .key(let key):
        self = .key(key.name)
      }
    }
  }

  /// The configuration of every session here.
  static let configuration = SessionConfiguration(
    hello: HelloQuery(versions: [1], app: "test"))

  /// The bytes of a `hello` reply that grants `credits` credits.
  static func hello(credits: Int = 8) -> [UInt8] {
    Array(
      ("\u{1B}_tsp;r;"
        + #"{"r":"hello","v":1,"term":"tern","ver":"0.4.3","#
        + #""kinds":["button","card","col","el","row","table","tabs","text"],"#
        + #""features":["flow","styles"],"apc":65536,"credits":\#(credits),"cols":100,"#
        + #""dark":false,"reduceMotion":false}"# + "\u{1B}\\").utf8)
  }

  /// The bytes of the event `body`.
  static func event(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;e;\(body)\u{1B}\\".utf8)
  }

  /// A terminal that answers the `hello` query and then plays `steps`.
  static func terminal(
    _ steps: [ScriptedTerminal.Step], refusing: [[UInt8]] = [], wakes: Bool = false
  ) -> ScriptedTerminal {
    ScriptedTerminal(
      steps: [.bytes(hello())] + steps, refusing: refusing, wakes: wakes)
  }

  /// A session over `terminal` on `clock` whose handshake answered, with `modes` on.
  static func connected<T: Terminal & ~Copyable>(
    _ terminal: consuming T, clock: TestClock<Duration>, modes: TerminalModes = []
  ) async throws -> Session<Action> {
    var driver = TerminalDriver(
      value: PageSession<Action>(configuration), terminal: terminal, clock: clock,
      modes: modes, recorder: nil)
    try await driver.start()
    _ = try await driver.next(timeout: .zero)
    #expect(driver.value.phase == .answered)
    return Session(driver: driver)
  }

  /// A session over `terminal` whose handshake answered, with `modes` on.
  static func connected(
    _ terminal: consuming ScriptedTerminal, modes: TerminalModes = []
  ) async throws -> Session<Action> {
    let clock = terminal.clock
    return try await connected(terminal, clock: clock, modes: modes)
  }

  /// What `entries` wrote, as text.
  static func written(_ entries: some Sequence<ScriptedTerminal.Log.Entry>) -> String {
    let bytes = entries.flatMap { entry -> [UInt8] in
      guard case .wrote(let bytes) = entry else {
        return []
      }
      return bytes
    }
    return String(validating: bytes, as: UTF8.self) ?? ""
  }

  /// Everything the read loop of `session` gives, until it ends.
  static func readAll(_ session: Session<Action>) async throws -> [Seen] {
    var seen: [Seen] = []
    for try await input in session {
      seen.append(Seen(input))
    }
    return seen
  }
}

/// A ``Session``'s read loop over a scripted terminal: the events a page's handlers take
/// come back as the program's actions, the rest as they came, keys and clipboard packets
/// whole, until the input ends or the task is cancelled.
struct SessionLoopTests {
  typealias Seen = SessionLoop.Seen

  @Test
  func `events a page's handlers take come back as actions, and the rest reach the loop`()
    async throws
  {
    let events = [
      #"{"ev":"action","sf":"s1","id":"main.f.go","act":"click","values":{"notify":false}}"#,
      #"{"ev":"action","sf":"s1","id":"main.f.go","act":"rerun"}"#,
      #"{"ev":"action","sf":"s1","id":"main.f.go","act":"copy"}"#,
      #"{"ev":"change","sf":"s1","id":"main.f.n","value":"on","checked":true}"#,
      #"{"ev":"action","sf":"s1","id":"main.f.go","act":"other"}"#,
      #"{"ev":"action","sf":"s2","id":"main.f.go","act":"click"}"#,
    ]
    let terminal = SessionLoop.terminal(
      events.map { .bytes(SessionLoop.event($0)) } + [.bytes(Array("q".utf8))])
    let log = terminal.log
    let session = try await SessionLoop.connected(terminal)
    let surface = try await session.openSurface()
    let page = Page<SessionLoop.Action>(
      main: Col {
        form {
          button { "Go" }.id("go").onClick(.go).onMenu("rerun", action: .rerun)
            .onHold("copy", action: .copy)
          input(type: .checkbox, name: "notify", value: "on").id("n")
            .onChange { .notify($0) }
        }
        .id("f")
      })
    try await session.render(page, on: surface)
    #expect(
      SessionLoop.written(log.entries).contains(
        #""actions":{"click":"click","hold":["copy"],"menu":["rerun"]}"#))

    var got: [SessionInput<SessionLoop.Action>] = []
    for try await input in session {
      got.append(input)
    }

    guard case .action(.go, let click) = got.first, case .action(let event) = click.event
    else {
      Issue.record("the click is not the first action: \(got)")
      return
    }
    #expect(event.values == ["notify": false])
    expectNoDifference(
      got.map(Seen.init),
      [
        .action(.go, node: "main.f.go"),
        .action(.rerun, node: "main.f.go"),
        .action(.copy, node: "main.f.go"),
        .action(.notify(true), node: "main.f.n"),
        .event(act: "other", node: "main.f.go", surface: "s1", routed: true),
        .event(act: "click", node: "main.f.go", surface: "s2", routed: false),
        .key("q"),
      ])
  }

  @Test
  func `a click, a menu row, a hold row and a change each reach their handler`()
    async throws
  {
    let events = [
      #"{"ev":"action","sf":"s1","id":"main.0","act":"click"}"#,
      #"{"ev":"action","sf":"s1","id":"main.0","act":"sort","value":"name"}"#,
      #"{"ev":"action","sf":"s1","id":"main.0","act":"copy"}"#,
      #"{"ev":"change","sf":"s1","id":"main.box","value":"on","checked":true}"#,
      #"{"ev":"action","sf":"s1","id":"main.0","act":"other"}"#,
    ]
    let terminal = SessionLoop.terminal(
      events.map { .bytes(SessionLoop.event($0)) } + [.bytes(Array("q\u{1B}[A".utf8))])
    let log = terminal.log
    let session = try await SessionLoop.connected(terminal)
    let surface = try await session.openSurface()
    let page = Page<SessionLoop.Action>(
      main: Col {
        button { "Go" }.onClick(.clicked).onMenu("sort=name", action: .menu)
          .onHold("copy", action: .held)
        input(type: .checkbox).id("box").onChange { _ in .changed }
      })
    try await session.render(page, on: surface)
    #expect(
      SessionLoop.written(log.entries).contains(
        #""actions":{"click":"click","hold":["copy"],"menu":["sort=name"]}"#))

    let seen = try await SessionLoop.readAll(session)

    expectNoDifference(
      seen,
      [
        .action(.clicked, node: "main.0"),
        .action(.menu, node: "main.0"),
        .action(.held, node: "main.0"),
        .action(.changed, node: "main.box"),
        .event(act: "other", node: "main.0", surface: "s1", routed: true),
        .key("q"),
        .key("up"),
      ])
  }

  @Test
  func `an event on another surface or an unknown node reaches the loop as it came`()
    async throws
  {
    let session = try await SessionLoop.connected(
      SessionLoop.terminal([
        .bytes(SessionLoop.event(#"{"ev":"action","sf":"s9","id":"main","act":"click"}"#))
      ]))
    let surface = try await session.openSurface()
    try await session.render(
      Page(main: button { "Go" }.id("go").onClick(SessionLoop.Action.go)), on: surface)

    let seen = try await SessionLoop.readAll(session)

    expectNoDifference(
      seen,
      [.event(act: "click", node: "main", surface: "s9", routed: false)])
  }

  @Test
  func `a surface's font goes in its o, and a card's end and a table's rows route`()
    async throws
  {
    let events = [
      #"{"ev":"action","sf":"s1","id":"main.0.end","act":"click"}"#,
      #"{"ev":"select","sf":"s1","id":"main.0.0","item":"a"}"#,
      #"{"ev":"activate","sf":"s1","id":"main.0.0","item":"a"}"#,
      #"{"ev":"action","sf":"s1","id":"main.0.0","act":"approve","item":"a"}"#,
    ]
    let terminal = SessionLoop.terminal(
      events.map { .bytes(SessionLoop.event($0)) } + [.bytes(Array("z".utf8))])
    let log = terminal.log
    let session = try await SessionLoop.connected(terminal)
    let surface = try await session.openSurface(
      SurfaceOptions(mode: .screen, font: .sans))
    #expect(
      SessionLoop.written(log.entries).contains(
        "\u{1B}_tsp;o;" + #"{"font":"sans","id":"s1","mode":"screen"}"#))
    let page = Page<SessionLoop.Action>(
      main: Col {
        Card("Jobs") {
          Table(columns: [], rows: [TableRow("a", cells: [:])])
            .selectable()
            .onSelect { .select($0) }
            .onActivate { .activate($0) }
            .onAction("approve") { .approve($0.item ?? "") }
        } end: {
          Button("Refresh", action: .refresh)
        }
      })
    try await session.render(page, on: surface)

    let seen = try await SessionLoop.readAll(session)

    expectNoDifference(
      seen,
      [
        .action(.refresh, node: "main.0.end"),
        .action(.select("a"), node: "main.0.0"),
        .action(.activate("a"), node: "main.0.0"),
        .action(.approve("a"), node: "main.0.0"),
        .key("z"),
      ])
  }

  @Test
  func `a clipboard packet comes through whole`() async throws {
    let session = try await SessionLoop.connected(
      SessionLoop.terminal([
        .bytes(Array("\u{1B}]5522;type=read:status=DONE\u{1B}\\".utf8))
      ]))

    let seen = try await SessionLoop.readAll(session)

    expectNoDifference(
      seen,
      [.clipboard(Array("type=read:status=DONE".utf8))])
  }

  @Test
  func `the loop ends with nil once the terminal's input closes`() async throws {
    let session = try await SessionLoop.connected(
      SessionLoop.terminal([.bytes(Array("a".utf8)), .closed, .bytes(Array("b".utf8))]))
    var loop = session.makeAsyncIterator()

    #expect(try await loop.next().map(Seen.init) == .key("a"))
    #expect(try await loop.next() == nil)
    #expect(try await loop.next() == nil)
  }
}
