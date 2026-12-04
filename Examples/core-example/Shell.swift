import TernCore
import TernWire

/// The part of the program that owns a terminal's session: the one `ProgramSession`,
/// the writes to the terminal, the program's state and the timers the session asks for.
/// Everything here runs in the actor's isolation, so no other code touches the session.
actor Shell {
  /// What the shell writes to the terminal with: whether the terminal took the bytes.
  typealias Write = @Sendable ([UInt8]) -> Bool

  /// DA1, which the program asks itself after the `hello` query under `Probe.alone`.
  private static let deviceAttributesQuery: [UInt8] = [0x1B, 0x5B, 0x63]

  private let write: Write
  /// The session, until it is closed, which consumes it.
  private var session: ProgramSession?
  private var surface: ProgramSession.SurfaceID?
  private var timers: [ProgramSessionWait.Reason: Task<Void, Never>] = [:]
  private var reading: Task<Void, Never>?
  private var count = 0
  /// Whether Tern drew the program's view; false when the terminal is not Tern.
  private var drew = false

  init(hello: HelloQuery, write: @escaping Write) {
    self.write = write
    session = ProgramSession(.init(hello: hello, probe: .alone))
  }

  /// Runs the program over what the terminal wrote, in order, until it closes the
  /// session: on Quit, on a `q` or Control-C, on the end of input, or when the
  /// terminal is not Tern. Whether Tern drew the view.
  func run(reading input: AsyncStream<[UInt8]>) async -> Bool {
    let reader = Task {
      for await bytes in input {
        self.receive(bytes)
      }
      self.finish()
    }
    reading = reader
    send { $0.start() }
    if !write(Self.deviceAttributesQuery) {
      finish()
    }
    await reader.value
    return drew
  }

  private func receive(_ bytes: [UInt8]) {
    send { $0.read(bytes) }
  }

  private func timeOut(_ reason: ProgramSessionWait.Reason) {
    timers[reason] = nil
    send { $0.timeOut(reason) }
  }

  /// Makes one call on the session and handles what it returns; a call it refuses ends
  /// the program. Nothing once the session is closed.
  private func send(
    _ call: (inout ProgramSession) throws(ProgramSessionError) -> ProgramSessionResponse
  ) {
    guard var current = session.take() else {
      return
    }
    do throws(ProgramSessionError) {
      let response = try call(&current)
      session = consume current
      handle(response)
    } catch {
      session = consume current
      finish()
    }
  }

  /// Writes the response's writes in order, then handles its inputs in order, then times
  /// its waits.
  private func handle(_ response: ProgramSessionResponse) {
    for message in response.writes where !write(message.bytes) {
      // The terminal refused this write and the ones after it, so none of them went out.
      send { $0.writeRefused(message.id) }
      finish()
      return
    }
    for input in response.inputs {
      handle(input)
    }
    for wait in response.waits where session != nil {
      timers[wait.reason]?.cancel()
      timers[wait.reason] = Task {
        do {
          try await Task.sleep(for: wait.duration)
        } catch {
          return
        }
        self.timeOut(wait.reason)
      }
    }
  }

  private func handle(_ input: ProgramSessionInput) {
    switch input {
    case .deviceAttributes:
      send { $0.deviceAttributesAnswered() }
    case .handshake(.answered):
      show()
    case .handshake(.notTern):
      finish()
    case .bytes(let bytes):
      // The program's own keys: `q` and Control-C quit.
      if bytes.contains(where: { $0 == UInt8(ascii: "q") || $0 == 0x03 }) {
        finish()
      }
    case .event(let routed):
      guard routed.surface == surface, case .action(let action) = routed.event else {
        return
      }
      switch action.act {
      case "plus":
        count += 1
        render()
      case "minus":
        count -= 1
        render()
      case "quit":
        finish()
      default:
        break
      }
    case .surfaceGone:
      finish()
    default:
      break
    }
  }

  /// Opens the surface and draws the view, if the terminal draws every kind it uses.
  private func show() {
    guard let capabilities = session?.capabilities,
      counterView(count: count).kinds.allSatisfy(capabilities.draws)
    else {
      return finish()
    }
    drew = true
    send { session throws(ProgramSessionError) in
      let (opened, response) = try session.openSurface(.init(title: "Counter"))
      self.surface = opened
      return response
    }
    render()
  }

  private func render() {
    guard let surface else {
      return
    }
    let view = SurfaceRegions(main: counterView(count: count).node(id: "main"))
    send { session throws(ProgramSessionError) in
      try session.render(view, on: surface)
    }
  }

  /// Closes the surface and the session, and writes what that returns; one write the
  /// terminal refuses does not stop the others, as the session asks.
  private func finish() {
    reading?.cancel()
    for timer in timers.values {
      timer.cancel()
    }
    timers = [:]
    if let closing = session.take()?.close() {
      for message in closing.writes {
        _ = write(message.bytes)
      }
    }
  }
}
