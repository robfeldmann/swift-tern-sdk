public import TernCore

/// A program's session with a terminal whose surfaces draw pages: a ``PageSession`` driven
/// over the terminal, which writes what each call gives back, reads what the terminal
/// sends and keeps the session's waits on a clock.
///
/// Iterating it is the read loop: `for try await input in session` gives each event a
/// page's handler took as the program's action (``SessionInput/action(_:from:)``), each
/// key and clipboard packet, and every other input the session gives. The loop ends,
/// giving nil, when the terminal's input ends or the task iterating it is cancelled.
///
/// The session belongs to one owner and runs on its isolation, the actor (or none) that
/// calls it: nothing hops, and it is not `Sendable`. A call such as ``render(_:on:)`` made
/// while the loop waits for input wakes the read, when the terminal can wake one, and
/// takes its turn; the loop then goes on waiting. Calls take turns in the order they
/// were made, each writing all it gives before the next starts.
public final class Session<Action>: AsyncSequence {
  /// What the read loop gives.
  public typealias Element = SessionInput<Action>
  /// What the read loop throws: a write of the session's own that failed.
  public typealias Failure = TerminalError

  /// The read loop over a ``Session``.
  public struct AsyncIterator: AsyncIteratorProtocol {
    /// The session read.
    private let session: Session

    /// The read loop of `session`.
    fileprivate init(session: Session) {
      self.session = session
    }

    /// The next thing the terminal said, nil once the input ended, the session was
    /// closed or the task is cancelled.
    ///
    /// - Throws: a write the session makes of its own while it reads (an answer, a
    ///   frame an acknowledgement released, the modes once the handshake answers) that
    ///   failed.
    public mutating func next(
      isolation actor: isolated (any Actor)?
    ) async throws(TerminalError) -> SessionInput<Action>? {
      try await session.next()
    }
  }

  /// The driver.
  private let box: SessionDriverBox<Action>
  /// What the latest read gave and the loop has not handed on yet.
  private var inHand: [SessionInput<Action>] = []
  /// Whether the input ended, or the session was closed.
  private var inputEnded = false
  /// Whether a call or a read has its turn.
  private var hasTurn = false
  /// Whether the turn is a read's, from the moment it is handed the turn.
  private var readHasTurn = false
  /// Whether the read with the turn is waiting in the driver, where the waker reaches it.
  private var isReading = false
  /// Whether a call waits behind the read with the turn, which then gives it up.
  private var callWaits = false
  /// The calls and reads waiting for their turns, in order, each marked as a read or not.
  private var turns: [(turn: CheckedContinuation<Void, Never>, isRead: Bool)] = []

  /// The session `driver` drives, started.
  init<T: Terminal & ~Copyable, C: Clock<Duration>>(
    driver: consuming TerminalDriver<PageSession<Action>, T, C>
  ) {
    box = TerminalDriverBox(driver)
  }

  /// The read loop.
  public func makeAsyncIterator() -> AsyncIterator {
    AsyncIterator(session: self)
  }

  // MARK: Calls

  /// Opens a surface, as ``PageSession/openSurface(_:)`` does, and writes its `o`.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what ``PageSession/openSurface(_:)``
  ///   throws, and nothing is written; ``SessionError/terminal(_:)`` when a write
  ///   fails; ``SessionError/closed`` once the session is closed.
  public func open(
    _ options: ProgramSession.SurfaceOptions = ProgramSession.SurfaceOptions()
  ) async throws(SessionError) -> ProgramSession.SurfaceID {
    try await update { session throws(ProgramSessionError) in
      try session.openSurface(options)
    }
  }

  /// Renders `page` on `surface`, as ``PageSession/render(_:on:)`` does, and writes
  /// the frame: from here the events on the surface come back as this page's actions.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what ``PageSession/render(_:on:)``
  ///   throws, and nothing is written; ``SessionError/terminal(_:)`` when a write
  ///   fails; ``SessionError/closed`` once the session is closed.
  public func render(
    _ page: Page<Action>, on surface: ProgramSession.SurfaceID
  ) async throws(SessionError) {
    try await update { session throws(ProgramSessionError) in
      ((), try session.render(page, on: surface))
    }
  }

  /// Closes `surface` with its own ``TernCore/ProgramSession/SurfaceOptions/keep``, as
  /// ``PageSession/closeSurface(_:)`` does, and writes its `x`.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what ``PageSession/closeSurface(_:)``
  ///   throws, and nothing is written; ``SessionError/terminal(_:)`` when a write
  ///   fails; ``SessionError/closed`` once the session is closed.
  public func closeSurface(_ surface: ProgramSession.SurfaceID) async throws(SessionError)
  {
    try await update { session throws(ProgramSessionError) in
      ((), try session.closeSurface(surface))
    }
  }

  /// Closes `surface`, keeping its `main` region or not as `keep` says, as
  /// ``PageSession/closeSurface(_:keep:)`` does, and writes its `x`.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what
  ///   ``PageSession/closeSurface(_:keep:)`` throws, and nothing is written;
  ///   ``SessionError/terminal(_:)`` when a write fails; ``SessionError/closed`` once
  ///   the session is closed.
  public func closeSurface(
    _ surface: ProgramSession.SurfaceID, keep: Bool
  ) async throws(SessionError) {
    try await update { session throws(ProgramSessionError) in
      ((), try session.closeSurface(surface, keep: keep))
    }
  }

  /// Ends the session: writes what closes its surfaces, turns the terminal's modes off,
  /// reads what still arrives for a moment and gives the terminal back. The read loop
  /// then ends, and every later call is refused with ``SessionError/closed``; a second
  /// close does nothing.
  ///
  /// - Throws: the first error of a write or of giving the terminal back, once every
  ///   step ran.
  public func close() async throws(TerminalError) {
    await takeTurn(isRead: false)
    defer {
      passTurn()
    }
    inHand = []
    inputEnded = true
    try await box.close()
  }

  // MARK: Turns

  /// Takes a turn and tells the session what `body` does to it.
  private func update<Result>(
    _ body: (inout PageSession<Action>) throws(ProgramSessionError) -> (
      Result, PageSessionResponse<Action>
    )
  ) async throws(SessionError) -> Result {
    await takeTurn(isRead: false)
    defer {
      passTurn()
    }
    return try await box.update(body)
  }

  /// What the read loop gives next.
  private func next() async throws(TerminalError) -> SessionInput<Action>? {
    while true {
      if Task.isCancelled {
        return nil
      }
      if !inHand.isEmpty {
        return inHand.removeFirst()
      }
      if inputEnded {
        return nil
      }
      await takeTurn(isRead: true)
      if callWaits {
        passTurn()
        continue
      }
      isReading = true
      let inputs: [DriverInput<PageSessionInput<Action>>]
      do {
        inputs = try await box.next()
      } catch {
        isReading = false
        passTurn()
        throw error
      }
      isReading = false
      passTurn()
      for input in inputs {
        if let input = SessionInput(input) {
          inHand.append(input)
        } else {
          inputEnded = true
        }
      }
    }
  }

  /// Waits for the turns before this one. A call behind a read that has its turn wakes
  /// it, or, when the read has not reached the driver yet, has it give the turn up.
  private func takeTurn(isRead: Bool) async {
    guard hasTurn else {
      hasTurn = true
      readHasTurn = isRead
      return
    }
    if !isRead, readHasTurn, !callWaits {
      callWaits = true
      if isReading {
        box.waker?.wake()
      }
    }
    await withCheckedContinuation { turns.append((turn: $0, isRead: isRead)) }
  }

  /// Hands the turn to the first waiting for it.
  private func passTurn() {
    if readHasTurn {
      readHasTurn = false
      callWaits = false
    }
    guard !turns.isEmpty else {
      hasTurn = false
      return
    }
    let next = turns.removeFirst()
    readHasTurn = next.isRead
    if next.isRead, turns.contains(where: { !$0.isRead }) {
      callWaits = true
    }
    next.turn.resume()
  }
}

/// Why a ``Session`` refused a call.
public enum SessionError: Error, Equatable {
  /// The session was closed.
  case closed
  /// The session refused the call, as ``TernCore/ProgramSession`` says; nothing was
  /// written.
  case session(ProgramSessionError)
  /// A write to the terminal failed: the session takes it back, as
  /// ``TernCore/ProgramSession/writeRefused(_:)`` says, and the call can be made again.
  case terminal(TerminalError)
}
