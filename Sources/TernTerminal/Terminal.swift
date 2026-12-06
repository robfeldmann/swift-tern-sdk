/// The program's half of a terminal, which a session writes its messages to and reads the
/// terminal's bytes from: a tty, a pseudo-terminal, or a terminal a test scripts.
///
/// A terminal is in raw mode before a session is given it, so every byte the terminal
/// sends arrives unread and nothing the program writes is echoed back. What it holds is
/// the program's alone, so it has one owner, which calls it on its own isolation: no
/// requirement is `Sendable`, and an implementation that waits on another thread hands
/// its result back to the caller. The one part another thread may call is ``waker``.
///
/// - ``write(_:)`` sends every byte or throws. After a throw the session counts none of
///   the write as sent: a write that carried a frame is handed to
///   `ProgramSession.writeRefused(_:)`, which rolls the frame back.
/// - ``read(timeout:)`` waits for the terminal's next bytes. ``TerminalRead/timedOut``
///   means the whole timeout passed with nothing to read, and the caller takes it as
///   such without reading a clock, so a scripted terminal can time out at once.
/// - A wake that comes while no read waits ends the next read, and wakes before one read
///   count once.
/// - ``noteModes(_:)`` tells the terminal which input modes the session turned on, so
///   that a process ended by a signal can still turn them off; the session itself writes
///   the bytes that turn them on and off.
/// - ``restore()`` puts the terminal back as it was before raw mode when the session ends
///   or finds no Tern. The first call does it and later calls do nothing, so a tty that
///   also restores when it is dropped restores once.
public protocol Terminal: ~Copyable {
  /// What wakes a ``read(timeout:)`` from another thread or task, nil when nothing can.
  var waker: (any TerminalWaker)? { get }

  /// The terminal's size in cells, nil when the system cannot say.
  var size: TerminalSize? { get }

  /// Writes all of `bytes`, in order, and returns once the terminal took them.
  ///
  /// The bytes are an array, so a terminal that writes from another thread takes them
  /// there without a copy.
  mutating func write(_ bytes: [UInt8]) async throws(TerminalError)

  /// Waits up to `timeout`, or with no limit when it is nil, for what the terminal does
  /// next.
  mutating func read(timeout: Duration?) async throws(TerminalError) -> TerminalRead

  /// Notes the input modes the session turned on, all of them each time, an empty set
  /// once it turned them off.
  mutating func noteModes(_ modes: TerminalModes)

  /// Puts the terminal back as it was before raw mode; does nothing after the first call.
  ///
  /// It is `mutating` rather than `consuming` so that a holder of
  /// `any Terminal & ~Copyable` can call it: Swift 6.3.3 cannot consume through that
  /// existential.
  mutating func restore() throws(TerminalError)
}

/// What one ``Terminal/read(timeout:)`` gave.
public enum TerminalRead: Equatable, Sendable {
  /// One or more bytes, as the terminal wrote them.
  case bytes([UInt8])
  /// The input ended: the terminal or its pty is gone, and every later read says so.
  case closed
  /// The timeout passed with nothing to read.
  case timedOut
  /// The terminal's ``Terminal/waker`` was woken.
  case woken
}

/// The input modes a session turns on in Tern and off at its close.
public struct TerminalModes: Hashable, OptionSet, Sendable {
  /// Bracketed paste (`CSI ? 2004 h`): a paste arrives between `CSI 200 ~` and
  /// `CSI 201 ~`, so pasted text never reads as keys or messages.
  public static let bracketedPaste = Self(rawValue: 1 << 0)
  /// The kitty keyboard protocol's first flag (`CSI > 1 u`): keys that are ambiguous in
  /// the legacy encoding, Escape and the modified keys, arrive as `CSI … u`.
  public static let kittyKeyboard = Self(rawValue: 1 << 1)

  /// The modes as bits: bracketed paste first.
  public var rawValue: UInt8

  /// The modes whose bits `rawValue` sets.
  public init(rawValue: UInt8) {
    self.rawValue = rawValue
  }
}

/// A terminal's size in cells.
public struct TerminalSize: Hashable, Sendable {
  /// How many cells fit across a line.
  public var columns: Int
  /// How many lines fit on the screen.
  public var rows: Int

  /// A size of `columns` cells by `rows` lines.
  public init(columns: Int, rows: Int) {
    self.columns = columns
    self.rows = rows
  }
}

/// What ends a terminal's read from another thread or task, as a program does when work
/// it started elsewhere has something to draw.
///
/// It is `Sendable` because waking from elsewhere is all it is for.
public protocol TerminalWaker: Sendable {
  /// Ends the terminal's current read with ``TerminalRead/woken``, or its next read
  /// when none waits.
  func wake()
}
