import TernCore

/// Shows `page` as output that stays in the terminal's scrollback, as a command's
/// output does, and returns once it is shown.
///
/// It connects as ``Session/connect(_:)`` does, naming the program by its executable's
/// file name and turning no input mode on. In Tern it opens a `flow` surface that does
/// not listen, sets `stylesheet` as the surface's sheet `main` when one is given, draws
/// `page` in one frame, and ends the session, which closes the surface keeping what it
/// drew. Where there is no Tern, it writes `fallback`, or the page's plain text
/// (``plain(_:columns:)-(Page<Action>,_)``) at the width of the terminal standard
/// output writes to (80 columns when it writes to none), to standard output, with a
/// newline after it unless it ends with one, and flushes it, so the text comes out
/// before anything written later, a child process's output included.
///
/// On a system where a program is not started in a terminal (any but macOS, Linux and
/// Windows, as iOS and WebAssembly), there is no terminal to connect to: it writes the
/// same text at 80 columns to standard output with `print` and throws nothing. It does
/// not flush that text, so what comes out before anything written later holds on
/// macOS, Linux and Windows only.
///
/// - Throws: ``SessionError/session(_:)`` when the session refuses the page, as two
///   siblings that derive one id make it, once the session is ended;
///   ``SessionError/terminal(_:)`` when the terminal cannot be opened or put back, or a
///   write to it fails, as ``Session/connect(_:)`` and ``Session/close()`` say.
public func show<Action>(
  _ page: Page<Action>, stylesheet: String? = nil, fallback: String? = nil
) async throws(SessionError) {
  #if os(macOS) || os(Linux) || os(Windows)
    try await show(
      page, stylesheet: stylesheet, fallback: fallback,
      configuration: .init(app: executableName),
      environment: processEnvironment, isTerminal: { processHasTerminal }, tmux: runTmux,
      terminal: { () throws(TerminalError) -> Tty in try Tty() },
      clock: ContinuousClock(),
      columns: { Tty.columns(of: 1) },
      output: writeStandardOutput)
  #else
    // swiftlint:disable:next no_print
    print(plainOutput(of: page, fallback: fallback, columns: 80), terminator: "")
  #endif
}

/// Shows `element` as the body of a page, as
/// ``show(_:stylesheet:fallback:)-(Page<Action>,_,_)`` shows that page, its `main`
/// region a `col` that holds `element` alone: Tern draws a region's children and not
/// the region's own root, so `element` is the frame's node `main.0` (`main.<key>` when
/// it is given a key with `id(_:)`), with its own kind and props. A page of
/// ``Page/init(main:)`` roots `main` in the element it is given instead, as a region a
/// program names itself does.
///
/// - Throws: what ``show(_:stylesheet:fallback:)-(Page<Action>,_,_)`` throws.
public func show(
  _ element: some Element, stylesheet: String? = nil, fallback: String? = nil
) async throws(SessionError) {
  #if os(macOS) || os(Linux) || os(Windows)
    try await show(
      element, stylesheet: stylesheet, fallback: fallback,
      configuration: .init(app: executableName),
      environment: processEnvironment, isTerminal: { processHasTerminal }, tmux: runTmux,
      terminal: { () throws(TerminalError) -> Tty in try Tty() },
      clock: ContinuousClock(), columns: { Tty.columns(of: 1) },
      output: writeStandardOutput)
  #else
    try await show(
      Page(main: element.rootedInColumn), stylesheet: stylesheet, fallback: fallback)
  #endif
}

/// Shows `element`, which has no actions, as the body of a page held by a `col`, as
/// the overload for any element shows it: a kind whose `Action` nothing else names, as
/// `Badge("deployed")`, is shown without spelling out `Never`.
///
/// - Throws: what ``show(_:stylesheet:fallback:)-(Page<Action>,_,_)`` throws.
public func show(
  _ element: some Element<Never>, stylesheet: String? = nil, fallback: String? = nil
) async throws(SessionError) {
  #if os(macOS) || os(Linux) || os(Windows)
    try await show(
      element, stylesheet: stylesheet, fallback: fallback,
      configuration: .init(app: executableName),
      environment: processEnvironment, isTerminal: { processHasTerminal }, tmux: runTmux,
      terminal: { () throws(TerminalError) -> Tty in try Tty() },
      clock: ContinuousClock(), columns: { Tty.columns(of: 1) },
      output: writeStandardOutput)
  #else
    try await show(
      Page(main: element.rootedInColumn), stylesheet: stylesheet, fallback: fallback)
  #endif
}

/// The text ``show(_:stylesheet:fallback:)-(Page<Action>,_,_)`` writes where there is no
/// Tern: `fallback`, or the plain text of `page` at `columns`, with a newline after it
/// unless it ends with one. `columns` is evaluated only when there is no `fallback`.
func plainOutput<Action>(
  of page: Page<Action>, fallback: String?, columns: @autoclosure () -> Int
) -> String {
  var text = fallback ?? plain(page, columns: columns())
  if text.utf8.last != UInt8(ascii: "\n") {
    text += "\n"
  }
  return text
}

#if os(macOS) || os(Linux) || os(Windows)
  /// The public ``show(_:stylesheet:fallback:)-(Element,_,_)`` over any terminal on any
  /// clock, with the parameters of the page's, which the tests give a scripted terminal
  /// and a manual one.
  func show<E: Element, T: Terminal & ~Copyable, C: Clock<Duration>>(
    _ element: E, stylesheet: String?, fallback: String?,
    configuration: SessionConfiguration, environment: [String: String],
    isTerminal: () -> Bool, tmux: @escaping ([String]) -> String?,
    terminal open: () throws(TerminalError) -> T,
    clock: C, columns: () -> Int?, output: (String) -> Void
  ) async throws(SessionError) {
    try await show(
      Page(main: element.rootedInColumn), stylesheet: stylesheet, fallback: fallback,
      configuration: configuration, environment: environment, isTerminal: isTerminal,
      tmux: tmux, terminal: open, clock: clock, columns: columns, output: output)
  }

  /// The public `show` of an element with no actions over any terminal on any clock, with
  /// the parameters of the page's, which the tests give a scripted terminal and a manual
  /// one.
  func show<E: Element<Never>, T: Terminal & ~Copyable, C: Clock<Duration>>(
    _ element: E, stylesheet: String?, fallback: String?,
    configuration: SessionConfiguration, environment: [String: String],
    isTerminal: () -> Bool, tmux: @escaping ([String]) -> String?,
    terminal open: () throws(TerminalError) -> T,
    clock: C, columns: () -> Int?, output: (String) -> Void
  ) async throws(SessionError) {
    try await show(
      Page(main: element.rootedInColumn), stylesheet: stylesheet, fallback: fallback,
      configuration: configuration, environment: environment, isTerminal: isTerminal,
      tmux: tmux, terminal: open, clock: clock, columns: columns, output: output)
  }

  /// ``show(_:stylesheet:fallback:)-(Page<Action>,_,_)`` over any terminal on any clock,
  /// which the tests give a scripted terminal and a manual one, with `environment`, an
  /// `isTerminal` and a `tmux` that run no process, the width of standard output in
  /// `columns` and its writes in `output`.
  ///
  /// The terminal is read on the caller's isolation, as the session's own reads are.
  func show<Action, T: Terminal & ~Copyable, C: Clock<Duration>>(
    _ page: Page<Action>, stylesheet: String?, fallback: String?,
    configuration: SessionConfiguration, environment: [String: String],
    isTerminal: () -> Bool, tmux: @escaping ([String]) -> String?,
    terminal open: () throws(TerminalError) -> T,
    clock: C, columns: () -> Int?, output: (String) -> Void
  ) async throws(SessionError) {
    let connected: Session<Action>?
    do {
      connected = try await Session<Action>.connect(
        configuration, environment: environment, isTerminal: isTerminal, tmux: tmux,
        terminal: open, clock: clock, modes: [])
    } catch {
      throw .terminal(error)
    }
    guard let session = connected else {
      output(plainOutput(of: page, fallback: fallback, columns: columns() ?? 80))
      return
    }
    do {
      let surface = try await session.openSurface(.init(mode: .flow, listen: false))
      if let stylesheet {
        try await session.setStylesheet("main", to: stylesheet, on: surface)
      }
      try await session.render(page, on: surface)
    } catch {
      // The page's error is the one reported; the session still ends, as the Rust SDK's
      // ends when its value is dropped.
      try? await session.close()
      throw error
    }
    try await session.close()
  }
#endif
