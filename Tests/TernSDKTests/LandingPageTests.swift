import CustomDump
import TernSDK
import Testing

/// The program the documentation's landing page shows (`TernSDK.docc/TernSDK.md`, which
/// the README repeats), so that its sample cannot stop building or change what it prints
/// unnoticed.
@Suite struct LandingPageTests {
  /// The landing page shows the call to `show` below as a program's whole body, after
  /// `import TernSDK`; keep the two identical. A local `show`, which takes the same
  /// `some Element<Never>` as the public one, keeps the plain text the public one writes
  /// where Tern is not, at 80 columns.
  @Test
  func `the landing page's card prints its head and aligned pairs where Tern is not`()
    async throws
  {
    var written = ""
    func show(_ element: some Element<Never>) async throws {
      written = plain(element, columns: 80)
    }

    try await show(
      Card("Deploy") {
        KV([KVItem("service", "api"), KVItem("region", "eu-west-1")])
      }
      .status(.done))

    expectNoDifference(written, "Deploy (done)\n  service  api\n  region   eu-west-1\n")
  }
}

/// The landing page's program as it is written there, with the public `show`, which
/// would write to the test run's own output: it builds, and nothing runs it.
private func landingPageProgram() async throws {
  try await TernSDK.show(
    Card("Deploy") {
      KV([KVItem("service", "api"), KVItem("region", "eu-west-1")])
    }
    .status(.done))
}
