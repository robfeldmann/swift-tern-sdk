#if os(macOS) || os(Linux) || os(Windows)
  import CustomDump
  import TernSDKTesting
  import Testing

  @testable import TernSDK

  /// The two one-call helpers side by side where Tern is turned off: `show` falls back to
  /// text and `ask` has nothing to fall back to.
  @Suite(.timeLimit(.minutes(1)))
  struct HelpersTests {
    @Test
    func `with Tern off show writes the text or its fallback, and ask is unsupported`()
      async throws
    {
      let page = Page<SessionLoop.Action>(main: Text("hello").id("a"))
      let environment = ["TERN_TSP": "0"]

      let text = try await ShowTests.show(
        page, over: ScriptedTerminal(), environment: environment)
      let fallback = try await ShowTests.show(
        page, fallback: "plain", over: ScriptedTerminal(), environment: environment)
      let answer = try await AskTests.asking(
        page, on: ScriptedTerminal(), environment: environment)

      expectNoDifference([text, fallback], ["hello\n", "plain\n"])
      #expect(answer == .unsupported)
    }
  }
#endif
