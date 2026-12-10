public import TernCore
public import TernWire

/// A program's session with a terminal whose surfaces draw pages: a ``PageSession`` driven
/// over the terminal, which writes what each call gives back, reads what the terminal
/// sends and keeps the session's waits on the terminal's time.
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
  /// What the latest read gave and the loop has not handed on yet, each with the closure
  /// a handler runs for it, called as the loop hands it on.
  private var inHand: [(input: SessionInput<Action>, run: (() -> Void)?)] = []
  /// Whether the input ended, or the session was closed.
  private var inputEnded = false
  /// The surfaces marked stale since the last turn of a call, in the order they were
  /// marked; the next call's turn marks them in the session before its own change.
  private var pendingMarks: [SurfaceID] = []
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
  init<T: Terminal & ~Copyable>(
    driver: consuming TerminalDriver<PageSession<Action>, T>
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
  public func openSurface(
    _ options: SurfaceOptions = SurfaceOptions()
  ) async throws(SessionError) -> SurfaceID {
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
    _ page: Page<Action>, on surface: SurfaceID
  ) async throws(SessionError) {
    try await update { session throws(ProgramSessionError) in
      ((), try session.render(page, on: surface))
    }
  }

  /// Closes `surface` with its own ``/TernCore/ProgramSession/SurfaceOptions/keep``, as
  /// ``PageSession/closeSurface(_:)`` does, and writes its `x`.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what ``PageSession/closeSurface(_:)``
  ///   throws, and nothing is written; ``SessionError/terminal(_:)`` when a write
  ///   fails; ``SessionError/closed`` once the session is closed.
  public func closeSurface(_ surface: SurfaceID) async throws(SessionError) {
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
    _ surface: SurfaceID, keep: Bool
  ) async throws(SessionError) {
    try await update { session throws(ProgramSessionError) in
      ((), try session.closeSurface(surface, keep: keep))
    }
  }

  /// Sends `operations` on `surface` as they are, after the view's own, in the next
  /// frame, as ``PageSession/send(_:on:)`` does: at once with credit, or once an `ack`
  /// returns it.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what ``PageSession/send(_:on:)``
  ///   throws, and nothing is written; ``SessionError/terminal(_:)`` when a write
  ///   fails; ``SessionError/closed`` once the session is closed.
  public func send(
    _ operations: [FrameOperation], on surface: SurfaceID
  ) async throws(SessionError) {
    try await update { session throws(ProgramSessionError) in
      ((), try session.send(operations, on: surface))
    }
  }

  /// Moves the focus of `surface` to `node`, or clears it when nil, in the next frame,
  /// as ``PageSession/focus(_:on:)`` does.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what ``PageSession/focus(_:on:)``
  ///   throws, and nothing is written; ``SessionError/terminal(_:)`` when a write
  ///   fails; ``SessionError/closed`` once the session is closed.
  public func focus(
    _ node: String?, on surface: SurfaceID
  ) async throws(SessionError) {
    try await update { session throws(ProgramSessionError) in
      ((), try session.focus(node, on: surface))
    }
  }

  /// Scrolls `node` into view at `position`, a `reveal` operation in the next frame, as
  /// ``PageSession/reveal(_:at:on:)`` does.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what ``PageSession/reveal(_:at:on:)``
  ///   throws, and nothing is written; ``SessionError/terminal(_:)`` when a write
  ///   fails; ``SessionError/closed`` once the session is closed.
  public func reveal(
    _ node: String, at position: RevealPosition, on surface: SurfaceID
  ) async throws(SessionError) {
    try await update { session throws(ProgramSessionError) in
      ((), try session.reveal(node, at: position, on: surface))
    }
  }

  /// Scrolls `node` by `amount`, a `scroll` operation in the next frame, as
  /// ``PageSession/scroll(_:by:on:)`` does.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what ``PageSession/scroll(_:by:on:)``
  ///   throws, and nothing is written; ``SessionError/terminal(_:)`` when a write
  ///   fails; ``SessionError/closed`` once the session is closed.
  public func scroll(
    _ node: String, by amount: ScrollAmount, on surface: SurfaceID
  ) async throws(SessionError) {
    try await update { session throws(ProgramSessionError) in
      ((), try session.scroll(node, by: amount, on: surface))
    }
  }

  /// Settles `node`, which will not change again, a `settle` operation in the next
  /// frame, as ``PageSession/settle(_:on:)`` does.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what ``PageSession/settle(_:on:)``
  ///   throws, and nothing is written; ``SessionError/terminal(_:)`` when a write
  ///   fails; ``SessionError/closed`` once the session is closed.
  public func settle(
    _ node: String, on surface: SurfaceID
  ) async throws(SessionError) {
    try await update { session throws(ProgramSessionError) in
      ((), try session.settle(node, on: surface))
    }
  }

  /// Asks the terminal to stop drawing `surface` until ``resume(on:)``, a `suspend`
  /// operation in the next frame, as ``PageSession/suspend(on:)`` does.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what ``PageSession/suspend(on:)``
  ///   throws, and nothing is written; ``SessionError/terminal(_:)`` when a write
  ///   fails; ``SessionError/closed`` once the session is closed.
  public func suspend(on surface: SurfaceID) async throws(SessionError) {
    try await update { session throws(ProgramSessionError) in
      ((), try session.suspend(on: surface))
    }
  }

  /// Asks the terminal to draw `surface` again, a `resume` operation in the next frame,
  /// as ``PageSession/resume(on:)`` does.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what ``PageSession/resume(on:)``
  ///   throws, and nothing is written; ``SessionError/terminal(_:)`` when a write
  ///   fails; ``SessionError/closed`` once the session is closed.
  public func resume(on surface: SurfaceID) async throws(SessionError) {
    try await update { session throws(ProgramSessionError) in
      ((), try session.resume(on: surface))
    }
  }

  /// Sets the stylesheet `name` of `surface` to `css`, or removes it when `css` is nil,
  /// and writes its `s` at once, credit or not, as
  /// ``PageSession/setStylesheet(_:to:on:)`` does.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what
  ///   ``PageSession/setStylesheet(_:to:on:)`` throws, and nothing is written;
  ///   ``SessionError/terminal(_:)`` when a write fails; ``SessionError/closed`` once
  ///   the session is closed.
  public func setStylesheet(
    _ name: String, to css: String?, on surface: SurfaceID
  ) async throws(SessionError) {
    try await update { session throws(ProgramSessionError) in
      ((), try session.setStylesheet(name, to: css, on: surface))
    }
  }

  /// Offers `blob` and writes its `b`, unless this session sent the same bytes before,
  /// as ``PageSession/offer(_:)`` does.
  ///
  /// - Returns: the blob's id, the lowercase hex SHA-256 of its bytes that `image`
  ///   nodes name.
  /// - Throws: ``SessionError/session(_:)`` with what ``PageSession/offer(_:)``
  ///   throws, and nothing is written; ``SessionError/terminal(_:)`` when a write
  ///   fails, and the bytes go out again when they are offered again;
  ///   ``SessionError/closed`` once the session is closed.
  public func offer(_ blob: Blob) async throws(SessionError) -> String {
    try await update { session throws(ProgramSessionError) in
      let (id, response) = try session.offer(blob)
      return (id, response)
    }
  }

  /// Asks which of `ids` the terminal holds and writes the `blobs` query, as
  /// ``PageSession/askForBlobs(_:)`` does, returning once it is written. The answer
  /// reaches the read loop, as every reply does: ``SessionInput/input(_:)`` with
  /// ``/TernCore/ProgramSessionInput/blobs(_:)``, which holds the ids the terminal
  /// holds, or none as unanswered once the wait for the reply runs out.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what ``PageSession/askForBlobs(_:)``
  ///   throws (``/TernCore/ProgramSessionError/blobsQueryPending`` while an earlier
  ///   query waits), and nothing is written; ``SessionError/terminal(_:)`` when a write
  ///   fails, and the answer reaching the loop is unanswered;
  ///   ``SessionError/closed`` once the session is closed.
  public func askForBlobs(_ ids: [String]) async throws(SessionError) {
    try await update { session throws(ProgramSessionError) in
      ((), try session.askForBlobs(ids))
    }
  }

  /// Marks `surface` as needing a render, because what its page shows changed, as
  /// ``PageSession/markStale(_:)`` does: a surface that is not open by then is not
  /// marked, and one marked already keeps its place. It writes nothing and wakes
  /// nothing: the mark is kept for the next call made after it, which applies it in its
  /// turn before its own change. So a mark made once a ``render(_:on:)`` was called,
  /// while it waits for its turn or writes, outlives that render.
  public func markStale(_ surface: SurfaceID) {
    pendingMarks.append(surface)
  }

  /// The open surfaces marked as needing a render, in the order they were first marked,
  /// and no mark left on them, as ``PageSession/takeStaleSurfaces()`` gives them. It
  /// takes its turn, as a call does, and writes nothing.
  ///
  /// - Throws: ``SessionError/closed`` once the session is closed.
  public func takeStaleSurfaces() async throws(SessionError) -> [SurfaceID] {
    let marks = takeMarks()
    await takeTurn(isRead: false)
    defer {
      passTurn()
    }
    return try box.withValue { session in
      for surface in marks {
        session.markStale(surface)
      }
      return session.takeStaleSurfaces()
    }
  }

  /// Ends the session: writes what closes its surfaces, turns the terminal's modes off,
  /// reads what still arrives for a moment and gives the terminal back. The read loop
  /// then ends, and every later call is refused with ``SessionError/closed``; a second
  /// close does nothing.
  ///
  /// - Throws: ``SessionError/terminal(_:)`` with the first error of a write or of giving
  ///   the terminal back, once every step ran.
  public func close() async throws(SessionError) {
    await takeTurn(isRead: false)
    defer {
      passTurn()
    }
    inHand = []
    inputEnded = true
    do {
      try await box.close()
    } catch {
      throw .terminal(error)
    }
  }

  // MARK: Turns

  /// Takes a turn and tells the session what `body` does to it, after the marks made
  /// before this call.
  private func update<Result>(
    _ body: (inout PageSession<Action>) throws(ProgramSessionError) -> (
      Result, PageSessionResponse<Action>
    )
  ) async throws(SessionError) -> Result {
    // The marks are taken now, not once the turn comes: a mark made while this call
    // waits is newer than its change, so the next call applies it.
    let marks = takeMarks()
    await takeTurn(isRead: false)
    defer {
      passTurn()
    }
    return try await box.update { session throws(ProgramSessionError) in
      for surface in marks {
        session.markStale(surface)
      }
      return try body(&session)
    }
  }

  /// The marks made since the last call began, and none left.
  private func takeMarks() -> [SurfaceID] {
    let marks = pendingMarks
    pendingMarks = []
    return marks
  }

  /// What the read loop gives next.
  private func next() async throws(TerminalError) -> SessionInput<Action>? {
    while true {
      if Task.isCancelled {
        return nil
      }
      if !inHand.isEmpty {
        let (input, run) = inHand.removeFirst()
        run?()
        return input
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
        guard let sessionInput = SessionInput(input) else {
          inputEnded = true
          continue
        }
        if case .session(.closure(let body, _)) = input {
          inHand.append((sessionInput, body))
        } else {
          inHand.append((sessionInput, nil))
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
  /// The session refused the call, as ``/TernCore/ProgramSession`` says; nothing was
  /// written.
  case session(ProgramSessionError)
  /// The terminal failed. A write failed: the session takes it back, as
  /// ``/TernCore/ProgramSession/writeRefused(_:)`` says, and the call can be made again.
  /// Or ``Session/close()`` could not write what ends the session or give the terminal
  /// back, and the session is closed all the same.
  case terminal(TerminalError)
}
