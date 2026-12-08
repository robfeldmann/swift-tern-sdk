package import TernCore

/// A program's side of a session as a ``TerminalDriver`` drives it: a value that does no
/// I/O and keeps no clock, as ``/TernCore/ProgramSession`` is, or one that wraps it.
///
/// The driver hands it every byte the terminal sends with ``read(_:)``, tells it of each
/// wait that ran out with ``timeOut(_:)`` and of a write the terminal refused with
/// ``writeRefused(_:)``, and writes, times and hands on what each call returns.
package protocol TerminalSessionValue: ~Copyable {
  /// What each call returns.
  associatedtype Response: TerminalSessionResponse

  /// Where the handshake is: the driver turns the input modes on once the session is
  /// ``/TernCore/ProgramSession/Phase/answered`` or
  /// ``/TernCore/ProgramSession/Phase/assumed``, and gives the terminal back once it is
  /// ``/TernCore/ProgramSession/Phase/notTern(_:)``.
  var phase: ProgramSession.Phase { get }

  /// A session that has sent nothing.
  init(_ configuration: SessionConfiguration)

  /// Starts the session: its `hello` query and the wait for the reply.
  mutating func start() -> Response

  /// Reads bytes the terminal wrote.
  mutating func read(_ bytes: Span<UInt8>) -> Response

  /// The wait for `reason` ran out.
  mutating func timeOut(_ reason: ProgramSessionWait.Reason) -> Response

  /// The terminal refused `write` of the latest response, and the writes after it were
  /// not written.
  mutating func writeRefused(_ write: ProgramSessionWrite.ID) -> Response

  /// Ends the session: the writes that close its surfaces.
  consuming func close() -> Response
}

/// What a ``TerminalSessionValue`` returns: writes, in order, the waits to start, and
/// inputs for the program.
package protocol TerminalSessionResponse {
  /// One thing the session hands the program.
  associatedtype Input

  /// What to write to the terminal, in order, each one write.
  var writes: [ProgramSessionWrite] { get }
  /// The waits to start, or start again, each with how long.
  var waits: [ProgramSessionWait] { get }
  /// What the session hands the program, in order.
  var inputs: [Input] { get }

  /// The session's own input that `input` is, if it is one: the driver reads the
  /// ``/TernCore/ProgramSessionInput/bytes(_:)`` among them as keys and clipboard
  /// packets.
  static func programInput(_ input: Input) -> ProgramSessionInput?
}

extension ProgramSession: TerminalSessionValue {}

extension ProgramSessionResponse: TerminalSessionResponse {
  /// Every input of a ``/TernCore/ProgramSession`` is its own.
  package static func programInput(_ input: ProgramSessionInput) -> ProgramSessionInput? {
    input
  }
}
