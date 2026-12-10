public import TernCore

// NB: Deprecated in 0.6.0:

extension Session {
  /// Starts a session over `terminal`, as ``connect(_:terminal:)`` does, and ignores
  /// `clock`.
  ///
  /// A session reads no clock of its own: it keeps its waits on the terminal's
  /// ``Terminal/now``, so `clock` is not used, and a wait runs out by the time
  /// `terminal` tells, whatever `clock` says. A program that passed a clock to move a
  /// scripted terminal's time moves the clock that terminal holds instead.
  ///
  /// - Parameters:
  ///   - configuration: What ``connect(_:terminal:)`` takes.
  ///   - terminal: What ``connect(_:terminal:)`` takes.
  ///   - clock: Not used.
  /// - Returns: What ``connect(_:terminal:)`` returns.
  /// - Throws: What ``connect(_:terminal:)`` throws.
  @available(
    *, deprecated,
    message: "Use 'connect(_:terminal:)'; 'clock' is ignored (see MIGRATING.md, 0.6.0)"
  )
  public static func connect<T: Terminal & ~Copyable, C: Clock<Duration>>(
    _ configuration: SessionConfiguration, terminal: consuming T, clock: C
  ) async throws(TerminalError) -> Session<Action>? {
    try await connect(configuration, terminal: terminal)
  }
}
