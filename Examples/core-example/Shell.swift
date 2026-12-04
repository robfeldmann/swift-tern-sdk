import TernCore
import TernWire

/// The part of the program that owns a terminal's session: the one `ProgramSession`,
/// the writes to the terminal, the program's state and the timers the session asks for.
/// Everything here runs in the actor's isolation, so no other code touches the session.
actor Shell {
  /// What the shell writes to the terminal with: whether the terminal took the bytes.
  typealias Write = @Sendable ([UInt8]) -> Bool

  /// Where the program is: asking the terminal what it is, drawing in Tern through the
  /// session, drawing in plain text without it, or done. `leaving` is the moment between
  /// deciding to go on in plain text and closing the session, which waits for the end of
  /// the response that decided it.
  private enum Stage {
    case done
    case drawing
    case leaving
    case plain
    case probing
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
  private var stage = Stage.probing
  /// The bytes the session handed out before the handshake decided, and those handed out
  /// after the decision to go plain, which are the program's keys if the terminal is not
  /// Tern: the terminal's bytes, in order, up to what `close()` hands out.
  private var early: [UInt8] = []
  /// The program's own reading of the terminal's bytes without the session: the
  /// decoder takes the protocol's messages out, and the key reader skips escape
  /// sequences.
  private var decoder = TerminalStreamDecoder()
  private var keyReader = KeyReader()
  /// Whether a write was refused or a session call threw.
  private var failed = false
  /// How many responses are being handled, one inside another.
  private var depth = 0

  init(hello: HelloQuery, write: @escaping Write) {
    self.write = write
    session = ProgramSession(.init(hello: hello, probe: .alone))
  }

  /// Runs the program over what the terminal wrote, in order, until it ends: on Quit, on
  /// a quit key, on the end of input, or when the session or a write fails. Whether one
  /// did.
  func run(reading input: AsyncStream<[UInt8]>) async -> Bool {
    let reader = Task {
      for await bytes in input {
        self.receive(bytes)
      }
      self.finish()
    }
    reading = reader
    handle(session?.start())
    if session != nil, !write(Self.deviceAttributesQuery) {
      fail()
    }
    await reader.value
    return failed
  }

  /// Bytes the terminal wrote: the session's while there is one, else the key reader's.
  private func receive(_ bytes: [UInt8]) {
    switch stage {
    case .plain:
      decode(bytes)
    case .done, .leaving:
      break
    case .drawing, .probing:
      handle(session?.read(bytes))
    }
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
    depth += 1
    defer {
      depth -= 1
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
    // The session closes once the outermost response has handed out all its inputs: what
    // `close()` hands out is the end of the stream, and the response's later inputs come
    // before it.
    if depth == 1, stage == .leaving {
      closeForPlain()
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
    if stage == .leaving {
      // Going plain is decided, and the session is not drawn on: its events and
      // handshake items change nothing, and only the bytes are the program's.
      if case .bytes(let bytes) = input {
        early += bytes
      }
      return
    }
    switch input {
    case .deviceAttributes:
      handle(session?.deviceAttributesAnswered())
    case .handshake(.answered):
      if keyReader.keys(in: early).contains(.quit) {
        early = []
        finish()
      } else {
        show()
      }
    case .handshake(.notTern):
      goPlain()
    case .bytes(let bytes):
      switch stage {
      case .probing:
        early += bytes
      case .drawing:
        // The program's own keys while Tern draws: only the quit keys count.
        if keyReader.keys(in: bytes).contains(.quit) {
          finish()
        }
      case .plain:
        decode(bytes)
      case .done, .leaving:
        break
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

  /// Opens the surface and draws the view, if the terminal draws every kind it uses, else
  /// goes on in plain text.
  private func show() {
    guard let capabilities = session?.capabilities,
      counterView(count: count).kinds.allSatisfy(capabilities.draws)
    else {
      return goPlain()
    }
    stage = .drawing
    early = []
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
    failed = true
    finish()
  }

  /// Decides to go on without the session, as a framework does in a terminal that is not
  /// Tern. The session closes when the response being handled has handed out its inputs.
  private func goPlain() {
    if session != nil, stage != .leaving {
      stage = .leaving
    }
  }

  /// Closes the session, which hands out the bytes it held, and reads the terminal's bytes
  /// itself from here on. Those it handed out before and after the decision, those
  /// `close()` hands out, and then every later read are the key reader's, in the order
  /// the terminal wrote them. A message not yet ended comes out of `close()` from its
  /// introducer, so the decoder reads the rest of it, when it arrives, as a message and
  /// not as keys.
  private func closeForPlain() {
    guard let closing = session.take()?.close() else {
      return
    }
    stage = .plain
    stopTimers()
    keyReader = KeyReader()
    var bytes = early
    early = []
    for input in closing.inputs {
      if case .bytes(let held) = input {
        bytes += held
      }
    }
    writeEach(closing)
    drawLine()
    decode(bytes)
  }

  /// Reads bytes the session no longer sees: the decoder takes the protocol's messages
  /// out, as a late `hello` reply, and only the other bytes are the key reader's. The
  /// DA1 answer's bytes are the terminal's reply, not keys, so they are dropped too.
  private func decode(_ bytes: [UInt8]) {
    var keys: [Key] = []
    for item in decoder.feed(bytes) {
      if case .bytes(let other) = item {
        keys += keyReader.keys(in: other)
      }
    }
    take(keys)
  }

  /// Takes each key, in order: `+` and `-` change the count and the line shows it, and a
  /// quit key ends the program.
  private func take(_ keys: [Key]) {
    var changed = false
    for key in keys where stage == .plain {
      switch key {
      case .plus:
        count += 1
        changed = true
      case .minus:
        count -= 1
        changed = true
      case .quit:
        if changed {
          drawLine()
        }
        return finish()
      }
    }
    if changed, stage == .plain {
      drawLine()
    }
  }

  /// The counter as one line the program rewrites in place, with its keys named.
  private func drawLine() {
    guard stage == .plain else {
      return
    }
    if !write(Array("\rcount: \(count)   + - q\u{1B}[K".utf8)) {
      fail()
    }
  }

  private func stopTimers() {
    for timer in timers.values {
      timer.cancel()
    }
    timers = [:]
  }

  /// Writes what the session's `close()` returns, in order; one write the terminal
  /// refuses does not stop the others, as the session asks.
  private func writeEach(_ closing: ProgramSessionResponse) {
    for message in closing.writes {
      _ = write(message.bytes)
    }
  }

  /// Ends the program: closes the surface and the session if there is one, and ends the
  /// plain line if there was one.
  private func finish() {
    guard stage != .done else {
      return
    }
    let wasPlain = stage == .plain
    stage = .done
    reading?.cancel()
    stopTimers()
    if let closing = session.take()?.close() {
      writeEach(closing)
    }
    if wasPlain {
      _ = write(Array("\r\n".utf8))
    }
  }
}
