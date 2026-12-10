#if os(macOS) || os(Linux) || os(Windows)
  import CustomDump
  import TernSDKTesting
  import TernWire
  import Testing

  @testable import TernSDK
#else
  import TernSDK
#endif

/// The program of the documentation's landing page and the README, which every system the
/// tests build for builds here, iOS among them, where no snippet is built; never called.
/// `scripts/check-snippets.py` holds it to `Snippets/landing-page.swift`.
func landingPageProgram() async throws {
  // mirror: Snippets/landing-page.swift#program
  try await show(
    Card("Deploy") {
      KV([KVItem("service", "api"), KVItem("region", "eu-west-1")])
    }
    .status(.done))
  // mirror.end
}

#if os(macOS) || os(Linux) || os(Windows)
  /// The program of the documentation's landing page and the README
  /// (`Snippets/landing-page.swift`, which `swift build` builds) on the path `show` takes
  /// where the terminal is not Tern, so that what the pages say it prints cannot change
  /// unnoticed.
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
        columns: { nil }, output: { written += $0 })

      expectNoDifference(written, "Deploy (done)\n  service  api\n  region   eu-west-1\n")
    }
  }
#endif
