import Foundation
import TernWire
import Testing

/// Every recording's `.raw`, fed to a decoder whole, one byte at a time and in seeded
/// random pieces, gives the messages its `.jsonl` lists, chunks joined, and the rest of
/// its bytes unchanged and in order.
@Suite(.timeLimit(.minutes(1)))
struct StreamRecordingTests {
  /// What decoding a recording's `.raw` found, by message number and counts only, so a
  /// private recording's content never shows.
  private struct StreamReport: CustomStringConvertible {
    /// The program's messages the list holds.
    var listed = 0
    /// The messages the decoder gave.
    var decoded = 0
    /// The failures the decoder gave.
    var failures = 0
    /// The list's numbers of the messages that came out different.
    var different: [Int] = []
    /// Whether the bytes that are not the protocol's came out unchanged and in order.
    var otherBytesEqual = false

    var description: String {
      "listed \(listed), decoded \(decoded), failures \(failures), different \(different)"
        + ", other bytes equal: \(otherBytesEqual)"
    }

    var isClean: Bool {
      listed > 0 && decoded == listed && failures == 0 && different.isEmpty
        && otherBytesEqual
    }
    init(raw: [UInt8], recording: Recording, pieces: Pieces) throws {
      let expected = try recording.messages.filter { !$0.isTerminals }.map {
        (
          number: $0.number,
          message: try ProgramMessage(
            verb: $0.verb, parameters: $0.parameters, body: $0.body)
        )
      }
      var messages: [ProgramMessage] = []
      var otherBytes: [UInt8] = []
      for item in Stream.decode(raw, in: pieces) {
        switch item {
        case .bytes(let bytes):
          otherBytes += bytes
        case .failure:
          failures += 1
        case .message(let message):
          messages.append(message)
        }
      }
      listed = expected.count
      decoded = messages.count
      for (listed, decoded) in zip(expected, messages) where listed.message != decoded {
        different.append(listed.number)
      }
      otherBytesEqual = otherBytes == Stream.otherBytes(raw)
    }
  }

  @Test(arguments: Recording.fixtureNames, Pieces.all)
  func `a fixture's raw bytes give the messages its list holds`(
    name: String, pieces: Pieces
  ) throws {
    let list = try Recording.fixture(name, "jsonl")
    let raw = try Recording.fixture(name, "raw")
    let report = try StreamReport(
      raw: Array(try Data(contentsOf: raw)), recording: try Recording(contentsOf: list),
      pieces: pieces)
    #expect(report.isClean, "\(name), \(pieces.testDescription): \(report)")
  }

  @Test
  func `a chunked message comes whole from more strings than messages`() {
    let body = Array(
      #"{"sf":"s1","s":3,"ops":[["text","t1","append","one two three"]]}"#.utf8)
    let raw = Stream.chunked("f", body, limit: 16, chunk: "k7")
    let messages = Stream.decode(raw, in: .whole).count {
      if case .message = $0 { true } else { false }
    }
    #expect(Stream.messageStrings(raw) > messages)
    #expect(messages == 1)
  }
}
