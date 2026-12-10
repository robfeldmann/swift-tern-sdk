/// The program's half of a terminal, which a session writes its messages to and reads the
/// terminal's bytes from: a tty, a pseudo-terminal, or a terminal a test scripts.
///
/// A terminal is in raw mode before a session is given it, so every byte the terminal
/// sends arrives unread and nothing the program writes is echoed back. What it holds is
/// the program's alone, so it has one owner, which calls it on its own isolation: no
/// requirement is `Sendable`, and an implementation that waits on another thread hands
/// its result back to the caller. The one part another thread may call is ``waker``.
/// Every call but ``size`` and ``waker`` is `mutating`, so nothing writes while a read
/// waits.
///
/// - ``write(_:)`` sends every byte or throws. After a throw the session counts none of
///   the write as sent: a write that carried a frame is handed to
///   ``/TernCore/ProgramSession/writeRefused(_:)``, which rolls the frame back.
/// - ``read(timeout:)`` waits for the terminal's next bytes. ``TerminalRead/timedOut``
///   promises only that nothing came for the program this time: a terminal may give it
///   before the timeout passed (a tty interrupted by a signal, a console whose event was
///   a key's release). Its caller keeps each wait as an instant of ``now``, reads
///   ``now`` after every read, and reads again until the instant has passed.
/// - ``now`` is the time the terminal's timeouts run out by, and the only time a session
///   reads: a session keeps no clock of its own, so a terminal and its timeouts cannot
///   disagree about what time it is. A tty gives the system's monotonic time; a terminal
///   a test scripts moves its own time with its reads, so a wait of any length runs at
///   once. A terminal that wraps another gives the time of the one it wraps.
/// - ``TerminalRead/closed`` is final: every later read gives it too. A read that throws
///   ends the input the same way, so a terminal whose reads fail is not read again.
/// - A wake that comes while no read waits ends the next read, and wakes before one read
///   count once.
/// - ``noteModes(_:)`` tells the terminal which input modes the session turned on, so
///   that a restore can turn them off; the session itself writes the bytes that turn
///   them on and off.
/// - ``restore()`` writes the resets of the modes last noted, if they are not empty, then
///   puts the terminal back as it was before raw mode, when the session ends or finds no
///   Tern. The first call does it and later calls do nothing, so a tty that also
///   restores when it ends restores once.
public protocol Terminal: ~Copyable {
  /// The instants ``now`` gives, and ``read(timeout:)``'s timeouts are counted in.
  associatedtype Instant: InstantProtocol<Duration> = ContinuousClock.Instant

  /// The time now, by which a ``read(timeout:)`` runs out: it moves on while a read
  /// waits, and never moves back. A session reads no other time.
  var now: Instant { get }

  /// What wakes a ``read(timeout:)`` from another thread or task, nil when nothing can.
  var waker: (any TerminalWaker)? { get }

  /// The terminal's size in cells now, nil when the system cannot say: a tty asks the
  /// system on every call.
  var size: TerminalSize? { get }

  /// Writes all of `bytes`, in order, and returns once the terminal took them.
  ///
  /// The bytes are an array, so a terminal that writes from another thread takes them
  /// there without a copy.
  mutating func write(_ bytes: [UInt8]) async throws(TerminalError)

  /// Waits up to `timeout`, or with no limit when it is nil, for what the terminal does
  /// next; it may give ``TerminalRead/timedOut`` sooner, as the type's summary says.
  mutating func read(timeout: Duration?) async throws(TerminalError) -> TerminalRead

  /// Notes the input modes the session turned on, all of them each time, an empty set
  /// once it turned them off.
  mutating func noteModes(_ modes: TerminalModes)

  /// Writes the resets of the modes last noted, if they are not empty, then puts the
  /// terminal back as it was before raw mode; does nothing after the first call.
  ///
  /// A tty restores when it ends too, from its `deinit`, so that a session dropped
  /// without its close leaves no mode on. That is why this is `mutating` and not
  /// `consuming`: a consuming restore would end with `discard self` to keep the `deinit`
  /// from restoring again, and Swift refuses `discard self` on a type whose stored
  /// properties are not trivially destroyed, as a tty's waker is not. So the first call
  /// restores and the later ones, the `deinit`'s included, do nothing.
  mutating func restore() throws(TerminalError)
}

/// What one ``Terminal/read(timeout:)`` gave.
public enum TerminalRead: Equatable, Sendable {
  /// One or more bytes, as the terminal wrote them.
  case bytes([UInt8])
  /// The input ended: the terminal or its pty is gone, or a read failed, and every
  /// later read says so.
  case closed
  /// Nothing came for the program this time, whether or not the timeout passed.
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

  /// The bytes that turn these modes off, as the Rust SDK's `mode_reset` writes them:
  /// the kitty keyboard protocol's pop (`CSI < u`), then bracketed paste's reset
  /// (`CSI ? 2004 l`). A terminal's ``Terminal/restore()`` writes them for the modes
  /// last noted.
  public var resets: [UInt8] {
    var bytes: [UInt8] = []
    if contains(.kittyKeyboard) {
      bytes += [0x1B, 0x5B, 0x3C, 0x75]
    }
    if contains(.bracketedPaste) {
      bytes += [0x1B, 0x5B, 0x3F, 0x32, 0x30, 0x30, 0x34, 0x6C]
    }
    return bytes
  }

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
