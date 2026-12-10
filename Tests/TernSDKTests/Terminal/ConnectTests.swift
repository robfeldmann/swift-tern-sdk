#if os(macOS) || os(Linux) || os(Windows)
  import Clocks
  import CustomDump
  import Foundation
  import TernCore
  import TernSDKTesting
  import TernWire
  import Testing

  @testable import TernSDK

  /// `connect` over a scripted terminal and a fake `tmux`, as the four SDKs' tests of their
  /// own `connect` hold it: the handshake's outcomes, the environments that skip it, what
  /// is written and in what order, what is restored on every path, and, inside tmux, the
  /// pane's titles turned off before `hello` and put back before the restore.
  @Suite(.timeLimit(.minutes(1)))
  struct ConnectTests {
    typealias Titled = TmuxTitledTerminal<ScriptedTerminal>
    typealias Connected<Value: TerminalSessionValue & ~Copyable> =
      Connection<Value, Titled, TestClock<Duration>>

    /// A `tmux` that agrees to every command, unless told otherwise, and notes what it
    /// was asked and what the terminal had been through by then.
    final class FakeTmux {
      /// One command it ran.
      struct Call {
        let arguments: [String]
        /// How many bytes the terminal had taken by then.
        let written: Int
        /// Whether the terminal was restored by then.
        let restored: Bool
      }

      /// The commands, in order.
      var calls: [Call] = []
      /// What `show-options` prints, nil to fail.
      var watched: String? = "1\n"
      /// Whether the command that turns the titles off fails.
      var refusesTitlesOff = false
      /// The terminal's log, which the calls look at.
      var log: ScriptedTerminal.Log?

      /// The commands as the shell would read them.
      var lines: [String] {
        calls.map { $0.arguments.joined(separator: " ") }
      }

      /// Runs `arguments`.
      func run(_ arguments: [String]) -> String? {
        calls.append(
          Call(
            arguments: arguments, written: log?.written.count ?? 0,
            restored: log?.entries.contains(.restored) ?? false))
        switch arguments.first {
        case "show-options":
          return watched
        case "set-option" where arguments.contains("off"):
          return refusesTitlesOff ? nil : ""
        default:
          return ""
        }
      }
    }

    struct Skip: CustomTestStringConvertible, Sendable {
      let name: String
      let environment: [String: String]

      var testDescription: String { name }
    }

    /// How many times `connect` opened the terminal.
    final class Opening {
      var opened = 0
      /// Runs when the terminal opens, before `connect` goes on.
      var onOpen: (() -> Void)?
      /// An error the terminal's owner gives an open, if any, as a tty gives one that
      /// another session holds.
      var refusal: (() -> TerminalError?)?
    }

    static let both: TerminalModes = [.bracketedPaste, .kittyKeyboard]
    static let deviceAttributesAnswer = Array("\u{1B}[?62;22c".utf8)
    static let tmuxEnvironment = ["TMUX": "/tmp/tmux-1/default,1,0", "TMUX_PANE": "%3"]
    static let watchLine = "show-options -qv @tern-tsp"
    static let offLine = "set-option -p -t %3 allow-set-title off"
    static let backLine = "set-option -pu -t %3 allow-set-title"
    static let query = Array("\u{1B}_tsp;q;".utf8)
    static let skips = [
      Skip(name: "TERN_TSP=0", environment: ["TERN_TSP": "0"]),
      Skip(name: "screen", environment: ["STY": "1.pts"]),
      Skip(name: "zellij", environment: ["ZELLIJ": "0"]),
      Skip(name: "tmux without a pane", environment: ["TMUX": "/tmp/tmux-1/default,1,0"]),
      Skip(
        name: "TERN_TSP=0 inside tmux",
        environment: tmuxEnvironment.merging(["TERN_TSP": "0"]) { _, new in new }),
    ]

    /// `connect` over `terminal`, which it opens at most once, as a terminal when
    /// `isTerminal` says so.
    static func connecting<Value: TerminalSessionValue & ~Copyable>(
      _ value: Value.Type, _ terminal: consuming ScriptedTerminal,
      environment: [String: String] = [:], tmux: FakeTmux = FakeTmux(),
      opening: Opening = Opening(), failing: TerminalError? = nil,
      configuration: SessionConfiguration = SessionLoop.configuration,
      modes: TerminalModes = both, isTerminal: Bool = true
    ) async throws(TerminalError) -> Connected<Value>? {
      let clock = terminal.clock
      tmux.log = terminal.log
      var held: ScriptedTerminal? = terminal
      return try await connect(
        configuration, as: value, environment: environment, isTerminal: { isTerminal },
        tmux: tmux.run,
        terminal: { () throws(TerminalError) -> ScriptedTerminal in
          opening.opened += 1
          opening.onOpen?()
          if let error = opening.refusal?() {
            throw error
          }
          if let failing {
            throw failing
          }
          guard let taken = held.take() else {
            throw .notATerminal
          }
          return taken
        }, clock: clock, modes: modes)
    }

    /// The driver of a connection that connected; records an issue otherwise.
    static func driver<Value: TerminalSessionValue & ~Copyable>(
      of result: consuming Connected<Value>?
    ) -> TerminalDriver<Value, Titled, TestClock<Duration>>? {
      switch consume result {
      case .some(.connected(let driver)):
        return driver
      case .some(.notTern(let reason, _)):
        Issue.record("not Tern: \(reason)")
      case .none:
        Issue.record("no connection")
      }
      return nil
    }

    /// The terminal of a connection that found no Tern for `reason`; records an issue
    /// otherwise.
    static func terminal<Value: TerminalSessionValue & ~Copyable>(
      of result: consuming Connected<Value>?,
      notTern expected: ProgramSession.NotTernReason
    ) -> Titled? {
      switch consume result {
      case .some(.connected):
        Issue.record("connected")
      case .some(.notTern(let reason, let terminal)):
        #expect(reason == expected)
        return terminal
      case .none:
        Issue.record("no connection")
      }
      return nil
    }

    /// Whether `result` found no Tern for `expected`, with a terminal to give back.
    static func found<Value: TerminalSessionValue & ~Copyable>(
      _ result: consuming Connected<Value>?,
      notTern expected: ProgramSession.NotTernReason
    ) -> Bool {
      terminal(of: result, notTern: expected) != nil
    }

    static func text(_ bytes: [UInt8]) -> String {
      String(validating: bytes, as: UTF8.self) ?? "\(bytes)"
    }

    /// What a test sees of `inputs`, one line each.
    static func seen(_ inputs: [DriverInput<ProgramSessionInput>]) -> [String] {
      inputs.map { input in
        switch input {
        case .key(let key):
          "key \(key.name), text \(key.text.map { "\"\($0)\"" } ?? "nil")"
        case .session(.event(let routed)):
          switch routed.event {
          case .theme(let theme): "theme dark \(theme.dark)"
          case .resize(let resize): "resize \(resize.columns)"
          default: "event"
          }
        case .session(.capabilities):
          "capabilities"
        case .session(let other):
          "\(other)"
        case .clipboard:
          "clipboard"
        case .ended:
          "ended"
        }
      }
    }

    /// A DA1 answer before the `hello` reply means no Tern: no connection, the terminal
    /// restored, nothing decided by the reply that follows.
    static func expectNoTernWhenDeviceAttributesComeFirst() async throws {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(deviceAttributesAnswer + SessionLoop.hello())])
      let log = terminal.log
      let noTern = found(
        try await connecting(ProgramSession.self, terminal),
        notTern: .deviceAttributesFirst)
      #expect(noTern)
      #expect(log.entries.last == .restored)
    }

    /// Whether no connection came of `result`.
    static func isNone<Value: TerminalSessionValue & ~Copyable>(
      _ result: consuming Connected<Value>?
    ) -> Bool {
      switch consume result {
      case .some: false
      case .none: true
      }
    }

    // MARK: The handshake

    @Test func `a hello reply before DA1 connects with its capabilities`() async throws {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello(credits: 3) + Self.deviceAttributesAnswer)])
      let (log, tmux, opening) = (terminal.log, FakeTmux(), Opening())
      let result = try await Self.connecting(
        ProgramSession.self, terminal, tmux: tmux, opening: opening)
      guard let driver = Self.driver(of: result) else {
        return
      }
      #expect(driver.value.capabilities?.credits == 3)
      #expect(driver.value.phase == .answered)
      #expect(
        Self.text(log.written)
          == #"\#u{1B}_tsp;q;{"app":"test","q":"hello","v":[1]}\#u{1B}\"#
          + "\u{1B}[c\u{1B}[?2004h\u{1B}[>1u")
      #expect(log.entries.contains(.modes(Self.both)))
      #expect(!log.entries.contains(.restored))
      #expect(opening.opened == 1)
      #expect(tmux.calls.isEmpty)
    }

    @Test func `the modes can be left off`() async throws {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello() + Self.deviceAttributesAnswer)])
      let log = terminal.log
      let result = try await Self.connecting(ProgramSession.self, terminal, modes: [])
      guard let driver = Self.driver(of: result) else {
        return
      }
      #expect(driver.value.phase == .answered)
      #expect(Self.text(log.written).hasSuffix("\u{1B}[c"))
      try await driver.close()
      #expect(!Self.text(log.written).contains("\u{1B}[?2004"))
      #expect(!Self.text(log.written).contains("\u{1B}[>1u"))
      #expect(!Self.text(log.written).contains("\u{1B}[<u"))
      #expect(log.entries.last == .restored)
    }

    @Test
    func `the handshake reads the hello and the capabilities, with raw mode on first`()
      async throws
    {
      let reply =
        "\u{1B}_tsp;r;"
        + #"{"r":"hello","v":1,"term":"tern","ver":"0.4.3","kinds":["col","text","el"],"#
        + #""features":["flow","styles"],"apc":65536,"credits":2,"cols":120,"#
        + #""cell":{"w":8,"h":17},"dark":true,"reduceMotion":false}"# + "\u{1B}\\"
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(Array(reply.utf8) + Self.deviceAttributesAnswer)])
      let log = terminal.log
      let (opening, configuration) = (
        Opening(),
        SessionConfiguration(
          hello: HelloQuery(versions: [1], app: "test", features: [.edit, .send]))
      )
      var writtenAtOpen: Int?
      opening.onOpen = { writtenAtOpen = log.written.count }
      let result = try await Self.connecting(
        ProgramSession.self, terminal, opening: opening, configuration: configuration)
      guard let driver = Self.driver(of: result) else {
        return
      }
      #expect(writtenAtOpen == 0)
      #expect(
        Self.text(log.written)
          == #"\#u{1B}_tsp;q;{"app":"test","features":["edit","send"],"q":"hello","v":[1]}\#u{1B}\"#
          + "\u{1B}[c\u{1B}[?2004h\u{1B}[>1u")
      let capabilities = driver.value.capabilities
      #expect(capabilities?.columns == 120)
      #expect(capabilities?.dark == true)
      #expect(capabilities?.credits == 2)
      #expect(capabilities?.features.contains(.flow) == true)
      #expect(capabilities?.draws(.el) == true)
      #expect(capabilities?.hour12 == false)
      try await driver.close()
      #expect(Self.text(log.written).hasSuffix("\u{1B}[<u\u{1B}[?2004l"))
      #expect(log.entries.suffix(3) == [.wrote(Self.both.resets), .modes([]), .restored])
    }

    @Test
    func `the key typed right after DA1 comes out first, then the paste, then the theme`()
      async throws
    {
      let batch =
        SessionLoop.hello(credits: 2) + Self.deviceAttributesAnswer
        + Array("x\u{1B}[200~paste\u{1B}[201~".utf8)
        + SessionLoop.event(#"{"ev":"theme","dark":true}"#)
      let terminal = ScriptedTerminal.answeringFirstQuery(with: [.bytes(batch)])
      let result = try await Self.connecting(ProgramSession.self, terminal)
      guard var driver = Self.driver(of: result) else {
        return
      }
      #expect(driver.value.capabilities?.dark == true)
      let inputs = try await driver.next(timeout: .zero)
      expectNoDifference(
        Self.seen(inputs),
        [
          "key x, text \"x\"", "key paste, text \"paste\"", "capabilities",
          "theme dark true",
        ])
      try await Self.expectNoTernWhenDeviceAttributesComeFirst()
    }

    @Test
    func `a key and a resize after the reply come out in order, with the new width`()
      async throws
    {
      let batch =
        SessionLoop.hello() + Array("z".utf8)
        + SessionLoop.event(#"{"ev":"resize","cols":77}"#)
      let terminal = ScriptedTerminal.answeringFirstQuery(with: [.bytes(batch)])
      let result = try await Self.connecting(ProgramSession.self, terminal)
      guard var driver = Self.driver(of: result) else {
        return
      }
      let inputs = try await driver.next(timeout: .zero)
      expectNoDifference(
        Self.seen(inputs),
        ["key z, text \"z\"", "capabilities", "resize 77"])
      #expect(driver.value.capabilities?.columns == 77)
      try await Self.expectNoTernWhenDeviceAttributesComeFirst()
    }

    @Test func `the handshake decides in arrival order and keeps what trails the reply`()
      async throws
    {
      let theme = SessionLoop.event(#"{"ev":"theme","dark":false}"#)
      let helloFirst = ScriptedTerminal.answeringFirstQuery(
        with: [
          .bytes(
            SessionLoop.hello() + Self.deviceAttributesAnswer + theme + Array("😀".utf8))
        ])
      let result = try await Self.connecting(ProgramSession.self, helloFirst)
      guard var driver = Self.driver(of: result) else {
        return
      }
      #expect(driver.value.capabilities?.dark == false)
      let inputs = try await driver.next(timeout: .zero)
      expectNoDifference(
        Self.seen(inputs),
        ["theme dark false", "key 😀, text \"😀\""])
      try await Self.expectNoTernWhenDeviceAttributesComeFirst()
    }

    @Test func `a raw mode or a DA1 write the terminal refuses throws its error`()
      async throws
    {
      let opening = Opening()
      do {
        _ = try await Self.connecting(
          ProgramSession.self, ScriptedTerminal(), opening: opening,
          failing: .system(.rawMode, code: 25))
        Issue.record("connected")
      } catch {
        #expect(error == .system(.rawMode, code: 25))
      }
      #expect(opening.opened == 1)
      // DA1 goes in the write of the hello (as in Rust), so refusing that write refuses both.
      let terminal = ScriptedTerminal(refusing: [Self.query])
      let log = terminal.log
      do {
        _ = try await Self.connecting(ProgramSession.self, terminal)
        Issue.record("connected")
      } catch {
        #expect(error == .system(.write, code: 5))
      }
      #expect(log.written.isEmpty)
      #expect(log.entries.last == .restored)
      // The modes stage: the refused write is the first mode, and the resets go out.
      let refusing = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello() + Self.deviceAttributesAnswer)],
        refusing: [Array("\u{1B}[?2004h".utf8)])
      let refusedLog = refusing.log
      do {
        _ = try await Self.connecting(ProgramSession.self, refusing)
        Issue.record("connected")
      } catch {
        #expect(error == .system(.write, code: 5))
      }
      #expect(refusedLog.entries.suffix(2) == [.wrote(Self.both.resets), .restored])
    }

    /// The SDK's part of the one-session-per-terminal rule is to pass on what `open`
    /// throws, and to leave the first session alone: here `open`'s refusal is the test's
    /// own closure (the first log has no restore yet), so it proves that, and that a
    /// connect after a close goes through, not that a second session is refused. The
    /// terminal's exclusivity is `TtyTests`' `a second open is refused while one holds the
    /// terminal, and a restore frees it`, which this test cannot replace.
    @Test
    func `a second connect over a terminal still held is refused, a third succeeds`()
      async throws
    {
      let first = ScriptedTerminal.answeringFirstQuery(with: [.bytes(SessionLoop.hello())]
      )
      let firstLog = first.log
      let refusal: () -> TerminalError? = {
        firstLog.entries.contains(.restored) ? nil : .inUse
      }
      let held = try await Self.connecting(ProgramSession.self, first)
      guard let driver = Self.driver(of: held) else {
        return
      }
      let second = Opening()
      second.refusal = refusal
      let before = firstLog.entries
      do {
        _ = try await Self.connecting(
          ProgramSession.self, ScriptedTerminal(), opening: second)
        Issue.record("connected")
      } catch {
        #expect(error == .inUse)
      }
      #expect(second.opened == 1)
      #expect(firstLog.entries == before)
      #expect(firstLog.entries.contains(.modes(Self.both)))
      try await driver.close()
      let third = Opening()
      third.refusal = refusal
      let again = try await Self.connecting(
        ProgramSession.self,
        ScriptedTerminal.answeringFirstQuery(with: [.bytes(SessionLoop.hello())]),
        opening: third)
      let connected = Self.driver(of: again) != nil
      #expect(connected)
      #expect(third.opened == 1)
    }

    @Test
    func `no connection comes of TERN_TSP=0, tmux without a pane or a non-terminal`()
      async throws
    {
      let cases: [([String: String], TerminalError?)] = [
        (["TERN_TSP": "0"], nil),
        (["TMUX": "/tmp/tmux-1/default,1,0"], nil),
        ([:], .notATerminal),
      ]
      for (environment, failing) in cases {
        let result = try await Self.connecting(
          ProgramSession.self, ScriptedTerminal(), environment: environment,
          failing: failing)
        let none = Self.isNone(result)
        #expect(none)
      }
    }

    @Test func `a session that assumes capabilities is connected without a reply`()
      async throws
    {
      let assumed = TerminalCapabilities(
        HelloReply(version: 1, terminal: "tern", kinds: [.col, .text], credits: 1))
      let terminal = ScriptedTerminal()
      let clock = terminal.clock
      let result = try await Self.connecting(
        ProgramSession.self, terminal,
        configuration: SessionConfiguration(
          hello: HelloQuery(versions: [1], app: "test"),
          start: .assuming(assumed, timeout: .seconds(1))))
      guard let driver = Self.driver(of: result) else {
        return
      }
      #expect(driver.value.phase == .assumed)
      #expect(clock.now == .init(offset: .zero))
    }

    @Test func `a DA1 answer first means no Tern, and the terminal comes back restored`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [
          .bytes(Array("k".utf8) + Self.deviceAttributesAnswer + SessionLoop.hello())
        ])
      let log = terminal.log
      let result = try await Self.connecting(ProgramSession.self, terminal)
      guard var back = Self.terminal(of: result, notTern: .deviceAttributesFirst) else {
        return
      }
      #expect(log.entries.last == .restored)
      #expect(!log.entries.contains(.modes(Self.both)))
      #expect(!Self.text(log.written).contains("\u{1B}[?2004h"))
      try await back.write(Array("plain".utf8))
      #expect(Self.text(log.written).hasSuffix("plain"))
      #expect(log.entries.filter { $0 == .restored }.count == 1)
    }

    @Test func `no reply in time means no Tern, and the terminal comes back restored`()
      async throws
    {
      let terminal = ScriptedTerminal()
      let (log, clock) = (terminal.log, terminal.clock)
      let result = try await Self.connecting(ProgramSession.self, terminal)
      let found = Self.found(result, notTern: .unanswered)
      #expect(found)
      #expect(clock.now == .init(offset: ProgramSession.helloTimeout))
      #expect(log.entries.last == .restored)
      #expect(Self.text(log.written).hasPrefix("\u{1B}_tsp;q;"))
      #expect(!log.entries.contains(.modes(Self.both)))
    }

    @Test func `input that ends before the reply means no Tern, restored`() async throws {
      let terminal = ScriptedTerminal(steps: [.closed])
      let (log, clock) = (terminal.log, terminal.clock)
      let result = try await Self.connecting(ProgramSession.self, terminal)
      guard var back = Self.terminal(of: result, notTern: .unanswered) else {
        return
      }
      #expect(clock.now == .init(offset: .zero))
      #expect(log.entries.last == .restored)
      try await back.write(Array("plain".utf8))
      #expect(Self.text(log.written).hasSuffix("plain"))
      #expect(log.entries.filter { $0 == .restored }.count == 1)
    }

    @Test func `a task already cancelled gets nothing, with nothing written or opened`()
      async throws
    {
      let (gate, _) = AsyncStream<Void>.makeStream()
      let task = Task {
        let terminal = ScriptedTerminal(wakes: true)
        let (log, opening) = (terminal.log, Opening())
        // Ends when the task is cancelled.
        for await _ in gate {}
        let result = try await Self.connecting(
          ProgramSession.self, terminal, opening: opening)
        return (Self.isNone(result), log.written, opening.opened)
      }
      task.cancel()
      let (none, written, opened) = try await task.value
      #expect(none)
      #expect(written.isEmpty)
      #expect(opened == 0)
    }

    @Test func `a task cancelled while it waits drains the answers, then restores`()
      async throws
    {
      typealias Outcome = (Bool, [ScriptedTerminal.Step], Bool)?
      let (handles, hand) = AsyncStream<Task<Outcome, any Error>>.makeStream()
      let task = Task { () async throws -> Outcome in
        // The task's own handle, which the test sends once it has it.
        var own: Task<Outcome, any Error>?
        for await handle in handles {
          own = handle
          break
        }
        // The answers of a terminal that is not Tern, which the cancelled wait leaves unread.
        let terminal = ScriptedTerminal.answeringFirstQuery(
          with: [.bytes(Self.deviceAttributesAnswer)], wakes: true)
        let (log, pending, opening) = (terminal.log, terminal.pending, Opening())
        // The task is cancelled once the terminal is open, before the first read.
        opening.onOpen = { own?.cancel() }
        let result = try await Self.connecting(
          ProgramSession.self, terminal, opening: opening)
        guard var back = Self.terminal(of: result, notTern: .unanswered) else {
          return nil
        }
        let restored = log.entries.last == .restored
        let unread = pending.steps
        try await back.write(Array("plain".utf8))
        return (restored, unread, Self.text(log.written).hasSuffix("plain"))
      }
      hand.yield(task)
      let outcome = try await task.value
      #expect(outcome?.0 == true)
      #expect(outcome?.1.isEmpty == true)
      #expect(outcome?.2 == true)
    }

    // MARK: Environments that skip the handshake

    @Test(arguments: skips)
    func `environments that skip the probe touch nothing and run no tmux`(
      _ skip: Skip
    ) async throws {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let (log, tmux, opening) = (terminal.log, FakeTmux(), Opening())
      let result = try await Self.connecting(
        ProgramSession.self, terminal, environment: skip.environment, tmux: tmux,
        opening: opening)
      let none = Self.isNone(result)
      #expect(none)
      #expect(opening.opened == 0)
      #expect(tmux.calls.isEmpty)
      #expect(log.written.isEmpty)
    }

    @Test func `a process whose terminal is not a terminal gets no connection`()
      async throws
    {
      let (tmux, opening) = (FakeTmux(), Opening())
      let result = try await Self.connecting(
        ProgramSession.self, ScriptedTerminal(), tmux: tmux, opening: opening,
        failing: .notATerminal)
      let none = Self.isNone(result)
      #expect(none)
      #expect(opening.opened == 1)
      #expect(tmux.calls.isEmpty)
    }

    @Test func `inside tmux, a process with no terminal runs no tmux and opens nothing`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let (log, tmux, opening) = (terminal.log, FakeTmux(), Opening())
      let result = try await Self.connecting(
        ProgramSession.self, terminal, environment: Self.tmuxEnvironment, tmux: tmux,
        opening: opening, isTerminal: false)
      let none = Self.isNone(result)
      #expect(none)
      #expect(opening.opened == 0)
      #expect(tmux.calls.isEmpty)
      #expect(log.written.isEmpty)
    }

    @Test func `a terminal another session owns is an error`() async throws {
      do {
        _ = try await Self.connecting(
          ProgramSession.self, ScriptedTerminal(), failing: .inUse)
        Issue.record("connected")
      } catch {
        #expect(error == .inUse)
      }
    }

    // MARK: Writes that fail

    @Test func `a refused hello throws, writes nothing and restores`() async throws {
      let terminal = ScriptedTerminal(refusing: [Self.query])
      let log = terminal.log
      do {
        _ = try await Self.connecting(ProgramSession.self, terminal)
        Issue.record("connected")
      } catch {
        #expect(error == .system(.write, code: 5))
      }
      #expect(log.written.isEmpty)
      #expect(log.entries.contains { if case .refused = $0 { true } else { false } })
      #expect(log.entries.last == .restored)
    }

    @Test func `refused modes throw and restore, with the modes tried reset`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello() + Self.deviceAttributesAnswer)],
        refusing: [Array("\u{1B}[?2004h".utf8)])
      let log = terminal.log
      do {
        _ = try await Self.connecting(ProgramSession.self, terminal)
        Issue.record("connected")
      } catch {
        #expect(error == .system(.write, code: 5))
      }
      #expect(log.entries.suffix(2) == [.wrote(Self.both.resets), .restored])
    }

    // MARK: Inside tmux

    @Test func `inside tmux hello goes out alone and the titles come back after close`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let (log, tmux) = (terminal.log, FakeTmux())
      let result = try await Self.connecting(
        ProgramSession.self, terminal, environment: Self.tmuxEnvironment, tmux: tmux)
      guard let driver = Self.driver(of: result) else {
        return
      }
      #expect(tmux.lines == [Self.watchLine, Self.offLine])
      #expect(tmux.calls[1].written == 0)
      #expect(Self.text(log.written).hasPrefix("\u{1B}_tsp;q;"))
      #expect(!Self.text(log.written).contains("\u{1B}[c"))
      #expect(driver.value.phase == .answered)
      try await driver.close()
      #expect(tmux.lines == [Self.watchLine, Self.offLine, Self.backLine])
      #expect(!tmux.calls[2].restored)
      #expect(tmux.calls[2].written == log.written.count)
      #expect(log.entries.last == .restored)
    }

    @Test func `inside tmux, a DA1 answer ahead of the reply does not decide`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(Self.deviceAttributesAnswer + SessionLoop.hello())])
      let (log, tmux, opening) = (terminal.log, FakeTmux(), Opening())
      var commandsAtOpen: [String] = []
      opening.onOpen = { commandsAtOpen = tmux.lines }
      let result = try await Self.connecting(
        ProgramSession.self, terminal, environment: Self.tmuxEnvironment, tmux: tmux,
        opening: opening)
      guard let driver = Self.driver(of: result) else {
        return
      }
      #expect(driver.value.phase == .answered)
      #expect(commandsAtOpen == [Self.watchLine])
      #expect(tmux.lines == [Self.watchLine, Self.offLine])
      #expect(tmux.calls[1].written == 0)
      #expect(!Self.text(log.written).contains("\u{1B}[c"))
      try await driver.close()
      #expect(tmux.lines == [Self.watchLine, Self.offLine, Self.backLine])
      #expect(!tmux.calls[2].restored)
      #expect(tmux.calls[2].written == log.written.count)
      #expect(log.entries.last == .restored)
    }

    @Test func `inside tmux, no reply puts the titles back, then restores the terminal`()
      async throws
    {
      let terminal = ScriptedTerminal()
      let (log, tmux) = (terminal.log, FakeTmux())
      let result = try await Self.connecting(
        ProgramSession.self, terminal, environment: Self.tmuxEnvironment, tmux: tmux)
      let found = Self.found(result, notTern: .unanswered)
      #expect(found)
      #expect(tmux.lines == [Self.watchLine, Self.offLine, Self.backLine])
      #expect(!tmux.calls[2].restored)
      #expect(
        Self.text(log.written)
          == #"\#u{1B}_tsp;q;{"app":"test","q":"hello","v":[1]}\#u{1B}\"#)
      #expect(log.entries.last == .restored)
    }

    @Test func `inside tmux, keys typed before the reply come out first`() async throws {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(Array("a".utf8)), .bytes(SessionLoop.hello() + Array("b".utf8))])
      let result = try await Self.connecting(
        ProgramSession.self, terminal, environment: Self.tmuxEnvironment)
      guard var driver = Self.driver(of: result) else {
        return
      }
      #expect(
        try await driver.next(timeout: .zero)
          == [.key(Key(name: "a", text: "a")), .key(Key(name: "b", text: "b"))])
    }

    @Test
    func `inside tmux, refusing the titles off means no TSP and nothing is written`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let (log, tmux) = (terminal.log, FakeTmux())
      tmux.refusesTitlesOff = true
      let result = try await Self.connecting(
        ProgramSession.self, terminal, environment: Self.tmuxEnvironment, tmux: tmux)
      let none = Self.isNone(result)
      #expect(none)
      #expect(tmux.lines == [Self.watchLine, Self.offLine])
      #expect(log.written.isEmpty)
      #expect(log.entries.contains(.restored))
    }

    @Test func `inside tmux, a driver dropped without its close puts the titles back`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let (log, tmux) = (terminal.log, FakeTmux())
      do {
        let result = try await Self.connecting(
          ProgramSession.self, terminal, environment: Self.tmuxEnvironment, tmux: tmux)
        _ = Self.driver(of: result)
      }
      #expect(tmux.lines == [Self.watchLine, Self.offLine, Self.backLine])
      #expect(!tmux.calls[2].restored)
      #expect(log.entries.suffix(2) == [.wrote(Self.both.resets), .restored])
    }

    @Test func `inside tmux, a refused hello puts the titles back before the restore`()
      async throws
    {
      let terminal = ScriptedTerminal(refusing: [Self.query])
      let (log, tmux) = (terminal.log, FakeTmux())
      do {
        _ = try await Self.connecting(
          ProgramSession.self, terminal, environment: Self.tmuxEnvironment, tmux: tmux)
        Issue.record("connected")
      } catch {
        #expect(error == .system(.write, code: 5))
      }
      #expect(tmux.lines == [Self.watchLine, Self.offLine, Self.backLine])
      #expect(!tmux.calls[2].restored)
      #expect(log.written.isEmpty)
    }

    @Test
    func `inside tmux, hello waits for no DA1 and refused modes put the titles back`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())], refusing: [Array("\u{1B}[?2004h".utf8)])
      let tmux = FakeTmux()
      do {
        _ = try await Self.connecting(
          ProgramSession.self, terminal, environment: Self.tmuxEnvironment, tmux: tmux)
        Issue.record("connected")
      } catch {
        #expect(error == .system(.write, code: 5))
      }
      #expect(tmux.lines == [Self.watchLine, Self.offLine, Self.backLine])
      #expect(!tmux.calls[2].restored)
    }

    @Test func `inside tmux, a session Tern does not draw gets no connection`()
      async throws
    {
      for watched in [nil, "\n", " \t\n"] as [String?] {
        let (tmux, opening) = (FakeTmux(), Opening())
        tmux.watched = watched
        let result = try await Self.connecting(
          ProgramSession.self, ScriptedTerminal(), environment: Self.tmuxEnvironment,
          tmux: tmux, opening: opening)
        let none = Self.isNone(result)
        #expect(none)
        #expect(tmux.lines == [Self.watchLine])
        #expect(opening.opened == 0)
      }
    }

    // MARK: Running a command

    #if !os(Windows)
      @Test func `a command's output comes back when it succeeds`() {
        #expect(runCommand("sh", ["-c", "printf hi"], timeout: .seconds(5)) == "hi")
      }

      @Test func `a command that fails, is missing or prints no UTF-8 gives nil`() {
        #expect(runCommand("sh", ["-c", "exit 1"], timeout: .seconds(5)) == nil)
        #expect(runCommand("tern-no-such-command", [], timeout: .seconds(5)) == nil)
        #expect(runCommand("sh", ["-c", #"printf '\377'"#], timeout: .seconds(5)) == nil)
      }

      @Test func `a command that outlives its timeout is killed and gives nil`() {
        let clock = ContinuousClock()
        let start = clock.now
        #expect(runCommand("sh", ["-c", "sleep 30"], timeout: .milliseconds(100)) == nil)
        #expect(start.duration(to: clock.now) < .seconds(10))
      }

      @Test func `a command that ignores SIGTERM is killed soon after, none left`()
        async throws
      {
        let clock = ContinuousClock()
        let start = clock.now
        let pidFile = FileManager.default.temporaryDirectory
          .appending(path: "tern-runcommand-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: pidFile) }
        let script = "trap '' TERM; echo $$ > '\(pidFile.path)'; exec sleep 30"
        #expect(runCommand("sh", ["-c", script], timeout: .milliseconds(500)) == nil)
        // The child sleeps 30 s; the timeout and the grace before SIGKILL are 0.7 s.
        #expect(start.duration(to: clock.now) < .seconds(10))
        let text = try String(contentsOf: pidFile, encoding: .utf8)
        let pid = try #require(
          Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)))
        // The shell is gone: no process answers to its id.
        #expect(kill(pid, 0) == -1)
      }
    #endif
  }
#endif
