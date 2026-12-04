import CustomDump
import TernCore
import TernWire

/// The tty layer and the terminal, as a test plays them toward a ``ProgramSession``.
///
/// It owns the session and does what its owner does: it writes every write a response
/// returns, in order; tells the session of a write the terminal refuses; hands the
/// session what the terminal says; and plays the tty layer's part, which the session
/// never plays (the oracle's `terminal` field records it the same way):
///
/// - the paste and keyboard modes go out as one write once the handshake decides it
///   speaks to Tern (at once for a session that starts `assuming`), and their resets as
///   one write after the session's own writes at ``close()``;
/// - a terminal that is not Tern, or a write of modes it refuses, gives the tty back
///   (`restore`), and a refused setup resets the modes it attempted first;
/// - ``raw(_:)`` is a write of the program's own, between the session's.
///
/// What the terminal does is a ``Turn`` for each call, and ``log`` for all of them.
struct ScriptedTerminal: ~Copyable {
  /// Bytes of a write, compared as bytes and shown as text.
  struct Bytes: CustomDumpStringConvertible, Equatable {
    var value: [UInt8]

    var customDumpDescription: String {
      var text = "\""
      for byte in value {
        switch byte {
        case 0x1B: text += "\\e"
        case 0x22: text += "\\\""
        case 0x5C: text += "\\\\"
        case 0x20...0x7E: text.unicodeScalars.append(Unicode.Scalar(byte))
        default:
          text +=
            "\\x" + (byte < 16 ? "0" : "") + String(byte, radix: 16, uppercase: true)
        }
      }
      return text + "\""
    }

    init(_ value: [UInt8]) {
      self.value = value
    }
  }

  /// The tty modes the program asked for.
  struct Modes: Equatable {
    var bracketedPaste = true
    var kittyKeyboard = true

    /// The write that turns them on: the paste mode, then the keyboard's.
    var enabling: [UInt8] {
      Array(
        ((bracketedPaste ? "\u{1B}[?2004h" : "") + (kittyKeyboard ? "\u{1B}[>1u" : ""))
          .utf8)
    }

    /// The write that turns them off: the keyboard's, then the paste mode.
    var resetting: [UInt8] {
      Array(
        ((kittyKeyboard ? "\u{1B}[<u" : "") + (bracketedPaste ? "\u{1B}[?2004l" : ""))
          .utf8)
    }
  }

  /// One thing the terminal did, as the oracle's Rust terminal records it.
  enum Entry: Equatable {
    /// A write the terminal took.
    case write(Bytes)
    /// A write the terminal refused.
    case failed(Bytes)
    /// The modes the tty layer set, or `false` for both once it reset them.
    case modes(bracketedPaste: Bool, kittyKeyboard: Bool)
    /// The tty given back.
    case restore
  }

  /// What one call did: the terminal's entries, what the session handed the program, the
  /// waits it named, and whether any write was refused.
  struct Turn: Equatable {
    var entries: [Entry] = []
    var inputs: [ProgramSessionInput] = []
    var waits: [ProgramSessionWait] = []
    var refused = false

    /// The bytes the terminal took, write by write.
    var written: [[UInt8]] {
      entries.compactMap {
        if case .write(let bytes) = $0 { bytes.value } else { nil }
      }
    }
  }

  private var session: ProgramSession?
  private var modes = Modes()
  private var modesAreOn = false
  private var isRestored = false
  private var refusals: [[UInt8]] = []

  /// Everything the terminal did, in order.
  private(set) var log: [Entry] = []

  /// The session's phase; nil before ``start(_:modes:)`` and after ``close()``.
  private(set) var phase: ProgramSession.Phase?

  /// The session's capabilities, if it has any.
  private(set) var capabilities: TerminalCapabilities?

  /// A terminal that has no session yet.
  init() {}

  /// Makes the terminal refuse the next write that starts with `prefix`.
  mutating func refuseNext(startingWith prefix: [UInt8]) {
    refusals.append(prefix)
  }

  // MARK: What the program does

  /// Makes the session and starts it, with the modes the program wants.
  mutating func start(
    _ configuration: ProgramSession.Configuration, modes: Modes = Modes()
  ) -> Turn {
    self.modes = modes
    put(ProgramSession(configuration))
    return drive { $0.start() }
  }

  /// Calls the session, as the program does for a surface, an offer or a query.
  mutating func call(_ body: (inout ProgramSession) -> ProgramSessionResponse) -> Turn {
    drive(body)
  }

  /// Writes bytes of the program's own, as they are.
  mutating func raw(_ bytes: [UInt8]) -> Turn {
    var turn = Turn()
    _ = attempt(bytes, into: &turn)
    return turn
  }

  /// Ends the session: its own writes, going on past one the terminal refuses, then the
  /// modes' reset, and the tty given back.
  mutating func close() -> Turn {
    var turn = Turn()
    finish(&turn)
    return turn
  }

  // MARK: What the terminal does

  /// The terminal says `bytes`.
  mutating func read(_ bytes: [UInt8]) -> Turn {
    drive { $0.read(bytes) }
  }

  /// The DA1 the owner sent itself after a `hello` query sent alone was answered.
  mutating func deviceAttributesAnswered() -> Turn {
    drive { $0.deviceAttributesAnswered() }
  }

  /// The wait for `reason` ran out.
  mutating func timeOut(_ reason: ProgramSessionWait.Reason) -> Turn {
    drive { $0.timeOut(reason) }
  }

  // MARK: Playing

  private mutating func put(_ live: consuming ProgramSession) {
    phase = live.phase
    capabilities = live.capabilities
    session = consume live
  }

  private mutating func drive(
    _ body: (inout ProgramSession) -> ProgramSessionResponse
  ) -> Turn {
    guard var live = session.take() else {
      return Turn()
    }
    let response = body(&live)
    put(live)
    return settle(response)
  }

  /// Writes a response's writes and plays the tty layer's part for what it decided.
  private mutating func settle(_ response: ProgramSessionResponse) -> Turn {
    var turn = Turn(inputs: response.inputs, waits: response.waits)
    for write in response.writes where !attempt(write.bytes, into: &turn) {
      // The refused write and those after it did not go out.
      if var live = session.take() {
        let undone = live.writeRefused(write.id)
        put(live)
        turn.inputs += undone.inputs
        turn.waits += undone.waits
      }
      break
    }
    for case .handshake(let phase) in turn.inputs {
      switch phase {
      case .answered where !modesAreOn:
        enableModes(&turn)
      case .notTern:
        giveBackTty(&turn)
      default:
        break
      }
    }
    if phase == .assumed, !modesAreOn {
      enableModes(&turn)
    }
    return turn
  }

  /// Sets the modes; a terminal that refuses the write ends the session.
  private mutating func enableModes(_ turn: inout Turn) {
    modesAreOn = true
    record(
      .modes(bracketedPaste: modes.bracketedPaste, kittyKeyboard: modes.kittyKeyboard),
      in: &turn)
    let bytes = modes.enabling
    if !bytes.isEmpty, !attempt(bytes, into: &turn) {
      finish(&turn)
    }
  }

  /// Ends the session, resets the modes and gives the tty back.
  private mutating func finish(_ turn: inout Turn) {
    if let live = session.take() {
      phase = nil
      capabilities = nil
      let closing = live.close()
      turn.inputs += closing.inputs
      for write in closing.writes {
        _ = attempt(write.bytes, into: &turn)
      }
    }
    guard !isRestored else {
      return
    }
    let reset = modes.resetting
    if modesAreOn, !reset.isEmpty {
      _ = attempt(reset, into: &turn)
    }
    record(.modes(bracketedPaste: false, kittyKeyboard: false), in: &turn)
    giveBackTty(&turn)
  }

  private mutating func giveBackTty(_ turn: inout Turn) {
    guard !isRestored else {
      return
    }
    isRestored = true
    record(.restore, in: &turn)
  }

  /// Writes `bytes` unless the terminal is to refuse them; whether it took them.
  private mutating func attempt(_ bytes: [UInt8], into turn: inout Turn) -> Bool {
    if let index = refusals.firstIndex(where: { bytes.starts(with: $0) }) {
      refusals.remove(at: index)
      turn.refused = true
      record(.failed(Bytes(bytes)), in: &turn)
      return false
    }
    record(.write(Bytes(bytes)), in: &turn)
    return true
  }

  private mutating func record(_ entry: Entry, in turn: inout Turn) {
    turn.entries.append(entry)
    log.append(entry)
  }
}
