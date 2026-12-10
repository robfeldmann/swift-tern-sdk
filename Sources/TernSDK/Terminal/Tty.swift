#if os(macOS) || os(Linux) || os(Windows)
  import CTernTty
  import Foundation

  /// The process's own terminal, in raw mode for as long as it is open.
  ///
  /// Opening it saves the input's modes and puts the input in raw mode: no echo, no line
  /// editing, no signals from keys, the output's processing kept. On Windows it turns on
  /// the console's virtual terminal input and output and makes its output UTF-8, and reads
  /// the console's text as UTF-8. One terminal is open at a time in a process.
  ///
  /// ``restore()``, or the end of a terminal never restored, writes the resets of the
  /// input modes last noted with ``noteModes(_:)``, then undoes raw mode, so a session
  /// dropped by a thrown `try` leaves no mode on in Tern. So do SIGINT, SIGTERM, SIGHUP,
  /// SIGQUIT and a crash's signal before they end the program, and its `exit`; on Windows,
  /// a console control event and an unhandled exception. Such a signal then takes its
  /// default action, whatever handler the program had set; one the program ignores stays
  /// ignored. On Windows, Ctrl-C and Ctrl-Break likewise end the process whatever control
  /// handler the program had set.
  ///
  /// A read waits on a thread of its own, so it holds no thread of the caller's while it
  /// waits; the ``waker`` ends it from any task.
  public struct Tty: Terminal, ~Copyable {
    private let input: Int32
    private let output: Int32
    private var restored = false

    /// The system's monotonic time, which the timeouts of ``read(timeout:)`` run by.
    public var now: ContinuousClock.Instant { .now }

    public var waker: (any TerminalWaker)? { TtyWaker() }

    public var size: TerminalSize? {
      let window = tern_tty_size(output)
      guard window.columns > 0, window.rows > 0 else {
        return nil
      }
      return TerminalSize(columns: Int(window.columns), rows: Int(window.rows))
    }

    /// Opens the terminal of the process's standard input and output.
    ///
    /// - Throws: ``TerminalError/inUse`` while another `Tty` of this process is open,
    ///   ``TerminalError/notATerminal`` when the input or the output is not a terminal, and
    ///   ``TerminalError/system(_:code:)`` when the system refuses raw mode or the wake.
    public init() throws(TerminalError) {
      try self.init(input: 0, output: 1)
    }

    /// Opens the terminal that `input` reads from and `output` writes to.
    init(input: Int32, output: Int32) throws(TerminalError) {
      let opened = tern_tty_open(input, output)
      switch opened.outcome {
      case .done:
        break
      case .in_use:
        throw .inUse
      case .not_a_terminal:
        throw .notATerminal
      case .wake_failed:
        throw .system(.open, code: Int(opened.code))
      case .raw_mode_failed:
        throw .system(.rawMode, code: Int(opened.code))
      }
      self.input = input
      self.output = output
    }

    /// The width in columns of the terminal `output` writes to, whatever its height, as
    /// the Rust SDK reads it; nil when it writes to none or the terminal says 0.
    static func columns(of output: Int32) -> Int? {
      let columns = tern_tty_size(output).columns
      return columns > 0 ? Int(columns) : nil
    }

    /// Whether `descriptor` is a terminal (on Windows, a console), found without opening
    /// or changing it.
    static func isTerminal(_ descriptor: Int32) -> Bool {
      tern_tty_is_terminal(descriptor) != 0
    }

    /// Up to 4,096 bytes, as one read gives them.
    private static func read(_ input: Int32, milliseconds: Int32) -> Result<
      TerminalRead, TerminalError
    > {
      var buffer = [UInt8](repeating: 0, count: 4_096)
      var span = buffer.mutableSpan
      let result = tern_tty_read(input, &span, milliseconds)
      switch result.outcome {
      case .bytes:
        return .success(.bytes(Array(buffer[..<Int(result.count)])))
      case .closed:
        return .success(.closed)
      case .timed_out:
        return .success(.timedOut)
      case .woken:
        return .success(.woken)
      case .failed:
        return .failure(.system(.read, code: Int(result.code)))
      }
    }

    /// A timeout in whole milliseconds, rounded up so a wait never ends early; -1 for none.
    private static func milliseconds(_ timeout: Duration?) -> Int32 {
      guard let timeout else {
        return -1
      }
      guard timeout > .zero else {
        return 0
      }
      let (seconds, attoseconds) = timeout.components
      let whole = seconds.multipliedReportingOverflow(by: 1_000)
      let part = (attoseconds + 999_999_999_999_999) / 1_000_000_000_000_000
      guard !whole.overflow, whole.partialValue < Int64(Int32.max) - part else {
        return Int32.max
      }
      return Int32(whole.partialValue + part)
    }

    public mutating func write(_ bytes: [UInt8]) async throws(TerminalError) {
      let code = tern_tty_write(output, bytes.span)
      if code != 0 {
        throw .system(.write, code: Int(code))
      }
    }

    public mutating func read(timeout: Duration?) async throws(TerminalError)
      -> TerminalRead
    {
      let milliseconds = Self.milliseconds(timeout)
      if milliseconds == 0 {
        return try Self.read(input, milliseconds: 0).get()
      }
      let input = self.input
      let result = await withCheckedContinuation { continuation in
        Thread.detachNewThread {
          continuation.resume(returning: Self.read(input, milliseconds: milliseconds))
        }
      }
      return try result.get()
    }

    /// Keeps `modes`' resets as what ``restore()`` and the terminal's end write first.
    public mutating func noteModes(_ modes: TerminalModes) {
      let resets = modes.resets
      tern_tty_note_resets(resets.span)
    }

    /// Writes the resets of the input modes last noted, then undoes raw mode; later calls
    /// do nothing.
    public mutating func restore() throws(TerminalError) {
      guard !restored else {
        return
      }
      restored = true
      let closed = tern_tty_close()
      switch closed.outcome {
      case .done:
        return
      case .write_failed:
        throw .system(.write, code: Int(closed.code))
      case .restore_failed:
        throw .system(.restore, code: Int(closed.code))
      }
    }

    deinit {
      if !restored {
        _ = tern_tty_close()
      }
    }
  }

  /// Ends the tty's current or next read from any thread.
  struct TtyWaker: TerminalWaker {
    func wake() {
      tern_tty_wake()
    }
  }
#endif
