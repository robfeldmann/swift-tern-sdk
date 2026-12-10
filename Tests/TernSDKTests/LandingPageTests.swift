#if os(macOS) || os(Linux) || os(Windows)
  import Clocks
  import CustomDump
  import TernSDKTesting
  import TernWire
  import Testing

  @testable import TernSDK
#else
  import TernSDK
#endif

/// The program the documentation's landing page shows (`TernSDK.docc/TernSDK.md`), and the
/// README repeats, as a program's whole body after `import TernSDK`; keep the two
/// identical. It builds with the public `show`, and nothing runs it, since it would write
/// to the test run's own output; `LandingPageTests` runs the same call on `show`'s plain
/// path.
private func landingPageProgram() async throws {
  try await show(
    Card("Deploy") {
      KV([KVItem("service", "api"), KVItem("region", "eu-west-1")])
    }
    .status(.done))
}

#if os(macOS) || os(Linux) || os(Windows)
  /// The landing page's program on the path `show` takes where the terminal is not Tern,
  /// so that what the page says it prints cannot change unnoticed.
  @Suite(.timeLimit(.minutes(1)))
  struct LandingPageTests {
    /// The landing page's call, through the code the public `show` of an element with no
    /// actions runs, given `TERN_TSP=0` and the output it writes to.
    @Test
    func `the landing page's card prints its head and aligned pairs where Tern is not`()
      async throws
    {
      var written = ""
      try await show(
        Card("Deploy") {
          KV([KVItem("service", "api"), KVItem("region", "eu-west-1")])
        }
        .status(.done),
        stylesheet: nil, fallback: nil,
        configuration: SessionConfiguration(
          hello: HelloQuery(versions: [1], app: "landing")),
        environment: ["TERN_TSP": "0"], isTerminal: { true }, tmux: { _ in nil },
        terminal: { () throws(TerminalError) -> ScriptedTerminal in ScriptedTerminal() },
        clock: TestClock(), columns: { nil }, output: { written += $0 })

      expectNoDifference(written, "Deploy (done)\n  service  api\n  region   eu-west-1\n")
    }
  }
#endif
