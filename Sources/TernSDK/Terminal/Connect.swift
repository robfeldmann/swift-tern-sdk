#if os(macOS) || os(Linux) || os(Windows)
  import Foundation
  import TernCore

  /// How a handshake over a terminal ended.
  enum Connection<
    Value: TerminalSessionValue & ~Copyable, T: Terminal & ~Copyable, C: Clock<Duration>
  >: ~Copyable {
    /// The terminal answered the `hello` query, or the session starts on assumed
    /// capabilities: the driver is started, has turned the input modes on, and holds the
    /// keys, clipboard packets and other inputs that came with the reply or before it,
    /// in order, for the owner's first ``TerminalDriver/next(timeout:)``.
    case connected(TerminalDriver<Value, T, C>)
    /// No Tern is there: a DA1 answer came before the reply, no reply came in time, the
    /// input ended or the task was cancelled first. The terminal comes back restored, as
    /// it was before the connection, to draw on without Tern; the keys typed during the
    /// handshake are dropped, as the Rust SDK drops them.
    case notTern(ProgramSession.NotTernReason, T)
  }

  /// A terminal inside tmux, with the pane's `allow-set-title` option turned off while the
  /// session speaks TSP.
  ///
  /// tmux gives every APC string to the pane's title (`set-option allow-set-title`
  /// decides whether it may), so with the option on, each TSP message would rename the
  /// pane. ``turnTitlesOff()`` sets the option off for the pane, before the `hello` query
  /// goes out, and the option is unset, back to its inherited value, just before the
  /// terminal is restored, whichever way that happens: ``restore()``, which the driver
  /// calls when the session ends or finds no Tern, or the end of the value, so a driver
  /// dropped without its close, or by a thrown error, puts it back too. It is put back
  /// by the same `tmux` command that turned it off.
  ///
  /// A death by a signal or a crash leaves the option off: only the tty's handler runs
  /// then, and it knows nothing of tmux. That is the Rust SDK's behaviour; Go, Python and
  /// TypeScript close the session on SIGINT, SIGTERM and SIGHUP, and so put the option
  /// back.
  ///
  /// Without a pane it forwards everything and runs no command.
  struct TmuxTitledTerminal<Inner: Terminal & ~Copyable>: Terminal, ~Copyable {
    private var inner: Inner
    private let pane: String?
    private let tmux: ([String]) -> String?
    private var titlesAreOff = false

    /// What wakes a waiting read, as the terminal inside gives it.
    var waker: (any TerminalWaker)? {
      inner.waker
    }

    /// The size of the terminal inside.
    var size: TerminalSize? {
      inner.size
    }

    /// `inner` in the tmux pane `pane` (`TMUX_PANE`, like `%3`), or on its own when `pane`
    /// is nil; `tmux` runs a `tmux` command and gives its output, nil when it fails.
    init(
      _ inner: consuming Inner, pane: String?, tmux: @escaping ([String]) -> String?
    ) {
      self.inner = inner
      self.pane = pane
      self.tmux = tmux
    }

    /// Turns the pane's `allow-set-title` off; nothing to do without a pane.
    ///
    /// - Returns: false when tmux refused, and nothing will be put back: the session must
    ///   not speak TSP then.
    mutating func turnTitlesOff() -> Bool {
      guard let pane else {
        return true
      }
      guard tmux(["set-option", "-p", "-t", pane, "allow-set-title", "off"]) != nil else {
        return false
      }
      titlesAreOff = true
      return true
    }

    /// Unsets the pane's `allow-set-title` once, if ``turnTitlesOff()`` turned it off.
    private mutating func putTitlesBack() {
      guard titlesAreOff, let pane else {
        return
      }
      titlesAreOff = false
      _ = tmux(["set-option", "-pu", "-t", pane, "allow-set-title"])
    }

    /// Writes `bytes` to the terminal inside.
    mutating func write(_ bytes: [UInt8]) async throws(TerminalError) {
      try await inner.write(bytes)
    }

    /// Reads from the terminal inside.
    mutating func read(timeout: Duration?) async throws(TerminalError) -> TerminalRead {
      try await inner.read(timeout: timeout)
    }

    /// Notes `modes` in the terminal inside.
    mutating func noteModes(_ modes: TerminalModes) {
      inner.noteModes(modes)
    }

    /// Puts the pane's titles back, then restores the terminal inside, so the titles come
    /// back before the terminal is restored, whether the restore throws or not. The
    /// driver's close writes its mode resets before this; a value dropped without its
    /// close writes them from the terminal inside's own restore, after the titles are back.
    mutating func restore() throws(TerminalError) {
      putTitlesBack()
      try inner.restore()
    }

    deinit {
      // A deinit may consume what it holds, which a mutating call on it may not.
      if titlesAreOff, let pane {
        _ = tmux(["set-option", "-pu", "-t", pane, "allow-set-title"])
      }
      var leaving = inner
      try? leaving.restore()
    }
  }

  /// Polls `process` until it has ended or `seconds` have passed.
  private func waitForExit(_ process: Process, upTo seconds: Double) {
    let limit = Date(timeIntervalSinceNow: seconds)
    while process.isRunning, Date() < limit {
      Thread.sleep(forTimeInterval: 0.005)
    }
  }

  /// Runs `command` with `arguments`, found on the `PATH` of the environment as the shell
  /// finds it, and waits up to `timeout` for it.
  ///
  /// A command still running at `timeout` is signalled (SIGTERM, then SIGKILL), and the
  /// call returns about 0.4 s later at most. Only the command itself is signalled; the
  /// processes it started are not, and nothing waits for them. One wait has no limit: a
  /// command that ends in time but leaves a process of its own holding its standard
  /// output keeps the read of that output waiting until that process ends, as the Rust
  /// SDK's does.
  ///
  /// - Returns: what the command wrote to its standard output, nil when it is not found,
  ///   fails, outlives `timeout` (and is then killed) or prints what is not UTF-8. Its
  ///   standard input is empty and its standard error is dropped.
  func runCommand(_ command: String, _ arguments: [String], timeout: Duration) -> String?
  {
    #if os(Windows)
      let separator: Character = ";"
      let names = [command + ".exe", command]
    #else
      let separator: Character = ":"
      let names = [command]
    #endif
    let environment = ProcessInfo.processInfo.environment
    let folders = (environment["PATH"] ?? "").split(separator: separator)
    var executable: String?
    search: for folder in folders {
      for name in names {
        let path = URL(filePath: String(folder)).appending(path: name).path
        if FileManager.default.isExecutableFile(atPath: path) {
          executable = path
          break search
        }
      }
    }
    guard let executable else {
      return nil
    }
    let process = Process()
    process.executableURL = URL(filePath: executable)
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    let output = Pipe()
    process.standardOutput = output
    do {
      try process.run()
    } catch {
      return nil
    }
    let (seconds, attoseconds) = timeout.components
    let deadline = Date(
      timeIntervalSinceNow: Double(seconds) + Double(attoseconds) / 1e18)
    while process.isRunning {
      if Date() >= deadline {
        // SIGTERM first, a short grace, then SIGKILL for a child that ignores it. On
        // Windows `terminate()` already ends the process unconditionally.
        process.terminate()
        waitForExit(process, upTo: 0.2)
        #if !os(Windows)
          if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
          }
        #endif
        // Never `waitUntilExit()`: on Linux, swift-corelibs-foundation's `Process` learns
        // of the exit when the socket whose child end the process was started with is
        // closed, and a descendant that inherited that end (`sh -c "sleep 30"` under
        // dash, which forks `sleep`) keeps it open, so `isRunning` stays true, and the
        // wait with it, until the descendant ends, though the child is dead.
        waitForExit(process, upTo: 0.2)
        return nil
      }
      Thread.sleep(forTimeInterval: 0.005)
    }
    guard process.terminationStatus == 0,
      let data = try? output.fileHandleForReading.readToEnd()
    else {
      return nil
    }
    return String(validating: data, as: UTF8.self)
  }

  /// Runs a `tmux` command: its standard output, nil when it fails or takes longer than
  /// half a second.
  func runTmux(_ arguments: [String]) -> String? {
    runCommand("tmux", arguments, timeout: .milliseconds(500))
  }

  /// The input modes a session turns on once Tern answers, unless its owner says
  /// otherwise: bracketed paste and the kitty keyboard protocol's first flag.
  let defaultConnectionModes: TerminalModes = [.bracketedPaste, .kittyKeyboard]

  /// The environment of the process.
  var processEnvironment: [String: String] {
    ProcessInfo.processInfo.environment
  }

  /// Whether the process's standard input and standard output are both terminals, as
  /// a session needs them, found without opening either.
  var processHasTerminal: Bool {
    Tty.isTerminal(0) && Tty.isTerminal(1)
  }

  /// Writes `text` to standard output through the C library's stream, as Swift's `print`
  /// does, and then flushes every output stream, so what another route writes later
  /// (a `FileHandle`, a child process that inherits the descriptor) comes out after it
  /// even when standard output is a pipe or a file.
  func writeStandardOutput(_ text: String) {
    // swiftlint:disable:next no_print
    print(text, terminator: "")
    fflush(nil)
  }

  /// The file name of the process's executable without its extension, as the Rust SDK
  /// names a program in `hello` when its owner names none; nil when the system gives none.
  var executableName: String? {
    let name = ProcessInfo.processInfo.processName
    guard let dot = name.lastIndex(of: "."), dot != name.startIndex else {
      return name.isEmpty ? nil : name
    }
    return String(name[..<dot])
  }

  /// Connects to the Tern that draws `open`'s terminal, if there is one: asks
  /// `isTerminal` whether there is a terminal at all, decides from `environment` whether
  /// to speak TSP (``probe(environment:tmux:)``, which asks `tmux` only inside tmux),
  /// opens the terminal, starts a session of `Value` on `configuration` with the probe's
  /// answer for its `probe`, and reads until the handshake ends.
  ///
  /// Inside tmux, the pane's `allow-set-title` goes off before `hello`, which goes out
  /// alone (``TmuxTitledTerminal``). Keys, clipboard packets and events that arrive
  /// before or with the reply are not lost: the connected driver hands them out first,
  /// in their order.
  ///
  /// It ends one of these ways, each with the terminal as it found it:
  ///
  /// - nil, with nothing written: `isTerminal` says there is no terminal (and neither
  ///   `tmux` nor `open` is called), as the Rust SDK checks for one before its probe; the
  ///   environment says not to speak TSP (and `open` is not called); `open` threw
  ///   ``TerminalError/notATerminal``; or inside tmux the pane's titles could not be
  ///   turned off (and the terminal is restored).
  /// - ``Connection/notTern(_:_:)``: the terminal is not Tern; it comes back restored.
  /// - ``Connection/connected(_:)``.
  /// - A throw: the terminal is restored, the pane's titles back, and the session
  ///   dropped. A write the terminal refuses, `hello` and the modes included, throws its
  ///   error, as the four SDKs do.
  ///
  /// A session whose ``ProgramSession/Configuration/start`` assumes capabilities is
  /// connected as soon as `hello` is written, without waiting for the reply.
  ///
  /// A task already cancelled when it calls returns nil at once, with nothing written and
  /// `open` not called. A task cancelled while it waits for the reply ends the handshake
  /// as unanswered: what the terminal still sends for 50 ms is read and dropped, as
  /// ``TerminalDriver/close()`` does, so the answers it asked for never reach the shell
  /// or the program's plain path, and then the terminal is restored.
  ///
  /// - Parameters:
  ///   - isTerminal: Whether the input and the output `open` would open are terminals,
  ///     found without opening them.
  ///   - tmux: Runs a `tmux` command and gives its standard output, nil when it fails.
  ///   - open: Opens the terminal, in raw mode; it runs only once the environment lets
  ///     the session speak TSP.
  ///   - modes: The input modes turned on once the terminal answers.
  ///   - record: Opens the recording at a path, which `TERN_TSP_RECORD` names in
  ///     `environment` (nothing is recorded when it is unset or empty), as the Rust SDK
  ///     does, once the terminal is open. A failure to open it is thrown, with the
  ///     terminal restored.
  func connect<
    Value: TerminalSessionValue & ~Copyable, T: Terminal & ~Copyable, C: Clock<Duration>
  >(
    _ configuration: ProgramSession.Configuration,
    as value: Value.Type,
    environment: [String: String],
    isTerminal: () -> Bool,
    tmux: @escaping ([String]) -> String?,
    terminal open: () throws(TerminalError) -> T,
    clock: C,
    modes: TerminalModes = defaultConnectionModes,
    record: (String) throws(TerminalError) -> SessionRecorder = SessionRecorder.init(
      path:)
  ) async throws(TerminalError) -> Connection<Value, TmuxTitledTerminal<T>, C>? {
    guard !Task.isCancelled, isTerminal() else {
      return nil
    }
    guard let decided = probe(environment: environment, tmux: tmux) else {
      return nil
    }
    let opened: T
    do {
      opened = try open()
    } catch {
      if error == .notATerminal {
        return nil
      }
      throw error
    }
    var titled = TmuxTitledTerminal(
      opened, pane: decided == .alone ? environment["TMUX_PANE"] : nil, tmux: tmux)
    guard titled.turnTitlesOff() else {
      try titled.restore()
      return nil
    }
    // A failure to open the recording drops `titled`, which restores the terminal.
    let recorder: SessionRecorder?
    if let path = environment["TERN_TSP_RECORD"], !path.isEmpty {
      recorder = try record(path)
    } else {
      recorder = nil
    }
    var configuration = configuration
    configuration.probe = decided
    var driver = TerminalDriver(
      value: Value(configuration), terminal: titled, clock: clock, modes: modes,
      recorder: recorder)
    try await driver.start()
    guard driver.value.phase == .waiting else {
      return .connected(driver)
    }
    func handshake(_ input: DriverInput<Value.Response.Input>) -> ProgramSession.Phase? {
      guard case .session(let input) = input,
        case .handshake(let phase)? = Value.Response.programInput(input)
      else {
        return nil
      }
      return phase
    }
    func isCapabilities(_ input: DriverInput<Value.Response.Input>) -> Bool {
      guard case .session(let input) = input,
        case .capabilities? = Value.Response.programInput(input)
      else {
        return false
      }
      return true
    }
    var early: [DriverInput<Value.Response.Input>] = []
    while true {
      var inputs = try await driver.next(timeout: nil)
      for index in inputs.indices {
        guard let phase = handshake(inputs[index]) else {
          continue
        }
        // The reply's capabilities follow the end of the handshake; both are the answer,
        // which the owner reads off the value.
        let next = index + 1
        inputs.removeSubrange(
          index..<(next < inputs.endIndex && isCapabilities(inputs[next])
            ? next + 1 : next))
        guard case .notTern(let reason) = phase else {
          driver.handBack(early + inputs)
          return .connected(driver)
        }
        return .notTern(reason, driver.takeTerminal())
      }
      early += inputs
      let ended = inputs.contains {
        if case .ended = $0 {
          return true
        }
        return false
      }
      if ended || Task.isCancelled {
        return .notTern(.unanswered, try await driver.abandon())
      }
    }
  }
#endif
