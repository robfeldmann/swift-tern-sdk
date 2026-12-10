import Clocks
import CustomDump
import TernCore
import TernSDK
import TernSDKTesting
import TernWire
import Testing

/// `Session.connect(_:terminal:clock:)` over a scripted terminal and a test clock, as a
/// program that supplies its own terminal calls it, on every system: the session it gives
/// once Tern answers, the nil it gives when none does, the error a refused write throws,
/// and the caller's own actor, which the terminal is read on. It uses the package's
/// public API alone.
@Suite(.timeLimit(.minutes(1)))
struct SessionOverTerminalTests {
  typealias Action = SessionLoop.Action

  static let both: TerminalModes = [.bracketedPaste, .kittyKeyboard]
  static let deviceAttributesAnswer = Array("\u{1B}[?62;22c".utf8)
  static let deviceAttributesRequest = Array("\u{1B}[c".utf8)
  static let query = Array("\u{1B}_tsp;q;".utf8)

  /// A page with one button, whose click is the action `.go`.
  static var page: Page<Action> {
    Page<Action>(
      main: Col {
        form {
          button { "Go" }.id("go").onClick(.go)
        }
        .id("f")
      })
  }

  /// Connects over a scripted terminal that checks, at every read, that it runs on
  /// `actor`, then reads a key; the key.
  static func readKey(
    on actor: any Actor, isolation: isolated (any Actor)? = #isolation
  ) async throws -> [SessionLoop.Seen] {
    let terminal = OnActorTerminal(
      scripted: ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello()), .bytes(Array("x".utf8)), .closed]),
      actor: actor)
    let clock = terminal.scripted.clock
    guard
      let session = try await Session<Action>.connect(
        SessionLoop.configuration, terminal: terminal, clock: clock)
    else {
      Issue.record("no session")
      return []
    }
    let seen = try await SessionLoop.readAll(session)
    try await session.close()
    return seen
  }

  /// Connects `configuration` over `scripted`, which refuses the write that turns the
  /// modes on, and checks that the error is thrown with the modes tried reset and one
  /// explicit restore.
  static func expectRefusedModes(
    _ scripted: consuming ScriptedTerminal, _ configuration: SessionConfiguration
  ) async {
    let (log, clock) = (scripted.log, scripted.clock)
    let terminal = CountingTerminal(scripted)
    let restores = terminal.restores
    do {
      _ = try await Session<Action>.connect(
        configuration, terminal: terminal, clock: clock)
      Issue.record("connected")
    } catch {
      #expect(error == .system(.write, code: 5))
    }
    #expect(restores.calls == 1)
    #expect(log.entries.suffix(2) == [.wrote(Self.both.resets), .restored])
  }

  // MARK: Tern answers

  @Test
  func `a session over a caller's terminal reads, renders and closes once Tern answers`()
    async throws
  {
    let scripted = ScriptedTerminal.answeringFirstQuery(
      with: [.bytes(SessionLoop.hello())])
    let (log, pending, clock) = (scripted.log, scripted.pending, scripted.clock)
    let terminal = CountingTerminal(scripted)
    let restores = terminal.restores
    guard
      let session = try await Session<Action>.connect(
        SessionLoop.configuration, terminal: terminal, clock: clock)
    else {
      Issue.record("no session")
      return
    }
    #expect(log.entries.contains(.modes(Self.both)))
    let surface = try await session.openSurface()
    try await session.render(Self.page, on: surface)
    pending.steps += [
      .bytes(
        SessionLoop.event(#"{"ev":"action","sf":"s1","id":"main.f.go","act":"click"}"#)),
      .bytes(Array("q".utf8)),
      .closed,
    ]
    let seen = try await SessionLoop.readAll(session)
    expectNoDifference(seen, [.action(.go, node: "main.f.go"), .key("q")])
    #expect(restores.calls == 0)
    try await session.close()
    #expect(restores.calls == 1)
    #expect(log.entries.contains(.wrote(Self.both.resets)))
  }

  @Test func `keys sent with the reply reach the read loop before anything newer`()
    async throws
  {
    let early = SessionLoop.event(
      #"{"ev":"action","sf":"s1","id":"main.f.go","act":"other"}"#)
    let terminal = ScriptedTerminal.answeringFirstQuery(
      with: [
        .bytes(
          Array("a".utf8) + SessionLoop.hello() + Self.deviceAttributesAnswer + early
            + Array("b".utf8))
      ])
    let (pending, clock) = (terminal.pending, terminal.clock)
    guard
      let session = try await Session<Action>.connect(
        SessionLoop.configuration, terminal: terminal, clock: clock)
    else {
      Issue.record("no session")
      return
    }
    let surface = try await session.openSurface()
    try await session.render(Self.page, on: surface)
    pending.steps += [
      .bytes(
        SessionLoop.event(#"{"ev":"action","sf":"s1","id":"main.f.go","act":"click"}"#)),
      .bytes(Array("c".utf8)),
      .closed,
    ]
    let seen = try await SessionLoop.readAll(session)
    expectNoDifference(
      seen,
      [
        .key("a"),
        .event(act: "other", node: "main.f.go", surface: "s1", routed: false),
        .key("b"),
        .action(.go, node: "main.f.go"),
        .key("c"),
      ])
  }

  @Test func `a configuration that assumes capabilities connects before the reply comes`()
    async throws
  {
    let assumed = TerminalCapabilities(
      HelloReply(version: 1, terminal: "tern", kinds: [.col, .text], credits: 1))
    let scripted = ScriptedTerminal()
    let (log, clock) = (scripted.log, scripted.clock)
    let terminal = CountingTerminal(scripted)
    let restores = terminal.restores
    let session = try await Session<Action>.connect(
      SessionConfiguration(
        hello: HelloQuery(versions: [1], app: "test"),
        start: .assuming(assumed, timeout: .seconds(1))),
      terminal: terminal, clock: clock)
    #expect(session != nil)
    #expect(clock.now == .init(offset: .zero))
    #expect(log.written.starts(with: Self.query))
    #expect(log.entries.contains(.modes(Self.both)))
    #expect(restores.calls == 0)
    try await session?.close()
    #expect(restores.calls == 1)
  }

  // MARK: No Tern, and writes that fail

  @Test
  func `a DA1 answer before the reply gives no session and leaves the terminal restored`()
    async throws
  {
    let scripted = ScriptedTerminal.answeringFirstQuery(
      with: [
        .bytes(Array("k".utf8) + Self.deviceAttributesAnswer + SessionLoop.hello())
      ])
    let (log, clock) = (scripted.log, scripted.clock)
    let terminal = CountingTerminal(scripted)
    let restores = terminal.restores
    let session = try await Session<Action>.connect(
      SessionLoop.configuration, terminal: terminal, clock: clock)
    #expect(session == nil)
    #expect(restores.calls == 1)
    #expect(!log.entries.contains(.modes(Self.both)))
  }

  @Test
  func
    `no reply within the hello timeout gives no session once the caller's clock passed it`()
    async throws
  {
    let scripted = ScriptedTerminal()
    let (log, clock) = (scripted.log, scripted.clock)
    let terminal = CountingTerminal(scripted)
    let restores = terminal.restores
    let session = try await Session<Action>.connect(
      SessionLoop.configuration, terminal: terminal, clock: clock)
    #expect(session == nil)
    #expect(clock.now == .init(offset: ProgramSession.helloTimeout))
    #expect(restores.calls == 1)
    #expect(!log.entries.contains(.modes(Self.both)))
  }

  @Test
  func `an input that ends before the reply gives no session without the 50 ms drain`()
    async throws
  {
    let scripted = ScriptedTerminal(steps: [.closed])
    let clock = scripted.clock
    let terminal = CountingTerminal(scripted)
    let restores = terminal.restores
    let session = try await Session<Action>.connect(
      SessionLoop.configuration, terminal: terminal, clock: clock)
    #expect(session == nil)
    #expect(clock.now == .init(offset: .zero))
    #expect(restores.calls == 1)
  }

  @Test func `a refused hello throws its error with the terminal restored`() async throws
  {
    let scripted = ScriptedTerminal(refusing: [Self.query])
    let (log, clock) = (scripted.log, scripted.clock)
    let terminal = CountingTerminal(scripted)
    let restores = terminal.restores
    do {
      _ = try await Session<Action>.connect(
        SessionLoop.configuration, terminal: terminal, clock: clock)
      Issue.record("connected")
    } catch {
      #expect(error == .system(.write, code: 5))
    }
    #expect(log.written.isEmpty)
    #expect(restores.calls == 1)
  }

  @Test
  func
    `refused modes throw their error with the modes tried reset and the terminal restored`()
    async throws
  {
    let modesOn = Array("\u{1B}[?2004h".utf8)
    // The reply has come, with a DA1 answer after it.
    await Self.expectRefusedModes(
      ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello() + Self.deviceAttributesAnswer)],
        refusing: [modesOn]),
      SessionLoop.configuration)
    // The configuration assumes the capabilities, so no reply is read.
    let assumed = TerminalCapabilities(
      HelloReply(version: 1, terminal: "tern", kinds: [.col, .text], credits: 1))
    await Self.expectRefusedModes(
      ScriptedTerminal(refusing: [modesOn]),
      SessionConfiguration(
        hello: HelloQuery(versions: [1], app: "test"),
        start: .assuming(assumed, timeout: .seconds(1))))
  }

  @Test func `a task cancelled before it connects writes nothing`() async throws {
    let (gate, _) = AsyncStream<Void>.makeStream()
    let task = Task {
      let scripted = ScriptedTerminal(wakes: true)
      let (log, clock) = (scripted.log, scripted.clock)
      let terminal = CountingTerminal(scripted)
      let restores = terminal.restores
      // Ends when the task is cancelled.
      for await _ in gate {}
      let session = try await Session<Action>.connect(
        SessionLoop.configuration, terminal: terminal, clock: clock)
      return (session == nil, log.written, restores.calls)
    }
    task.cancel()
    let (none, written, restores) = try await task.value
    #expect(none)
    #expect(written.isEmpty)
    #expect(restores == 1)
  }

  @Test func `a task cancelled while it waits drains the answers, then restores`()
    async throws
  {
    typealias Outcome = (none: Bool, unread: [ScriptedTerminal.Step], restores: Int)
    let (handles, hand) = AsyncStream<Task<Outcome, any Error>>.makeStream()
    let task = Task { () async throws -> Outcome in
      // The task's own handle, which the test sends once it has it.
      var own: Task<Outcome, any Error>?
      for await handle in handles {
        own = handle
        break
      }
      // The answers of a terminal that is not Tern, which the cancelled wait leaves unread.
      let scripted = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(Self.deviceAttributesAnswer)], wakes: true)
      let (pending, clock) = (scripted.pending, scripted.clock)
      var terminal = CountingTerminal(scripted)
      let restores = terminal.restores
      // The task is cancelled once `hello` is written, before the first read.
      terminal.onWrite = { own?.cancel() }
      terminal.readLimit = 100
      let session = try await Session<Action>.connect(
        SessionLoop.configuration, terminal: terminal, clock: clock)
      return (session == nil, pending.steps, restores.calls)
    }
    hand.yield(task)
    let outcome = try await task.value
    #expect(outcome.none)
    #expect(outcome.unread.isEmpty)
    #expect(outcome.restores == 1)
  }

  // MARK: What it asks

  @Test
  func
    `a connect over a caller's terminal asks the terminal alone when the configuration probes alone`()
    async throws
  {
    let alone = ScriptedTerminal.answeringFirstQuery(
      with: [.bytes(SessionLoop.hello())])
    let (aloneLog, aloneClock) = (alone.log, alone.clock)
    let session = try await Session<Action>.connect(
      SessionConfiguration(hello: SessionLoop.configuration.hello, probe: .alone),
      terminal: alone, clock: aloneClock)
    #expect(session != nil)
    try await session?.close()
    guard case .wrote(let first)? = aloneLog.entries.first else {
      Issue.record("no write")
      return
    }
    #expect(first.starts(with: Self.query))
    #expect(!first.suffix(3).elementsEqual(Self.deviceAttributesRequest))

    let probing = ScriptedTerminal.answeringFirstQuery(
      with: [.bytes(SessionLoop.hello())])
    let (probingLog, probingClock) = (probing.log, probing.clock)
    let probed = try await Session<Action>.connect(
      SessionLoop.configuration, terminal: probing, clock: probingClock)
    #expect(probed != nil)
    try await probed?.close()
    guard case .wrote(let asked)? = probingLog.entries.first else {
      Issue.record("no write")
      return
    }
    #expect(asked.starts(with: Self.query))
    #expect(asked.suffix(3).elementsEqual(Self.deviceAttributesRequest))
  }

  // MARK: Isolation

  @MainActor
  @Test func `the terminal is read on the caller's actor`() async throws {
    let onMain = try await Self.readKey(on: MainActor.shared)
    expectNoDifference(onMain, [.key("x")])
    let onOwn = try await EntryReader().readKey()
    expectNoDifference(onOwn, [.key("x")])
  }
}

/// An actor that connects, and reads, on itself.
private actor EntryReader {
  func readKey() async throws -> [SessionLoop.Seen] {
    try await SessionOverTerminalTests.readKey(on: self)
  }
}
