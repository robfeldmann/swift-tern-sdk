import TernWire

/// The handshake's part of a session: the phase, the capabilities, the `hello` wait and
/// what the terminal said before the reply decided it.
struct HandshakeState: Equatable {
  var phase: ProgramSession.Phase
  var capabilities: TerminalCapabilities?
  let configuration: ProgramSession.Configuration
  /// How long the `hello` reply may take, while the session waits for it.
  var replyTimeout: Duration?
  /// What the terminal said while the reply was awaited, handed out when it decides.
  var held: [TerminalStreamDecoder.Item] = []
  /// Whether the DA1 answer to the `hello` query's own DA1 has come and been taken.
  var ownDeviceAttributesTaken = false

  /// Whether the session still waits for the `hello` reply.
  var isAwaitingReply: Bool {
    switch phase {
    case .waiting, .assumed:
      true
    case .unstarted, .answered, .notTern:
      false
    }
  }

  /// Whether the terminal's bytes, failures and DA1 answers wait for the reply: only
  /// with the session's own DA1 probe, while the reply is awaited.
  var holdsInput: Bool {
    phase == .waiting && configuration.probe == .withDeviceAttributes
  }

  init(_ configuration: ProgramSession.Configuration) {
    self.configuration = configuration
    phase = .unstarted
    capabilities = nil
  }

  /// Leaves `.unstarted` for the phase the configuration names; the capabilities it
  /// assumes, if any.
  mutating func begin() -> TerminalCapabilities? {
    switch configuration.start {
    case .afterReply(let timeout):
      phase = .waiting
      replyTimeout = timeout
      return nil
    case .assuming(let assumed, let timeout):
      phase = .assumed
      capabilities = assumed
      replyTimeout = timeout
      return assumed
    }
  }

  /// The `hello` reply came: its capabilities are the terminal's.
  mutating func answer(_ answered: TerminalCapabilities) {
    phase = .answered
    capabilities = answered
    replyTimeout = nil
  }

  /// The handshake ended without Tern.
  mutating func fail(_ reason: ProgramSession.NotTernReason) {
    phase = .notTern(reason)
    capabilities = nil
    replyTimeout = nil
  }

  /// The inputs held so far, which are no longer held.
  mutating func takeHeld() -> [TerminalStreamDecoder.Item] {
    let taken = held
    held = []
    return taken
  }
}
