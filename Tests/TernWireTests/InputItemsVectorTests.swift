import Foundation
import Testing

@testable import TernWire

/// The Rust SDK's input parser on the streams of `Tests/Vectors/input-items.jsonl`, each
/// fed whole, at every byte and at fixed splits: ``TerminalStreamDecoder`` gives the same
/// items, at the same feed or flush, wherever the two agree by design.
///
/// Where they differ by design, a line is mapped rather than skipped:
///
/// - A DA1 answer: Rust takes it out as a `da1` item that carries nothing; this decoder
///   gives a ``TerminalStreamDecoder/Item/deviceAttributes(_:)`` item at the same place,
///   whose bytes are passed through and are checked to be an answer, `ESC [ ? … c`.
/// - A clipboard packet: Rust takes it out as an `osc5522` item and holds `ESC ] 5…` until
///   it knows; this decoder passes the packet through at once, so the item is read as its
///   bytes, terminator included. On a stream that holds `ESC ] 5`, the bytes items are
///   compared joined, and the other items each with its feed.
/// - A message whose body is not a JSON object, or whose verb Rust does not know: Rust
///   drops it, and this decoder gives a ``TerminalStreamDecoder/Item/failure(_:)`` or a
///   ``TerminalMessage/other(_:)`` message, which the comparison passes over.
///
/// A line is not held only for the size cap: Rust drops a message over 32 MiB only when a
/// feed ends while it is unfinished and reads it when it arrives whole, where this decoder
/// drops it however it arrives, and passes a clipboard packet of any size through. Such a
/// line is one where Rust read the big message and this decoder drops it, or the reverse.
@Suite(.timeLimit(.minutes(5)))
struct InputItemsVectorTests {
  /// One item with when it came out: how many bytes were fed, and whether `flush` gave it.
  private struct Timed: Equatable {
    var item: TerminalStreamDecoder.Item
    var at: Int
    var byFlush: Bool
  }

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
    .appending(path: "Vectors/input-items.jsonl")

  private static let clipboardIntroducer = Array("\u{1B}]5522;".utf8)

  /// The vector lines whose case `isIncluded`, with their input bytes built.
  private static func lines(where isIncluded: (String) -> Bool) throws -> [Line] {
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
      guard isIncluded(name) else {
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
      return try Base64.decode(Array(text.utf8).span)
    case .array(let parts):
      var joined: [UInt8] = []
      for part in parts {
        guard case .array(let pair) = part, pair.count == 2 else {
          throw VectorError.malformed("a run that is not a pair")
        }
        let unit = try bytes(pair[0])
        let times = try integer(pair[1])
        if unit.count == 1 {
          joined += [UInt8](repeating: unit[0], count: times)
        } else {
          for _ in 0..<times {
            joined += unit
          }
        }
      }
      return joined
    default:
      throw VectorError.malformed("\(value) is not bytes")
    }
  }

  /// What this decoder gives for the line, fed and flushed as the line says.
  private static func replay(_ line: Line) -> [Timed] {
    var decoder = TerminalStreamDecoder()
    var timed: [Timed] = []
    var start = 0
    for end in line.splits + [line.input.count] {
      for item in decoder.feed(line.input.span.extracting(start..<end)) {
        timed.append(Timed(item: item, at: end, byFlush: false))
      }
      if line.flushes.contains(end) {
        let released = decoder.flush()
        if !released.isEmpty {
          timed.append(Timed(item: .bytes(released), at: end, byFlush: true))
        }
      }
      start = end
    }
    return timed
  }

  /// Rust's items for the line, mapped as the suite's comment says.
  private static func expected(_ line: Line) throws -> [Timed] {
    var clipboardSearch = 0
    return try line.items.map { value in
      guard case .object(let fields) = value, case .string(let type) = fields["type"],
        case .string(let by) = fields["by"], let at = fields["at"]
      else {
        throw VectorError.malformed("an item without its keys")
      }
      let item: TerminalStreamDecoder.Item
      switch type {
      case "keys":
        item = .bytes(try bytes(fields["bytes"] ?? .null))
      case "da1":
        item = .deviceAttributes([])
      case "osc5522":
        let packet = Self.clipboardIntroducer + (try bytes(fields["bytes"] ?? .null))
        let found = try clipboardPacket(packet, in: line.input, from: clipboardSearch)
        clipboardSearch = found.upperBound
        item = .bytes(Array(line.input[found]))
      case "event", "reply":
        let raw = fields["raw"] ?? .null
        let verb = type == "event" ? "e" : "r"
        do throws(WireError) {
          item = .message(
            type == "event" ? .event(try Event(json: raw)) : .reply(try Reply(json: raw)))
        } catch {
          item = .failure(.malformedBody(verb: verb, error))
        }
      default:
        throw VectorError.malformed("an item of type \(type)")
      }
      return Timed(item: item, at: try integer(at), byFlush: by == "flush")
    }
  }

  /// Where the clipboard packet that starts with `packet` lies in `input` from `start`,
  /// its terminator included. Foundation searches, as a stream may be 32 MiB.
  private static func clipboardPacket(
    _ packet: [UInt8], in input: [UInt8], from start: Int
  ) throws -> Range<Int> {
    let data = Data(input)
    let found = [[0x07], [0x1B, UInt8(ascii: "\\")]].compactMap { terminator in
      data.range(of: Data(packet + terminator), in: start..<data.count)
    }
    guard let first = found.min(by: { $0.lowerBound < $1.lowerBound }) else {
      throw VectorError.malformed("no clipboard packet in the input")
    }
    return first
  }

  /// This decoder's items with the DA1 answers' bytes checked and set aside, and the
  /// failures and unknown messages Rust drops passed over.
  private static func comparable(_ mine: [Timed], to rust: [Timed]) -> [Timed] {
    let rustOthers = rust.filter { if case .bytes = $0.item { false } else { true } }
    var next = 0
    var kept: [Timed] = []
    for var timed in mine {
      if case .bytes = timed.item {
        kept.append(timed)
        continue
      }
      if case .deviceAttributes(let answer) = timed.item {
        let isAnswer =
          answer.starts(with: Array("\u{1B}[?".utf8)) && answer.last == UInt8(ascii: "c")
        #expect(isAnswer, "\(answer) is not a DA1 answer")
        timed.item = .deviceAttributes([])
      }
      if next < rustOthers.count, rustOthers[next] == timed {
        next += 1
        kept.append(timed)
        continue
      }
      switch timed.item {
      case .failure, .message(.other):
        continue
      default:
        kept.append(timed)
      }
    }
    return kept
  }

  /// Whether Rust's items hold the big message of a size-cap line.
  private static func readsBigMessage(_ line: Line) -> Bool {
    line.items.contains { value in
      guard case .object(let fields) = value else {
        return false
      }
      if fields["type"] == "osc5522" {
        return true
      }
      guard case .object(let raw) = fields["raw"] else {
        return false
      }
      return raw["ev"] == "big"
    }
  }

  private static func matches(_ mine: [Timed], _ rust: [Timed], _ line: Line) -> Bool {
    if holdsClipboardPrefix(line.input) {
      return others(mine) == others(rust) && joinedBytes(mine) == joinedBytes(rust)
    }
    return mine == rust
  }

  /// Whether Rust holds `ESC ] 5` somewhere in the stream, as the start of a clipboard
  /// packet, where this decoder passes it through at once.
  private static func holdsClipboardPrefix(_ input: [UInt8]) -> Bool {
    // Foundation's search, as a stream may be 32 MiB.
    let found = Data(input).range(of: Data("\u{1B}]5".utf8))
    return found != nil
  }

  private static func others(_ timed: [Timed]) -> [Timed] {
    timed.filter { if case .bytes = $0.item { false } else { true } }
  }

  private static func joinedBytes(_ timed: [Timed]) -> [UInt8] {
    timed.flatMap { timed -> [UInt8] in
      if case .bytes(let bytes) = timed.item {
        return bytes
      }
      return []
    }
  }

  /// Holds this decoder to Rust's items on `line`, unless it is a size-cap line on which
  /// the two differ by design; whether it held the line.
  private static func hold(_ line: Line) throws -> Bool {
    if line.name.contains("size-cap") {
      let thisReads =
        line.name == "message-at-size-cap" || line.name == "clipboard-over-size-cap"
      if readsBigMessage(line) != thisReads {
        return false
      }
    }
    let rust = try expected(line)
    let mine = comparable(replay(line), to: rust)
    let same = matches(mine, rust, line)
    // A stream of 32 MiB is compared without printing it.
    let shown = line.input.count < 4_096 ? "\nthis: \(mine)\nRust: \(rust)" : ""
    #expect(
      same, "\(line.name), \(line.splits.count) splits, flushes \(line.flushes)\(shown)")
    return true
  }

  @Test
  func `every vector line below the size cap gives Rust's items`() throws {
    let lines = try Self.lines { !$0.contains("size-cap") }
    var held = 0
    for line in lines where try Self.hold(line) {
      held += 1
    }
    #expect(lines.count == 291)
    #expect(held == 291)
  }

  /// The four size-cap streams of 32 MiB, each fed five ways, run apart to run at once.
  @Test(arguments: [
    ("message-at-size-cap", 4), ("message-over-size-cap", 3),
    ("osc877-over-size-cap-bel", 2), ("clipboard-over-size-cap", 2),
  ])
  func `a size-cap line gives Rust's items where the two caps agree`(
    name: String, heldLines: Int
  ) throws {
    let lines = try Self.lines { $0 == name }
    var held = 0
    for line in lines where try Self.hold(line) {
      held += 1
    }
    #expect(lines.count == 5)
    #expect(held == heldLines)
  }
}
