#if os(macOS) || os(Linux) || os(Windows)
  import CustomDump
  import TernCore
  import TernSDKTesting
  import TernWire
  import Testing

  @testable import TernSDK

  /// `Session.connect`'s shared code over a scripted terminal and a manual clock: the
  /// session it gives once Tern answers, the nil it gives when none does, the error a
  /// refused write throws, the recording `TERN_TSP_RECORD` names, and the caller's own
  /// actor, which the terminal is read on.
  @Suite(.timeLimit(.minutes(1)))
  struct SessionConnectTests {
    typealias Action = SessionLoop.Action

    /// What a test's recording opened and wrote.
    final class Recording {
      var paths: [String] = []
      var lines: [String] = []
    }

    static let both: TerminalModes = [.bracketedPaste, .kittyKeyboard]
    static let deviceAttributesAnswer = Array("\u{1B}[?62;22c".utf8)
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

    /// `Session.connect` over `terminal`, which it opens once, in `environment`.
    static func connecting<T: Terminal & ~Copyable>(
      _ terminal: consuming T, clock: ManualClock, environment: [String: String] = [:],
      recording: Recording = Recording(), failing: TerminalError? = nil,
      isolation: isolated (any Actor)? = #isolation
    ) async throws(TerminalError) -> Session<Action>? {
      var held: T? = terminal
      func record(_ path: String) throws(TerminalError) -> SessionRecorder {
        if let failing {
          throw failing
        }
        recording.paths.append(path)
        return SessionRecorder(write: { recording.lines.append($0) }, milliseconds: { 0 })
      }
      return try await Session<Action>.connect(
        SessionLoop.configuration, environment: environment, isTerminal: { true },
        tmux: { _ in nil },
        terminal: { () throws(TerminalError) -> T in
          guard let taken = held.take() else {
            throw .notATerminal
          }
          return taken
        }, clock: clock, modes: both, record: record)
    }

    static func text(_ bytes: [UInt8]) -> String {
      String(validating: bytes, as: UTF8.self) ?? "\(bytes)"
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
      guard let session = try await connecting(terminal, clock: clock) else {
        Issue.record("no session")
        return []
      }
      var seen: [SessionLoop.Seen] = []
      for try await input in session {
        seen.append(SessionLoop.Seen(input))
      }
      try await session.close()
      return seen
    }

    // MARK: Tern answers

    @Test func `a session whose loop reads, renders and closes once Tern answers`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let (log, pending, clock) = (terminal.log, terminal.pending, terminal.clock)
      guard let session = try await Self.connecting(terminal, clock: clock) else {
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
      var seen: [SessionLoop.Seen] = []
      for try await input in session {
        seen.append(SessionLoop.Seen(input))
      }
      expectNoDifference(seen, [.action(.go, node: "main.f.go"), .key("q")])
      try await session.close()
      #expect(log.entries.last == .restored)
      #expect(log.entries.contains(.wrote(Self.both.resets)))
    }

    @Test func `keys and events around the reply reach the session's loop in order`()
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
      guard let session = try await Self.connecting(terminal, clock: clock) else {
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
      var seen: [SessionLoop.Seen] = []
      for try await input in session {
        seen.append(SessionLoop.Seen(input))
      }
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

    // MARK: No Tern, and writes that fail

    @Test func `a DA1 answer first gives nil, with the terminal restored and no mode on`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [
          .bytes(Array("k".utf8) + Self.deviceAttributesAnswer + SessionLoop.hello())
        ])
      let (log, clock) = (terminal.log, terminal.clock)
      let session = try await Self.connecting(terminal, clock: clock)
      #expect(session == nil)
      #expect(log.entries.last == .restored)
      #expect(!log.entries.contains(.modes(Self.both)))
      #expect(!Self.text(log.written).contains("\u{1B}[?2004h"))
    }

    @Test func `no answer in time gives nil, with the terminal restored`() async throws {
      let terminal = ScriptedTerminal()
      let (log, clock) = (terminal.log, terminal.clock)
      let session = try await Self.connecting(terminal, clock: clock)
      #expect(session == nil)
      #expect(clock.now == .init(offset: ProgramSession.helloTimeout))
      #expect(log.entries.last == .restored)
      #expect(log.entries.filter { $0 == .restored }.count == 1)
    }

    @Test func `a task already cancelled gets nil, with nothing written`() async throws {
      let (gate, _) = AsyncStream<Void>.makeStream()
      let task = Task {
        let terminal = ScriptedTerminal(wakes: true)
        let (log, clock) = (terminal.log, terminal.clock)
        // Ends when the task is cancelled.
        for await _ in gate {}
        let session = try await Self.connecting(terminal, clock: clock)
        return (session == nil, log.written)
      }
      task.cancel()
      let (none, written) = try await task.value
      #expect(none)
      #expect(written.isEmpty)
    }

    @Test
    func
      `a refused hello throws its error, with nothing written and the terminal restored`()
      async throws
    {
      let terminal = ScriptedTerminal(refusing: [Self.query])
      let (log, clock) = (terminal.log, terminal.clock)
      do {
        _ = try await Self.connecting(terminal, clock: clock)
        Issue.record("connected")
      } catch {
        #expect(error == .system(.write, code: 5))
      }
      #expect(log.written.isEmpty)
      #expect(log.entries.last == .restored)
    }

    // MARK: Recording

    @Test func `TERN_TSP_RECORD names the file the session's messages go to`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let (clock, recording) = (terminal.clock, Recording())
      let session = try await Self.connecting(
        terminal, clock: clock, environment: ["TERN_TSP_RECORD": "/tmp/tern.jsonl"],
        recording: recording)
      try await session?.close()
      #expect(recording.paths == ["/tmp/tern.jsonl"])
      #expect(recording.lines.first?.contains(#""dir":"out","verb":"q""#) == true)
      #expect(recording.lines.contains { $0.contains(#""dir":"in","verb":"r""#) })
    }

    @Test
    func `an unset or empty TERN_TSP_RECORD, or a skipped session, records nothing`()
      async throws
    {
      for environment in [
        ["TERN_TSP_RECORD": ""], [:], ["TERN_TSP_RECORD": "/tmp/x", "TERN_TSP": "0"],
      ] {
        let terminal = ScriptedTerminal.answeringFirstQuery(
          with: [.bytes(SessionLoop.hello())])
        let (clock, recording) = (terminal.clock, Recording())
        let session = try await Self.connecting(
          terminal, clock: clock, environment: environment, recording: recording)
        try await session?.close()
        #expect(recording.paths.isEmpty)
        #expect(recording.lines.isEmpty)
      }
    }

    @Test
    func `a recording that cannot be opened throws, with nothing written and restored`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let (log, clock) = (terminal.log, terminal.clock)
      do {
        _ = try await Self.connecting(
          terminal, clock: clock, environment: ["TERN_TSP_RECORD": "/nowhere/x"],
          failing: .system(.record, code: 2))
        Issue.record("connected")
      } catch {
        #expect(error == .system(.record, code: 2))
      }
      #expect(log.written.isEmpty)
      #expect(log.entries.last == .restored)
    }

    @Test func `an app name alone makes a hello for protocol version 1`() {
      let configuration = SessionConfiguration(app: "tty-example")
      #expect(configuration.hello.app == "tty-example")
      #expect(configuration.hello.versions == [1])
    }

    // MARK: Isolation

    @MainActor
    @Test func `the terminal is read on the caller's main actor`() async throws {
      let seen = try await Self.readKey(on: MainActor.shared)
      expectNoDifference(seen, [.key("x")])
    }

    @Test func `the terminal is read on the caller's own actor`() async throws {
      let seen = try await ConnectReader().readKey()
      expectNoDifference(seen, [.key("x")])
    }
  }

  /// An actor that connects, and reads, on itself.
  private actor ConnectReader {
    func readKey() async throws -> [SessionLoop.Seen] {
      try await SessionConnectTests.readKey(on: self)
    }
  }

  /// A scripted terminal whose reads stop the test unless they run on `actor`.
  private struct OnActorTerminal: Terminal, ~Copyable {
    var scripted: ScriptedTerminal
    let actor: any Actor

    var waker: (any TerminalWaker)? { scripted.waker }
    var size: TerminalSize? { scripted.size }

    mutating func write(_ bytes: [UInt8]) async throws(TerminalError) {
      try await scripted.write(bytes)
    }

    mutating func read(timeout: Duration?) async throws(TerminalError) -> TerminalRead {
      actor.preconditionIsolated("the terminal read off the caller's actor")
      return try await scripted.read(timeout: timeout)
    }

    mutating func noteModes(_ modes: TerminalModes) {
      scripted.noteModes(modes)
    }

    mutating func restore() throws(TerminalError) {
      try scripted.restore()
    }
  }
#endif
