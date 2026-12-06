/// Why a terminal failed a call. A refused write sent none of its bytes as far as the
/// session can tell, and a failed read ends the terminal's input: every later read gives
/// ``TerminalRead/closed``.
public enum TerminalError: Error, Equatable {
  /// The process's terminal is already open in this process, so a second session
  /// cannot take it until the first restores it.
  case inUse
  /// Standard input or standard output is not a terminal.
  case notATerminal
  /// The system refused a step: which one, and the code it gave (`errno` on macOS and
  /// Linux, `GetLastError()` on Windows, 0 when it gave none).
  case system(Step, code: Int)

  /// A step of a terminal's work that the system can refuse.
  public enum Step: Hashable, Sendable {
    /// Opening the terminal and what wakes it.
    case open
    /// Putting the terminal in raw mode.
    case rawMode
    /// Reading the terminal's input.
    case read
    /// Opening the file a session's recording is appended to.
    case record
    /// Putting the terminal back as it was.
    case restore
    /// Writing to the terminal.
    case write
  }
}
