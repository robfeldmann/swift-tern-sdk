import Foundation
import TernComputeBound
import TernWire
import Testing

@Suite(.timeLimit(.minutes(1)))
struct RecordingTests {
  private static func expectReplays(_ report: ReplayReport, _ name: String) {
    #expect(report.messages > 0, "\(name) lists no message")
    #expect(report.unreadable.isEmpty, "\(name): messages not read")
    #expect(report.unequal.isEmpty, "\(name): messages not equal after a round trip")
    #expect(report.unknown.isEmpty, "\(name): messages kept unread")
    #expect(report.unreadOperations == 0, "\(name): frame operations not read")
  }

  @Test
  func `a recording's hello offers the version this package speaks`() throws {
    let url = try Recording.fixture("tern-sdk-0.2.0-elements-el", "jsonl")
    let first = try #require(try Recording(contentsOf: url).messages.first)
    let message = try ProgramMessage(
      verb: first.verb, parameters: first.parameters, body: first.body)

    guard case .query(.hello(let hello)) = message else {
      Issue.record("the first message is not a hello query")
      return
    }
    #expect(hello.versions.contains(TSPProtocol.version))
  }

  @Test
  func `the fixtures hold a recording for each page of the reference`() {
    #expect(
      Recording.fixtureNames.count == 9, "Fixtures/ holds \(Recording.fixtureNames.count)"
    )
  }

  @Test(.computeBound, arguments: Recording.fixtureNames)
  func `every message of a fixture recording comes back equal`(name: String) throws {
    let url = try Recording.fixture(name, "jsonl")
    Self.expectReplays(ReplayReport(try Recording(contentsOf: url)), name)
  }

  /// The elements program waits for each frame's ack before the next.
  @Test(arguments: Recording.fixtureNames)
  func `a list has each frame's ack right after it`(name: String) throws {
    let messages = try Recording(contentsOf: try Recording.fixture(name, "jsonl"))
      .messages
    var unacknowledged: [Int] = []
    for (index, message) in messages.enumerated() where message.verb == "f" {
      let ack = JSONValue.object([
        "ev": .string("ack"),
        "s": message.json?.field("s") ?? .null,
        "sf": message.json?.field("sf") ?? .null,
      ])
      let next = messages.dropFirst(index + 1).first
      if next?.verb != "e" || next?.json != ack {
        unacknowledged.append(message.number)
      }
    }
    #expect(!messages.isEmpty, "\(name) lists no message")
    #expect(
      unacknowledged.isEmpty, "\(name): frames \(unacknowledged) have no ack after them")
  }
}
