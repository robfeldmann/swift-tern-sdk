import TernWire
import Testing

/// How a test hands a program's bytes to a decoder.
enum Pieces: CustomTestStringConvertible, Sendable {
  /// One byte at a time.
  case bytes
  /// In pieces of 1 to 1,024 bytes, their sizes drawn from `seed`.
  case random(seed: UInt64)
  /// All at once.
  case whole

  /// Every way the tests feed a recording.
  static let all: [Self] = [.whole, .bytes, .random(seed: 1), .random(seed: 2)]

  var testDescription: String {
    switch self {
    case .whole:
      "whole"
    case .bytes:
      "one byte at a time"
    case .random(let seed):
      "random pieces, seed \(seed)"
    }
  }

  /// Where `bytes` is cut.
  func ranges(of count: Int) -> [Range<Int>] {
    switch self {
    case .whole:
      return [0..<count]
    case .bytes:
      return (0..<count).map { $0..<$0 + 1 }
    case .random(let seed):
      var generator = SplitMix64(seed: seed)
      var ranges: [Range<Int>] = []
      var start = 0
      while start < count {
        let end = min(count, start + Int.random(in: 1...1_024, using: &generator))
        ranges.append(start..<end)
        start = end
      }
      return ranges
    }
  }
}

/// A seeded generator, so random pieces are the same on every run (SplitMix64).
struct SplitMix64: RandomNumberGenerator {
  private var state: UInt64

  init(seed: UInt64) {
    state = seed
  }

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var value = state
    value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
    value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
    return value ^ (value >> 31)
  }
}

enum Stream {
  /// Feeds `bytes` to a new decoder in `pieces` and ends the stream, giving every item
  /// with adjacent other bytes joined, so the items do not depend on where the pieces
  /// fell.
  static func decode(_ bytes: [UInt8], in pieces: Pieces) -> [ProgramStreamDecoder.Item] {
    var decoder = ProgramStreamDecoder()
    var items: [ProgramStreamDecoder.Item] = []
    for range in pieces.ranges(of: bytes.count) {
      items.append(contentsOf: decoder.feed(bytes.span.extracting(range)))
    }
    items.append(.bytes(decoder.finish()))
    return joined(items)
  }

  /// The items with adjacent other bytes joined and empty ones removed.
  static func joined(_ items: [ProgramStreamDecoder.Item]) -> [ProgramStreamDecoder.Item]
  {
    var result: [ProgramStreamDecoder.Item] = []
    for item in items {
      guard case .bytes(let bytes) = item else {
        result.append(item)
        continue
      }
      if bytes.isEmpty {
        continue
      }
      if case .bytes(let previous)? = result.last {
        result[result.count - 1] = .bytes(previous + bytes)
      } else {
        result.append(item)
      }
    }
    return result
  }

  /// `ESC _ tsp;<inner> ESC \`.
  static func message(_ inner: String) -> [UInt8] {
    message(Array(inner.utf8))
  }

  /// `ESC _ tsp;<inner> ESC \`.
  static func message(_ inner: [UInt8]) -> [UInt8] {
    [0x1B, UInt8(ascii: "_")] + Array("tsp;".utf8) + inner + [0x1B, UInt8(ascii: "\\")]
  }

  /// A message of `verb` with `body`, cut into chunks of at most `limit` bytes as
  /// `transport.md` says a program cuts it, chunk id `chunk`: `parameters` go on the
  /// first chunk only.
  static func chunked(
    _ verb: String, _ body: [UInt8], limit: Int, chunk: String = "k7",
    parameters: String = ""
  ) -> [UInt8] {
    let pieces = cut(body, limit: limit)
    var bytes: [UInt8] = []
    for (index, piece) in pieces.enumerated() {
      let first = index == 0 ? parameters : ""
      let more = index < pieces.count - 1 ? "m=1;" : ""
      bytes += message(Array("\(verb);\(first)c=\(chunk);\(more)".utf8) + piece)
    }
    return bytes
  }

  /// Cuts `body` into pieces of at most `limit` bytes, as `transport.md` says: each cut
  /// goes back from the limit to the nearest place where the next piece does not lead
  /// with a parameter-shaped segment (`key=value;`), forward when there is none. A cut
  /// may fall inside a UTF-8 character, since the chunks are joined byte by byte.
  static func cut(_ body: [UInt8], limit: Int) -> [[UInt8]] {
    var pieces: [[UInt8]] = []
    var start = 0
    while start < body.count {
      let target = min(start + limit, body.count)
      var end = target
      while end > start + 1, end < body.count, leadsWithParameter(body, at: end) {
        end -= 1
      }
      if end < body.count, leadsWithParameter(body, at: end) {
        end = target
        while end < body.count, leadsWithParameter(body, at: end) {
          end += 1
        }
      }
      pieces.append(Array(body[start..<end]))
      start = end
    }
    return pieces
  }

  /// Whether `bytes` from `start` leads with `key=value;`: a key of `A–Z a–z 0–9 _ -`,
  /// then printable ASCII other than `;`, then `;`.
  static func leadsWithParameter(_ bytes: [UInt8], at start: Int) -> Bool {
    var index = start
    while index < bytes.count, isKeyByte(bytes[index]) {
      index += 1
    }
    guard index > start, index < bytes.count, bytes[index] == UInt8(ascii: "=") else {
      return false
    }
    index += 1
    while index < bytes.count, (0x21...0x7E).contains(bytes[index]),
      bytes[index] != UInt8(ascii: ";")
    {
      index += 1
    }
    return index < bytes.count && bytes[index] == UInt8(ascii: ";")
  }

  private static func isKeyByte(_ byte: UInt8) -> Bool {
    let scalar = Unicode.Scalar(byte)
    return ("0"..."9").contains(scalar) || ("a"..."z").contains(scalar)
      || ("A"..."Z").contains(scalar) || scalar == "_" || scalar == "-"
  }

  /// The bytes of a recording that are not the protocol's: every `ESC _ tsp;…ESC \`
  /// removed, the rest kept in order. The recordings hold no other `ESC` inside a
  /// message, so the first `ESC \` after its start ends it.
  static func otherBytes(_ raw: [UInt8]) -> [UInt8] {
    let start = message("").dropLast(2)
    var result: [UInt8] = []
    var index = 0
    while index < raw.count {
      if raw[index...].starts(with: start) {
        var end = index + start.count
        while end + 1 < raw.count,
          !(raw[end] == 0x1B && raw[end + 1] == UInt8(ascii: "\\"))
        {
          end += 1
        }
        index = end + 2
      } else {
        result.append(raw[index])
        index += 1
      }
    }
    return result
  }

  /// How many message strings `raw` holds, chunks counted one by one.
  static func messageStrings(_ raw: [UInt8]) -> Int {
    let start = Array(message("").dropLast(2))
    var count = 0
    var index = 0
    while index + start.count <= raw.count {
      if raw[index..<index + start.count].elementsEqual(start) {
        count += 1
        index += start.count
      } else {
        index += 1
      }
    }
    return count
  }
}
