public import TernCore

/// Something the terminal said, as a ``Session``'s read loop gives it.
public enum SessionInput<Action> {
  /// The action a handler of the event's surface's page gives for `event`, which the
  /// handler took.
  case action(Action, from: RoutedEvent)
  /// An `OSC 5522` clipboard packet the terminal sent.
  case clipboard(ClipboardPacket)
  /// Everything else, as ``TernCore/ProgramSession`` gives it: the events no handler
  /// takes (on a node with none for it, an unknown node, a closed surface or none),
  /// blobs answers, capabilities, DA1 answers, failures, the handshake's end and
  /// surfaces gone.
  case input(ProgramSessionInput)
  /// A key the user pressed, or a paste.
  case key(Key)
}

extension SessionInput: Equatable where Action: Equatable {}

extension SessionInput: Sendable where Action: Sendable {}

extension SessionInput {
  /// `input` as the read loop gives it, nil for the end of the input.
  init?(_ input: DriverInput<PageSessionInput<Action>>) {
    switch input {
    case .clipboard(let packet):
      self = .clipboard(packet)
    case .ended:
      return nil
    case .key(let key):
      self = .key(key)
    case .session(.action(let action, let event)):
      self = .action(action, from: event)
    case .session(.input(let input)):
      self = .input(input)
    }
  }
}
