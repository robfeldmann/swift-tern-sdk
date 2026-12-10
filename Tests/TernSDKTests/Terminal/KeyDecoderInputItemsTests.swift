import CustomDump
import Foundation
import TernComputeBound
import TernWire
import Testing

@testable import TernSDK

/// The clipboard packets and keys of the streams of `Tests/Vectors/input-items.jsonl`
/// that hold a clipboard packet, each fed as the line says to ``TerminalStreamDecoder``
/// with the bytes it passes through given to ``KeyDecoder``. The Rust input parser takes
/// a packet out as an `osc5522` item and its keys come out as `keys` items; here the
/// packets and keys are the inputs of the two decoders together, so the order of the
/// packets and the keys the line gives, with the packets' payloads, is what is compared.
/// The keys are the ones a fresh decoder names for the `keys` items fed in order.
///
/// A stream of the `clipboard-over-size-cap` lines holds a packet that is over the size
/// cap, which the key decoder drops when a feed ends inside it, as Rust does.
@Suite(.timeLimit(.minutes(5)))
struct KeyDecoderInputItemsTests {
  private struct Line {
    var name: String
    var input: [UInt8]
    var splits: [Int]
    var flushes: [Int]
    var items: [JSONValue]
  }

  private enum VectorError: Error {
    case malformed(String)
  }

  private static let vectorFile = URL(filePath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .appending(path: "Tests/Vectors/input-items.jsonl")

  /// The lines that hold a clipboard packet among their items, and those whose pastes
  /// hold what looks like one, which stays text.
  private static func lines() throws -> [Line] {
    let data = try Data(contentsOf: vectorFile)
    return try data.split(separator: UInt8(ascii: "\n")).compactMap { row in
      guard case .object(let fields) = try JSONValue(parsing: Array(row)),
        case .string(let name) = fields["case"], let input = fields["input"],
        case .array(let splits) = fields["splits"],
        case .array(let flushes) = fields["flushes"],
        case .array(let items) = fields["items"]
      else {
        throw VectorError.malformed("a line without its keys")
      }
      let pasted =
        name == "sdk-input-clipboard-in-paste" || name == "paste-that-looks-like-messages"
      let holdsPacket =
        pasted
        || items.contains { item in
          guard case .object(let fields) = item else {
            return false
          }
          return fields["type"] == "osc5522"
        }
      guard holdsPacket else {
        return nil
      }
      return Line(
        name: name, input: try bytes(input), splits: try splits.map(integer),
        flushes: try flushes.map(integer), items: items)
    }
  }

  private static func integer(_ value: JSONValue) throws -> Int {
    guard case .integer(let number) = value else {
      throw VectorError.malformed("\(value) is not an offset")
    }
    return number
  }

  /// Bytes as the vectors write them: a string, `{"base64": …}`, or `[part, times]` runs.
  private static func bytes(_ value: JSONValue) throws -> [UInt8] {
    switch value {
    case .string(let text):
      return Array(text.utf8)
    case .object(let fields):
      guard case .string(let text) = fields["base64"] else {
        throw VectorError.malformed("bytes without base64")
      }
      guard let decoded = Data(base64Encoded: text) else {
        throw VectorError.malformed("bad base64")
      }
      return Array(decoded)
    case .array(let parts):
      var joined: [UInt8] = []
      for part in parts {
        guard case .array(let pair) = part, pair.count == 2 else {
          throw VectorError.malformed("a run that is not a pair")
        }
        let unit = try bytes(pair[0])
        let times = try integer(pair[1])
        if unit.count == 1 {
          // A run of one byte up to 32 MiB: `append(contentsOf:)` once per byte costs a
          // call each in a debug build.
          joined += [UInt8](repeating: unit[0], count: times)
        } else {
          for _ in 0..<times {
            joined.append(contentsOf: unit)
          }
        }
      }
      return joined
    default:
      throw VectorError.malformed("\(value) is not bytes")
    }
  }

  /// What the two decoders together give for the line, fed and flushed as it says.
  private static func replay(_ line: Line) -> [TerminalInput] {
    var stream = TerminalStreamDecoder()
    var keys = KeyDecoder()
    var inputs: [TerminalInput] = []
    var start = 0
    for end in line.splits + [line.input.count] {
      for item in stream.feed(line.input.span.extracting(start..<end)) {
        if case .bytes(let bytes) = item {
          inputs += keys.feed(bytes)
        }
      }
      if line.flushes.contains(end) {
        inputs += keys.feed(stream.flush())
        inputs += keys.flush()
      }
      start = end
    }
    inputs += keys.feed(stream.flush())
    inputs += keys.flush()
    return inputs
  }

  /// What Rust's items give: the `keys` items fed in order to a key decoder, and the
  /// payloads of the `osc5522` items between them.
  private static func expected(_ line: Line) throws -> [TerminalInput] {
    var keys = KeyDecoder()
    var inputs: [TerminalInput] = []
    for value in line.items {
      guard case .object(let fields) = value, case .string(let type) = fields["type"],
        case .string(let by) = fields["by"]
      else {
        throw VectorError.malformed("an item without its keys")
      }
      switch type {
      case "keys":
        inputs += keys.feed(try bytes(fields["bytes"] ?? .null))
        if by == "flush" {
          inputs += keys.flush()
        }
      case "osc5522":
        inputs.append(
          .clipboard(ClipboardPacket(payload: try bytes(fields["bytes"] ?? .null))))
      default:
        break
      }
    }
    inputs += keys.flush()
    return inputs
  }

  @Test(.computeBound)
  func `a clipboard packet comes out between the keys on either side, however it is cut`()
    throws
  {
    var compared = 0
    var packets = 0
    for line in try Self.lines() {
      let got = Self.replay(line)
      let wanted = try Self.expected(line)
      // A stream of 32 MiB is compared without printing it.
      if got != wanted {
        let cut = "cut at \(line.splits), flushed at \(line.flushes)"
        Issue.record("\(line.name), \(cut): \(got.count) inputs, wanted \(wanted.count)")
      }
      packets += wanted.count { if case .clipboard = $0 { true } else { false } }
      compared += 1
    }
    #expect(compared == 35)
    #expect(packets > 0)
  }
}
