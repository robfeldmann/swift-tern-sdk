import TernCore
import TernWire

/// The part of the program that owns a terminal's session: the one `ProgramSession`,
/// the writes to the terminal, the program's state and the timers the session asks for.
/// Everything here runs in the actor's isolation, so no other code touches the session.
actor Shell {
  /// What the shell writes to the terminal with: whether the terminal took the bytes.
  typealias Write = @Sendable ([UInt8]) -> Bool

  /// How the program ended.
  struct Outcome {
    /// Whether Tern drew the program's view; false when the terminal is not Tern.
    var drew: Bool
    /// Whether a write was refused or a session call threw.
    var failed: Bool
  }

  /// DA1, which the program asks itself after the `hello` query under `Probe.alone`.
  private static let deviceAttributesQuery: [UInt8] = [0x1B, 0x5B, 0x63]

  private let write: Write
  /// The session, until it is closed, which consumes it.
  private var session: ProgramSession?
  private var surface: ProgramSession.SurfaceID?
  private var timers: [ProgramSessionWait.Reason: Task<Void, Never>] = [:]
  private var reading: Task<Void, Never>?
  private var count = 0
  private var outcome = Outcome(drew: false, failed: false)

  init(hello: HelloQuery, write: @escaping Write) {
    self.write = write
    session = ProgramSession(.init(hello: hello, probe: .alone))
  }

  /// Runs the program over what the terminal wrote, in order, until it closes the
  /// session: on Quit, on a `q` or Control-C, on the end of input, when the terminal is
  /// not Tern, or when the session or a write fails.
  func run(reading input: AsyncStream<[UInt8]>) async -> Outcome {
    let reader = Task {
      for await bytes in input {
        self.handle(self.session?.read(bytes))
      }
      self.finish()
    }
    reading = reader
    handle(session?.start())
    if session != nil, !write(Self.deviceAttributesQuery) {
      fail()
    }
    await reader.value
    return outcome
  }

  private func timeOut(_ reason: ProgramSessionWait.Reason) {
    timers[reason] = nil
    handle(session?.timeOut(reason))
  }

  /// Writes the response's writes in order, then handles its inputs in order, then times
  /// its waits. Nothing for a session that is closed.
  private func handle(_ response: ProgramSessionResponse?) {
    guard let response else {
      return
    }
    for message in response.writes where !write(message.bytes) {
      // The terminal refused this write and the ones after it, so none of them went out.
      handle(session?.writeRefused(message.id))
      fail()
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
        guard !Task.isCancelled else {
          return
        }
        self.timeOut(wait.reason)
      }
    }
  }

  private func handle(_ input: ProgramSessionInput) {
    switch input {
    case .deviceAttributes:
      handle(session?.deviceAttributesAnswered())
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
    outcome.drew = true
    do throws(ProgramSessionError) {
      if case (let opened, let response)? = try session?.openSurface(
        .init(title: "Counter"))
      {
        surface = opened
        handle(response)
      }
    } catch {
      return fail()
    }
    render()
  }

  private func render() {
    guard let surface else {
      return
    }
    let view = SurfaceRegions(main: counterView(count: count).node())
    do throws(ProgramSessionError) {
      handle(try session?.render(view, on: surface))
    } catch {
      fail()
    }
  }

  /// Ends the program after a write the terminal refused or a call the session refused,
  /// which its exit status tells.
  private func fail() {
    outcome.failed = true
    finish()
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
