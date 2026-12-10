import TernCore
public import TernWire

/// What ``ask(_:submit:font:stylesheet:update:)`` got.
public enum Answer<Action> {
  /// The user pressed Escape, Control-C or Control-D, or the terminal closed the form
  /// (a `gone` event for its surface), before a submit came. The end of the terminal's
  /// input counts as a cancel too: its stream closed, a read of it failed, or the task
  /// was cancelled, as the TypeScript and Python SDKs have it, where the Rust SDK
  /// throws `InputClosed`.
  case cancelled
  /// The user submitted the form: the `action` event that submitted it, with the node
  /// that sent it (`id`, the button), its act and the form's named controls as the user
  /// left them (`values`), and the action the page's handler of that event made of it,
  /// nil when no handler takes it.
  case submitted(ActionEvent, action: Action?)
  /// There is no Tern to ask in: ask another way, on standard input for one.
  case unsupported
}

extension Answer: Equatable where Action: Equatable {}

/// Asks one question: shows `page`, a form, and returns what the user submitted.
///
/// The form goes in a `flow` surface that stays in the scrollback once answered, with
/// `stylesheet` as its sheet `main` when given and `font` as its base face (the
/// terminal's monospaced face when nil; ``/TernWire/SurfaceFont/sans`` suits a form).
/// While it waits, each action the page's handlers make of an event goes to `update`,
/// and a page `update` returns is drawn in place of the last; the answer is returned
/// once `update` has run for the event that submits and its page is drawn.
///
/// A closure handler on the form runs, but nothing is drawn after it: `update` is
/// given actions only, so what a closure changes never reaches the form the user sees.
/// To change the form, give its handlers actions and return the new page from `update`.
///
/// <!-- snippet: Tests/TernSDKTests/AskTests.swift#ask -->
/// ```swift
/// let page = Page<Never>(
///   main: form {
///     label {
///       input(type: .checkbox, name: "notify", value: "on")
///       span { "Notify me" }
///     }
///     button { "OK" }.gestures(click: "submit")
///   })
/// let notify: Bool
/// switch try await ask(page) {
/// case .cancelled: return
/// case .submitted(let event, _): notify = event.values["notify"] == "on"
/// case .unsupported: notify = askOnStandardInput("Notify me?")
/// }
/// ```
///
/// It connects as ``Session/connect(_:)`` does, with the executable's name as the
/// program's, and closes the session before it returns, on every path.
///
/// - Returns: ``Answer/submitted(_:action:)`` for the first `action` event on the form
///   whose act is `submit`, compared scalar for scalar; ``Answer/cancelled`` on Escape,
///   Control-C or Control-D, when the terminal closes the form, or when the input ends
///   first, as when a read fails or the task is cancelled; ``Answer/unsupported`` when
///   ``Session/connect(_:)`` finds no Tern, nothing drawn. A task cancelled before it
///   connects gets ``Answer/unsupported`` too; a caller that must tell the two apart
///   checks `Task.isCancelled`.
///
/// On a system where a program is not started in a terminal (any but macOS, Linux and
/// Windows, as iOS and WebAssembly), there is no terminal to connect to: it returns
/// ``Answer/unsupported`` at once, nothing drawn and nothing written.
///
/// - Throws: ``SessionError/terminal(_:)`` when connecting, a write or the close
///   fails, and ``SessionError/session(_:)`` when the session refuses the form, as for
///   two siblings that share an id. The session is closed first, and the first error
///   is the one thrown.
public func ask<Action>(
  _ page: Page<Action>, submit: Act = "submit", font: SurfaceFont? = nil,
  stylesheet: String? = nil, update: (Action) -> Page<Action>? = { _ in nil }
) async throws(SessionError) -> Answer<Action> {
  #if os(macOS) || os(Linux) || os(Windows)
    try await ask(
      page, submit: submit, font: font, stylesheet: stylesheet, update: update,
      configuration: .init(app: executableName),
      environment: processEnvironment, isTerminal: { processHasTerminal }, tmux: runTmux,
      terminal: { () throws(TerminalError) -> Tty in try Tty() },
      modes: defaultConnectionModes)
  #else
    .unsupported
  #endif
}

#if os(macOS) || os(Linux) || os(Windows)
  /// ``ask(_:submit:font:stylesheet:update:)`` over any terminal, connected with
  /// `configuration`, which the tests give a scripted terminal, with `environment`, an
  /// `isTerminal` and a `tmux` that run no process.
  func ask<Action, T: Terminal & ~Copyable>(
    _ page: Page<Action>, submit: Act, font: SurfaceFont?, stylesheet: String?,
    update: (Action) -> Page<Action>?,
    configuration: SessionConfiguration,
    environment: [String: String],
    isTerminal: () -> Bool,
    tmux: @escaping ([String]) -> String?,
    terminal open: () throws(TerminalError) -> T,
    modes: TerminalModes,
    record: (String) throws(TerminalError) -> SessionRecorder = SessionRecorder.init(
      path:)
  ) async throws(SessionError) -> Answer<Action> {
    let connected: Session<Action>?
    do {
      connected = try await Session<Action>.connect(
        configuration, environment: environment, isTerminal: isTerminal, tmux: tmux,
        terminal: open, modes: modes, record: record)
    } catch {
      throw .terminal(error)
    }
    guard let session = connected else {
      return .unsupported
    }
    let answer: Answer<Action>
    do {
      answer = try await session.answer(
        page, submit: submit, font: font, stylesheet: stylesheet, update: update)
    } catch {
      // The form's error is the first, so a close that fails after it is not reported.
      try? await session.close()
      throw error
    }
    try await session.close()
    return answer
  }

  extension Session {
    /// Shows `page` in a `flow` surface and reads until the user answers, as
    /// ``ask(_:submit:font:stylesheet:update:)`` says; the surface is left to the
    /// session's close.
    fileprivate func answer(
      _ page: Page<Action>, submit: Act, font: SurfaceFont?, stylesheet: String?,
      update: (Action) -> Page<Action>?
    ) async throws(SessionError) -> Answer<Action> {
      let surface = try await openSurface(SurfaceOptions(mode: .flow, font: font))
      if let stylesheet {
        try await setStylesheet("main", to: stylesheet, on: surface)
      }
      try await render(page, on: surface)
      /// The `action` event `routed` is when it submits the form.
      func submission(_ routed: RoutedEvent) -> ActionEvent? {
        guard routed.surface == surface, case .action(let event) = routed.event,
          event.act.unicodeScalars.elementsEqual(submit.rawValue.unicodeScalars)
        else {
          return nil
        }
        return event
      }
      var inputs = makeAsyncIterator()
      while true {
        let input: SessionInput<Action>?
        do {
          input = try await inputs.next(isolation: #isolation)
        } catch {
          throw .terminal(error)
        }
        switch input {
        case nil:
          return .cancelled
        case .key(let key)?:
          if key.matches("escape") || key.matches("ctrl+c") || key.matches("ctrl+d") {
            return .cancelled
          }
        case .action(let action, let routed)?:
          if let next = update(action) {
            try await render(next, on: surface)
          }
          if let event = submission(routed) {
            return .submitted(event, action: action)
          }
        case .closureRan(let routed)?, .input(.event(let routed))?:
          if let event = submission(routed) {
            return .submitted(event, action: nil)
          }
        case .input(.surfaceGone(surface))?:
          return .cancelled
        case .clipboard?, .input?:
          continue
        }
      }
    }
  }
#endif
