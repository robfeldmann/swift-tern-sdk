import CustomDump
import TernCore
import TernWire
import Testing

/// The halves of the Rust SDK's session tests that no other suite of ``ProgramSession``
/// asserts; the rest are named in `Tests/ledger.tsv`.
struct ProgramSessionRustPortTests {
  private static let da1 = Array("\u{1B}[?62;52;c".utf8)

  @Test
  func `the handshake reads the reply and gives its capabilities`() throws {
    var session = ProgramSession(
      ProgramSession.Configuration(
        hello: HelloQuery(versions: [1], app: "demo"), probe: .withDeviceAttributes,
        start: .afterReply(timeout: ProgramSession.helloTimeout)))
    let started = session.start()
    // The query, then DA1, and nothing else: enabling the modes is the tty's.
    #expect(
      String(validating: started.bytes, as: UTF8.self)
        == #"\#u{1B}_tsp;q;{"app":"demo","q":"hello","v":[1]}\#u{1B}\\#u{1B}[c"#)
    expectNoDifference(
      started.waits,
      [ProgramSessionWait(reason: .helloReply, duration: ProgramSession.helloTimeout)])
    let reply = Array(
      (#"\#u{1B}_tsp;r;{"r":"hello","v":1,"term":"tern","kinds":["col","text","el"],"#
        + #""features":["flow","styles"],"apc":65536,"credits":3,"cols":100,"#
        + #""dark":false,"reduceMotion":false}\#u{1B}\"#).utf8)
    let response = session.read(reply + Self.da1)
    #expect(session.phase == .answered)
    let current = session.capabilities
    let capabilities = try #require(current)
    #expect(capabilities.credits == 3)
    #expect(capabilities.columns == 100)
    #expect(capabilities.features.contains(.flow))
    #expect(response.inputs.first == .handshake(.answered))
    #expect(response.writes.isEmpty)
  }
}
