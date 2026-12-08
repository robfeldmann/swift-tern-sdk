#if !(os(macOS) || os(Linux) || os(Windows))
  import TernWire
  import Testing

  @testable import TernSDK

  /// `ask` on a system where a program is not started in a terminal, which the iOS
  /// Simulator runs: the tests of the other systems script a terminal, and this one has
  /// none to script.
  @Suite struct AskOffDesktopTests {
    /// There is no terminal to start a program in, so `ask` answers `unsupported` and a
    /// caller asks another way.
    @Test func `ask returns unsupported where there is no terminal`() async throws {
      let form = Page<Never>(
        main: TernSDK.form {
          button { "OK" }.gestures(click: "submit")
        })
      let answer = try await ask(form)
      #expect(answer == .unsupported)
    }
  }
#endif
