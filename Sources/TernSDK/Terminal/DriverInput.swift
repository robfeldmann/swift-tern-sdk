/// One thing a ``TerminalDriver`` hands its owner from ``TerminalDriver/next(timeout:)``.
enum DriverInput<Input> {
  /// A clipboard packet, read from the bytes the session passed through.
  case clipboard(ClipboardPacket)
  /// The terminal's input ended: it closed or a read failed. Every later call says so
  /// again.
  case ended
  /// A key or a paste, read from the bytes the session passed through.
  case key(Key)
  /// An input of the session: an event, a reply, a change of handshake or capabilities.
  case session(Input)

  /// The driver's input for what the key decoder read.
  init(_ input: TerminalInput) {
    switch input {
    case .clipboard(let packet): self = .clipboard(packet)
    case .key(let key): self = .key(key)
    }
  }
}

extension DriverInput: Equatable where Input: Equatable {}

extension DriverInput: Sendable where Input: Sendable {}
