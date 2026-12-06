package import TernCore

extension PageSession: TerminalSessionValue {
  /// The phase of the session under the pages.
  package var phase: ProgramSession.Phase {
    program.phase
  }
}

extension PageSessionResponse: TerminalSessionResponse {
  /// The program's session's own input `input` is, nil for an event a handler took.
  package static func programInput(
    _ input: PageSessionInput<Action>
  ) -> ProgramSessionInput? {
    guard case .input(let input) = input else {
      return nil
    }
    return input
  }
}
