import TernCore

/// The driver of a ``Session``, behind a type that hides its terminal's and its clock's.
///
/// This class is the box of a session with no driver left, one that was closed: it reads
/// the input's end, refuses every call with ``SessionError/closed`` and closes again
/// doing nothing. ``TerminalDriverBox`` holds a driver and answers as it does until it is
/// closed. Each call takes the driver out for its length and puts it back, so a call that
/// overlaps another finds no driver instead of overlapping its access; ``Session`` gives
/// the calls turns, so none does.
class SessionDriverBox<Action> {
  /// What wakes a read the driver waits in, from the caller's turn while the driver is
  /// out; nil when nothing can.
  let waker: (any TerminalWaker)?

  /// A box whose driver, if any, `waker` wakes.
  init(waker: (any TerminalWaker)?) {
    self.waker = waker
  }

  /// Reads until there is something to hand on, as
  /// ``TerminalDriver/next(timeout:)`` with no timeout does.
  func next() async throws(TerminalError) -> [DriverInput<PageSessionInput<Action>>] {
    [.ended]
  }

  /// Tells the session what `body` does to it, and writes what it gives back.
  ///
  /// - Throws: ``SessionError/session(_:)`` with what `body` throws, and nothing is
  ///   written; ``SessionError/terminal(_:)`` when a write fails, as
  ///   ``TerminalDriver/write(_:)`` says.
  func update<Result>(
    _ body: (inout PageSession<Action>) throws(ProgramSessionError) -> (
      Result, PageSessionResponse<Action>
    )
  ) async throws(SessionError) -> Result {
    throw .closed
  }

  /// What `body` gives of the session, which it may change; nothing is written.
  ///
  /// - Throws: ``SessionError/closed`` once the session is closed.
  func withValue<Result>(
    _ body: (inout PageSession<Action>) -> Result
  ) throws(SessionError) -> Result {
    throw .closed
  }

  /// Ends the session and gives the terminal back, as ``TerminalDriver/close()`` does.
  func close() async throws(TerminalError) {}
}

/// The box of a session driven over a terminal of type `T` on a clock of type `C`.
final class TerminalDriverBox<
  Action, T: Terminal & ~Copyable, C: Clock<Duration>
>: SessionDriverBox<Action> {
  /// The driver, nil while a call has it out and once the session is closed.
  private var driver: TerminalDriver<PageSession<Action>, T, C>?

  /// The box of `driver`.
  init(_ driver: consuming TerminalDriver<PageSession<Action>, T, C>) {
    let waker = driver.waker
    self.driver = .some(driver)
    super.init(waker: waker)
  }

  override func next() async throws(TerminalError)
    -> [DriverInput<PageSessionInput<Action>>]
  {
    guard var driver = driver.take() else {
      return try await super.next()
    }
    let inputs: [DriverInput<PageSessionInput<Action>>]
    do {
      inputs = try await driver.next(timeout: nil)
    } catch {
      self.driver = consume driver
      throw error
    }
    self.driver = consume driver
    return inputs
  }

  override func update<Result>(
    _ body: (inout PageSession<Action>) throws(ProgramSessionError) -> (
      Result, PageSessionResponse<Action>
    )
  ) async throws(SessionError) -> Result {
    guard var driver = driver.take() else {
      return try await super.update(body)
    }
    let result: Result
    let response: PageSessionResponse<Action>
    do {
      (result, response) = try body(&driver.value)
    } catch {
      self.driver = consume driver
      throw .session(error)
    }
    do {
      try await driver.write(response)
    } catch {
      self.driver = consume driver
      throw .terminal(error)
    }
    self.driver = consume driver
    return result
  }

  override func withValue<Result>(
    _ body: (inout PageSession<Action>) -> Result
  ) throws(SessionError) -> Result {
    guard var driver = driver.take() else {
      return try super.withValue(body)
    }
    let result = body(&driver.value)
    self.driver = consume driver
    return result
  }

  override func close() async throws(TerminalError) {
    guard let driver = driver.take() else {
      return
    }
    try await driver.close()
  }
}
