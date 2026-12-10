import TernCore

/// Drives a session over a terminal: writes what the session returns, reads what the
/// terminal sends, keeps the session's waits as instants of the terminal's
/// ``Terminal/now``, which is the only time it reads, and reads the bytes the session
/// passes through as keys and clipboard packets.
///
/// The session's own logic is the value's. The driver adds the terminal's part, as the
/// Rust SDK's `Session` plays it: once the handshake answers (or the session starts on
/// assumed capabilities) it notes the input modes and writes them on; once the session
/// finds no Tern it gives the terminal back; ``close()`` writes the session's last writes
/// and the modes' resets, reads what still arrives for a moment, and gives the terminal
/// back. A driver dropped without its close leaves that to the terminal's own end, which
/// writes the resets of the modes last noted, so no mode stays on.
///
/// Time follows these rules:
///
/// 1. A wait is an instant, the terminal's `now` plus its duration, set when a response
///    names it, one for each reason; ``next(timeout:)`` adds its caller's for that call
///    alone.
/// 2. The session's undecided input and the key decoder's pending bytes share one hold:
///    the last bytes read plus 30 ms. At it the driver times the session's undecided
///    input out, feeds what that gives to the key decoder and flushes it, at once, so a
///    lone Escape is a key 30 ms after its bytes. Bytes the session hands the key
///    decoder later, as when the handshake gives up the input it held, are held to the
///    same instant, so an Escape typed during a handshake that times out is a key of its
///    own, handed out with the handshake's end when its 30 ms have passed by then.
/// 3. Before every read the driver reads `now` and fires every instant that has passed.
///    If inputs are in hand, ``next(timeout:)`` returns them. If the caller's instant
///    has passed and the call has read once, it returns. Otherwise it reads: a poll,
///    with a timeout of zero, when the caller's instant has passed, else with the
///    nearest instant less now, or no limit when there is none.
/// 4. After every read it goes back to 3, so a read that ends early reads again, and
///    time spent on bytes, a wake or a slow write counts against every wait: a stream of
///    bytes or wakes does not hold a wait open. A call reads at most once after its
///    instant, so ready bytes that decode to nothing do not hold a poll open either, as
///    the Rust SDK's poll does: they are the next call's.
/// 5. A wake fires the instants that have passed and returns what is in hand, possibly
///    nothing. When the input ends, ``next(timeout:)`` returns what is in hand and then
///    ``DriverInput/ended``.
///
/// It has one owner, which calls it on its own isolation: nothing writes while a read
/// waits. A task cancelled while ``next(timeout:)`` reads wakes the terminal, which ends
/// the read as a wake; a terminal with no waker reads on. ``close()`` reads for 50 ms of
/// the terminal's time from the start of its drain, through wakes and reads that time
/// out early, and ends sooner only when the input ends or a read fails.
struct TerminalDriver<
  Value: TerminalSessionValue & ~Copyable, T: Terminal & ~Copyable
>: ~Copyable {
  /// What the driver hands its owner.
  typealias Input = DriverInput<Value.Response.Input>

  /// The session, which the owner calls for the responses it gives ``write(_:)``.
  var value: Value

  private var terminal: T
  private let modes: TerminalModes
  private var recorder: SessionRecorder?
  private var keys = KeyDecoder()
  /// The instant each wait the session named runs out.
  private var waits: [ProgramSessionWait.Reason: T.Instant] = [:]
  /// The instant the undecided input and the key decoder's pending bytes are decided.
  private var hold: T.Instant?
  /// The instant the last bytes were read, from which the hold runs.
  private var lastRead: T.Instant?
  /// What the next call of ``next(timeout:)`` returns.
  private var inHand: [Input] = []
  private var modesAreOn = false
  private var isRestored = false
  private var inputEnded = false

  /// What wakes a waiting ``next(timeout:)`` from another task, nil when nothing can.
  var waker: (any TerminalWaker)? {
    terminal.waker
  }

  /// A driver of `value` over `terminal`, which keeps time by `terminal`'s ``Terminal/now``,
  /// turns `modes` on once the handshake answers, and gives every write and read to
  /// `recorder`.
  init(
    value: consuming Value, terminal: consuming T, modes: TerminalModes,
    recorder: consuming SessionRecorder?
  ) {
    self.value = value
    self.terminal = terminal
    self.modes = modes
    self.recorder = recorder
  }

  /// Reads what the terminal still sends for 50 ms after the close, so late replies never
  /// reach the shell, and gives it to the recording. A wake or an early timeout reads
  /// again until the 50 ms are up, as the Python SDK drains; the Rust SDK stops at either,
  /// so a wake left from another task would let a late reply through. Each wake a read
  /// returns is one the terminal took, so wakes cannot hold the drain past its end.
  private static func drain(
    _ terminal: inout T, recorder: inout SessionRecorder?
  ) async {
    let until = terminal.now.advanced(by: .milliseconds(50))
    while terminal.now < until {
      switch try? await terminal.read(timeout: terminal.now.duration(to: until)) {
      case .bytes(let bytes):
        recorder?.received(bytes)
      case .timedOut, .woken:
        continue
      case .closed, nil:
        return
      }
    }
  }

  /// Starts the session and writes its `hello` query.
  mutating func start() async throws(TerminalError) {
    try await apply(value.start())
  }

  /// Writes `response`'s writes, in order, and keeps its inputs and waits. When the
  /// terminal refuses a write, the session takes it and every later one back, none of
  /// the later ones is written, what that gives is kept for the next
  /// ``next(timeout:)``, and the error is thrown.
  mutating func write(_ response: Value.Response) async throws(TerminalError) {
    try await apply(response)
  }

  /// Writes `bytes` of the program's own, as they are, between the session's writes.
  mutating func write(raw bytes: [UInt8]) async throws(TerminalError) {
    try await terminal.write(bytes)
  }

  /// Reads until there is something to hand on, up to `timeout` (nil: no limit), as the
  /// type's rules of time say; an empty array when the time ran out or a wake came first.
  ///
  /// It throws when a write it makes fails: a frame an acknowledgement released, or the
  /// modes the handshake turned on. What it read is kept for the next call.
  mutating func next(timeout: Duration?) async throws(TerminalError) -> [Input] {
    let start = terminal.now
    let deadline = timeout.map { start.advanced(by: $0) }
    var hasRead = false
    while true {
      try await fireInstants()
      if !inHand.isEmpty || inputEnded {
        return takeInHand()
      }
      let now = terminal.now
      let wait: Duration?
      if let deadline, deadline <= now {
        guard !hasRead else {
          return []
        }
        wait = .zero
      } else {
        wait = nearestInstant(before: deadline).map { now.duration(to: $0) }
      }
      hasRead = true
      switch await read(timeout: wait) {
      case .success(.bytes(let bytes)):
        try await received(bytes)
      case .success(.timedOut):
        continue
      case .success(.woken):
        try await fireInstants()
        return takeInHand()
      case .success(.closed), .failure:
        inputEnded = true
      }
    }
  }

  /// Puts `inputs` back in hand, ahead of everything else: the next ``next(timeout:)``
  /// hands them out first, in their order, before anything newer and without a read, at
  /// the instant it is called. For an owner that took inputs from ``next(timeout:)``
  /// and found only some of them its own, such as the handshake's answer: it hands the
  /// rest back for whoever reads next. ``DriverInput/ended`` is not handed back: the
  /// driver says it again on its own once the input ended.
  mutating func handBack(_ inputs: [Input]) {
    var kept: [Input] = []
    kept.reserveCapacity(inputs.count + inHand.count)
    for input in inputs {
      if case .ended = input {
        continue
      }
      kept.append(input)
    }
    inHand = kept + inHand
  }

  /// Gives the terminal up, as it is: restored once the session found no Tern, since the
  /// driver gave it back then; not restored otherwise, and then the terminal's own end
  /// restores it. The session and what was in hand are dropped.
  consuming func takeTerminal() -> T {
    terminal
  }

  /// Ends a handshake that threw: restores the terminal, with the resets of the modes it
  /// was told of, unless the driver did already, and drops it with the session. A
  /// restore that fails is not reported, so that the error the handshake threw is the
  /// one its owner sees.
  consuming func restoreAndDrop() {
    if !isRestored {
      try? terminal.restore()
    }
  }

  /// Gives the terminal up after a handshake that ended without an answer: reads what it
  /// still sends for 50 ms, unless its input ended, and drops it, so the answers the
  /// handshake asked for never reach the shell, then restores it and gives it back.
  consuming func abandon() async throws(TerminalError) -> T {
    if !inputEnded {
      await Self.drain(&terminal, recorder: &recorder)
    }
    try terminal.restore()
    return terminal
  }

  /// Ends the session: writes what the session's close gives, going on past a write the
  /// terminal refuses, then the resets of the modes it turned on; reads what still
  /// arrives for 50 ms, so late replies never reach the shell, and records it; and gives
  /// the terminal back. Throws the first error once every step ran.
  consuming func close() async throws(TerminalError) {
    var first: TerminalError?
    let response = value.close()
    for write in response.writes {
      recorder?.sent(write)
      do {
        try await terminal.write(write.bytes)
      } catch {
        first = first ?? error
      }
    }
    guard !isRestored else {
      if let first {
        throw first
      }
      return
    }
    if modesAreOn, !modes.resets.isEmpty {
      do {
        try await terminal.write(modes.resets)
      } catch {
        first = first ?? error
      }
    }
    terminal.noteModes([])
    if !inputEnded {
      await Self.drain(&terminal, recorder: &recorder)
    }
    do {
      try terminal.restore()
    } catch {
      first = first ?? error
    }
    if let first {
      throw first
    }
  }

  // MARK: Time

  /// Fires every instant that has passed, earliest first.
  private mutating func fireInstants() async throws(TerminalError) {
    let now = terminal.now
    while true {
      var earliest: (instant: T.Instant, reason: ProgramSessionWait.Reason?)?
      if let hold, hold <= now {
        earliest = (hold, nil)
      }
      for (reason, instant) in waits where instant <= now {
        if earliest.map({ instant < $0.instant }) ?? true {
          earliest = (instant, reason)
        }
      }
      guard let earliest else {
        return
      }
      if let reason = earliest.reason {
        waits[reason] = nil
        try await apply(value.timeOut(reason))
      } else {
        let response = value.timeOut(.undecidedInput)
        defer {
          // The flush decides all the key decoder holds, so a hold the response armed
          // has nothing left to decide.
          inHand += keys.flush().map(Input.init)
          hold = nil
        }
        try await apply(response)
      }
    }
  }

  /// The nearest of the waits, the hold and `deadline`.
  private func nearestInstant(before deadline: T.Instant?) -> T.Instant? {
    var nearest = deadline
    for instant in waits.values + [hold].compactMap(\.self) {
      nearest = nearest.map { min($0, instant) } ?? instant
    }
    return nearest
  }

  /// What is in hand, and then the end of the input once it ended.
  private mutating func takeInHand() -> [Input] {
    var taken = inHand
    inHand = []
    if inputEnded {
      taken.append(.ended)
    }
    return taken
  }

  // MARK: Reading and writing

  /// Reads once, on the caller's isolation, waking the terminal if the task is cancelled
  /// meanwhile.
  private mutating func read(
    timeout: Duration?, isolation: isolated (any Actor)? = #isolation
  ) async -> Result<TerminalRead, TerminalError> {
    let waker = terminal.waker
    return await withTaskCancellationHandler {
      // Swift 6.3 runs the operation off the caller's actor unless it captures the
      // isolation, and the terminal's read belongs on the caller's actor.
      _ = isolation
      do throws(TerminalError) {
        return .success(try await terminal.read(timeout: timeout))
      } catch {
        return .failure(error)
      }
    } onCancel: {
      waker?.wake()
    }
  }

  /// Hands the session bytes the terminal sent, and sets the hold if they leave anything
  /// undecided.
  private mutating func received(_ bytes: [UInt8]) async throws(TerminalError) {
    let arrived = terminal.now
    lastRead = arrived
    recorder?.received(bytes)
    let response = value.read(bytes.span)
    let undecided = response.waits.contains { $0.reason == .undecidedInput }
    defer {
      hold =
        undecided || keys.hasPending
        ? arrived.advanced(by: ProgramSession.undecidedInputDelay) : nil
    }
    try await apply(response)
  }

  /// Writes a response, keeps its inputs and waits, and plays the terminal's part for the
  /// phase the session is in; throws the first error.
  private mutating func apply(_ response: Value.Response) async throws(TerminalError) {
    var refusal: TerminalError?
    var inputs = response.inputs
    var named = response.waits
    for write in response.writes {
      recorder?.sent(write)
      do {
        try await terminal.write(write.bytes)
      } catch {
        refusal = error
        let undone = value.writeRefused(write.id)
        inputs += undone.inputs
        named += undone.waits
        break
      }
    }
    for input in inputs {
      if case .bytes(let bytes)? = Value.Response.programInput(input) {
        inHand += keys.feed(bytes).map(Input.init)
      } else {
        inHand.append(.session(input))
      }
    }
    let now = terminal.now
    if keys.hasPending, hold == nil {
      hold = (lastRead ?? now).advanced(by: ProgramSession.undecidedInputDelay)
    }
    for wait in named where wait.reason != .undecidedInput {
      waits[wait.reason] = now.advanced(by: wait.duration)
    }
    do {
      try await settlePhase()
    } catch {
      refusal = refusal ?? error
    }
    if let refusal {
      throw refusal
    }
  }

  /// Turns the modes on once the session speaks to Tern, and gives the terminal back
  /// once it does not.
  private mutating func settlePhase() async throws(TerminalError) {
    switch value.phase {
    case .answered, .assumed:
      guard !modesAreOn else {
        return
      }
      modesAreOn = true
      terminal.noteModes(modes)
      var enabling: [UInt8] = []
      if modes.contains(.bracketedPaste) {
        enabling += [0x1B, 0x5B, 0x3F, 0x32, 0x30, 0x30, 0x34, 0x68]
      }
      if modes.contains(.kittyKeyboard) {
        enabling += [0x1B, 0x5B, 0x3E, 0x31, 0x75]
      }
      if !enabling.isEmpty {
        try await terminal.write(enabling)
      }
    case .notTern:
      guard !isRestored else {
        return
      }
      isRestored = true
      try terminal.restore()
    case .unstarted, .waiting:
      break
    }
  }
}
