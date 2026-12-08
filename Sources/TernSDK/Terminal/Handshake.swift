import TernCore

/// How a handshake over a terminal ended.
enum Connection<
  Value: TerminalSessionValue & ~Copyable, T: Terminal & ~Copyable, C: Clock<Duration>
>: ~Copyable {
  /// The terminal answered the `hello` query, or the session starts on assumed
  /// capabilities: the driver is started, has turned the input modes on, and holds the
  /// keys, clipboard packets and other inputs that came with the reply or before it,
  /// in order, for the owner's first ``TerminalDriver/next(timeout:)``.
  case connected(TerminalDriver<Value, T, C>)
  /// No Tern is there: a DA1 answer came before the reply, no reply came in time, the
  /// input ended or the task was cancelled first. The terminal comes back restored, as
  /// it was before the connection, to draw on without Tern; the keys typed during the
  /// handshake are dropped, as the Rust SDK drops them.
  case notTern(ProgramSession.NotTernReason, T)
}

/// The input modes a session turns on once Tern answers, unless its owner says
/// otherwise: bracketed paste and the kitty keyboard protocol's first flag.
let defaultConnectionModes: TerminalModes = [.bracketedPaste, .kittyKeyboard]

/// Starts a session of `Value` on `configuration` over `terminal`, which is in raw mode,
/// and reads until the handshake ends: the part of a connection that needs nothing of
/// the process.
///
/// The `hello` query goes out with the driver's start, with a DA1 request after it
/// unless the configuration's probe is ``/TernCore/ProgramSession/Probe/alone``. A
/// session whose ``/TernCore/ProgramSession/Configuration/start`` assumes capabilities is
/// connected as soon as that write is done. Otherwise the terminal is read on the
/// caller's isolation until the reply, a DA1 answer, the end of the input, or a
/// cancellation; keys, clipboard packets and events that came before the reply or with it
/// stay in the connected driver, in their order, for its first read.
///
/// With `recorder`, every message of the session is recorded.
///
/// It ends one of these ways, each with the terminal as it found it:
///
/// - ``Connection/connected(_:)``.
/// - ``Connection/notTern(_:_:)``: the terminal comes back restored. A handshake that
///   went unanswered ends without a drain, as does an input that ended. The handshake of
///   a cancelled task first reads what the terminal still sends for 50 ms and drops it
///   (``TerminalDriver/abandon()``), so that the answers the terminal asked for do not
///   reach the shell.
/// - A throw: a write the terminal refused, `hello` and the modes included, with the
///   terminal restored first, or a restore that failed. The first error is the one
///   thrown.
func handshake<
  Value: TerminalSessionValue & ~Copyable, T: Terminal & ~Copyable, C: Clock<Duration>
>(
  _ configuration: SessionConfiguration,
  as value: Value.Type,
  terminal: consuming T,
  clock: C,
  modes: TerminalModes,
  recorder: consuming SessionRecorder?
) async throws(TerminalError) -> Connection<Value, T, C> {
  var driver = TerminalDriver(
    value: Value(configuration), terminal: terminal, clock: clock, modes: modes,
    recorder: recorder)
  do throws(TerminalError) {
    try await driver.start()
  } catch {
    driver.restoreAndDrop()
    throw error
  }
  guard driver.value.phase == .waiting else {
    return .connected(driver)
  }
  func phase(of input: DriverInput<Value.Response.Input>) -> ProgramSession.Phase? {
    guard case .session(let input) = input,
      case .handshake(let phase)? = Value.Response.programInput(input)
    else {
      return nil
    }
    return phase
  }
  func isCapabilities(_ input: DriverInput<Value.Response.Input>) -> Bool {
    guard case .session(let input) = input,
      case .capabilities? = Value.Response.programInput(input)
    else {
      return false
    }
    return true
  }
  var early: [DriverInput<Value.Response.Input>] = []
  while true {
    var inputs: [DriverInput<Value.Response.Input>]
    do throws(TerminalError) {
      inputs = try await driver.next(timeout: nil)
    } catch {
      driver.restoreAndDrop()
      throw error
    }
    for index in inputs.indices {
      guard let phase = phase(of: inputs[index]) else {
        continue
      }
      // The reply's capabilities follow the end of the handshake; both are the answer,
      // which the owner reads off the value.
      let next = index + 1
      inputs.removeSubrange(
        index..<(next < inputs.endIndex && isCapabilities(inputs[next])
          ? next + 1 : next))
      guard case .notTern(let reason) = phase else {
        driver.handBack(early + inputs)
        return .connected(driver)
      }
      return .notTern(reason, driver.takeTerminal())
    }
    early += inputs
    let ended = inputs.contains {
      if case .ended = $0 {
        return true
      }
      return false
    }
    if ended || Task.isCancelled {
      return .notTern(.unanswered, try await driver.abandon())
    }
  }
}
