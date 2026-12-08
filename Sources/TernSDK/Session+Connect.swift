public import TernCore
import TernWire

extension Session {
  /// Connects to the Tern that draws this process's terminal, if there is one, and
  /// starts a session on it.
  ///
  /// It decides from the environment whether to speak TSP at all, as the protocol's
  /// design guide asks of a program: `TERN_TSP=0`, a process whose input or output is
  /// not a terminal, `screen` and Zellij, and tmux unless its option `@tern-tsp` says
  /// Tern draws the pane. Then it puts the terminal in raw mode, writes the `hello`
  /// query (inside tmux, alone, with the pane's `allow-set-title` off; anywhere else
  /// with a DA1 request after it), and reads until the terminal answers.
  ///
  /// It is there on every system the package builds for, so a program needs no
  /// conditional compilation around it; on a system with no tty, which is any but macOS,
  /// Linux and Windows (iOS and WebAssembly, for one), it gives nil and writes nothing. A
  /// program with no tty of its own that has a terminal to give a session starts it with
  /// ``connect(_:terminal:clock:)``.
  ///
  /// - Returns: The session, once Tern answered `hello` (or at once, for a
  ///   configuration whose ``/TernCore/ProgramSession/Configuration/start`` assumes
  ///   capabilities), with bracketed paste and the kitty keyboard protocol's first flag
  ///   on. Keys, clipboard packets and events the terminal sent before the reply, with
  ///   it or after it reach the read loop, in the order they came and before anything
  ///   newer.
  ///
  ///   Nil when there is no Tern to talk to, and the program is to draw as plain text:
  ///   the system has no tty, the environment says not to speak TSP or the process has
  ///   no terminal, and nothing was written; or the handshake ended without Tern (a DA1
  ///   answer came first, nothing answered in time, the input ended, or the task was
  ///   cancelled while it waited), and the terminal is back as it was, in the mode and
  ///   with the pane's titles it had, after only the query and the DA1 request were
  ///   written. The keys typed during a handshake that found no Tern were read with it
  ///   and are dropped, as the Rust SDK drops them; they cannot be put back in the
  ///   terminal's input.
  ///
  ///   A cancelled task therefore gets nil too, as if there were no Tern: a task already
  ///   cancelled when it calls gets it at once, with nothing written; one cancelled while
  ///   it waits for the reply gets it once what the terminal still sends for 50 ms is
  ///   read and dropped, so the answers do not reach the shell, and the terminal is
  ///   restored. A caller that must tell cancellation from "no Tern" checks
  ///   `Task.isCancelled` on getting nil.
  ///
  /// - Throws: ``TerminalError/inUse`` while another terminal of this process is open;
  ///   ``TerminalError/system(_:code:)`` when raw mode, a write (`hello` and the modes
  ///   included) or the recording's file fails. The terminal is restored first.
  ///
  /// Setting `TERN_TSP_RECORD` to a path records every message of the session there as
  /// JSON lines, as the Rust SDK does; unset or empty, nothing is recorded.
  public static func connect(
    _ configuration: SessionConfiguration
  ) async throws(TerminalError) -> Session<Action>? {
    #if os(macOS) || os(Linux) || os(Windows)
      try await connect(
        configuration, environment: processEnvironment,
        isTerminal: { processHasTerminal }, tmux: runTmux,
        terminal: { () throws(TerminalError) -> Tty in try Tty() },
        clock: ContinuousClock(), modes: defaultConnectionModes)
    #else
      nil
    #endif
  }

  /// Connects as ``connect(_:)`` does, for a program named `app` that speaks the
  /// protocol versions this package does (``/TernWire/TSPProtocol/version``), with no
  /// features beyond version 1 and the handshake's usual probe and wait.
  ///
  /// `app` is the name the terminal shows for the pane.
  ///
  /// - Returns: What ``connect(_:)`` returns.
  /// - Throws: What ``connect(_:)`` throws.
  public static func connect(app: String) async throws(TerminalError) -> Session<Action>?
  {
    try await connect(SessionConfiguration(app: app))
  }

  /// Starts a session over `terminal`, a terminal the program supplies (a pseudo-terminal
  /// it opened, a pair of byte queues in memory, a scripted one), with the session's
  /// waits on `clock`: writes the `hello` query, with a DA1 request after it unless the
  /// configuration's probe is ``/TernCore/ProgramSession/Probe/alone``, and reads until
  /// the terminal answers, as ``connect(_:)`` does, on every system the package builds
  /// for.
  ///
  /// It reads nothing of the process: not `TERN_TSP`, `TERN_TSP_RECORD` or `tmux`, and it
  /// does not ask whether the process has a tty. Whether to speak TSP is the caller's to
  /// decide. `terminal` is in raw mode when it is given, and is read on the caller's
  /// isolation, as the session's own reads are.
  ///
  /// - Parameters:
  ///   - configuration: The `hello` query, the probe and when the session may open
  ///     surfaces.
  ///   - terminal: The program's terminal, which the session owns until it ends.
  ///   - clock: The clock the session's waits are kept on.
  /// - Returns: The session, once Tern answered `hello` (or at once, for a configuration
  ///   whose ``/TernCore/ProgramSession/Configuration/start`` assumes capabilities), with
  ///   bracketed paste and the kitty keyboard protocol's first flag on. Keys, clipboard
  ///   packets and events the terminal sent before the reply, with it or after it reach
  ///   the read loop, in the order they came and before anything newer.
  ///
  ///   Nil when no Tern answered, and the program is to draw as plain text: a DA1 answer
  ///   came first, nothing answered in time, the input ended, or the task was cancelled
  ///   (one already cancelled when it calls gets nil with nothing written). The terminal
  ///   is restored and dropped. The keys typed during a handshake that found no Tern
  ///   were read with it and are dropped.
  ///
  ///   A task cancelled while it waits is noticed at once for a terminal with a
  ///   ``Terminal/waker``, which the cancellation wakes, and for one with none when it
  ///   next hands the handshake input, or at the hello timeout at the latest.
  /// - Throws: ``TerminalError`` from a write the terminal refused (`hello` and the
  ///   modes included), with the terminal restored first, or from a restore that failed;
  ///   the first error is the one thrown.
  public static func connect<T: Terminal & ~Copyable, C: Clock<Duration>>(
    _ configuration: SessionConfiguration, terminal: consuming T,
    clock: C = ContinuousClock()
  ) async throws(TerminalError) -> Session<Action>? {
    guard !Task.isCancelled else {
      try terminal.restore()
      return nil
    }
    let connection = try await handshake(
      configuration, as: PageSession<Action>.self, terminal: terminal, clock: clock,
      modes: defaultConnectionModes, recorder: nil)
    switch consume connection {
    case .connected(let driver):
      return Session(driver: driver)
    case .notTern:
      return nil
    }
  }
}

extension SessionConfiguration {
  /// The configuration of a program named `app`, if it has a name: the protocol versions
  /// this package speaks, and the defaults for everything else.
  init(app: String?) {
    self.init(hello: HelloQuery(versions: [TSPProtocol.version], app: app))
  }
}

#if os(macOS) || os(Linux) || os(Windows)
  extension Session {
    /// ``connect(_:)`` over any terminal on any clock, which the tests give a scripted
    /// terminal and a manual one, with `environment`, an `isTerminal` and a `tmux` that
    /// run no process.
    ///
    /// The terminal is read on the caller's isolation, as the session's own reads are.
    static func connect<T: Terminal & ~Copyable, C: Clock<Duration>>(
      _ configuration: SessionConfiguration,
      environment: [String: String],
      isTerminal: () -> Bool,
      tmux: @escaping ([String]) -> String?,
      terminal open: () throws(TerminalError) -> T,
      clock: C,
      modes: TerminalModes,
      record: (String) throws(TerminalError) -> SessionRecorder = SessionRecorder.init(
        path:)
    ) async throws(TerminalError) -> Session<Action>? {
      let connection = try await TernSDK.connect(
        configuration, as: PageSession<Action>.self, environment: environment,
        isTerminal: isTerminal, tmux: tmux, terminal: open, clock: clock, modes: modes,
        record: record)
      switch consume connection {
      case .connected(let driver)?:
        return Session(driver: driver)
      case .notTern?:
        return nil
      case nil:
        return nil
      }
    }
  }
#endif
