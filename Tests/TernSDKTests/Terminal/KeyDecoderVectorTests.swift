import CustomDump
import Foundation
import TernComputeBound
import Testing

@testable import TernSDK
@testable import TernWire

/// ``KeyDecoder`` on the lines of `Tests/Vectors/key-decodings-rust.jsonl`: each line's
/// chunks fed one call at a time (a flush where the line has one), with the keys each
/// call gave and `hasPending` after it compared with the line's, and after the last
/// chunk one more flush. `Key.matches(_:)`, `Key.typed` and `Key.description` are
/// compared on the lines that follow Rust.
///
/// A line follows the Rust SDK, unless its `follow` says the TypeScript SDK, whose line
/// of `Tests/Vectors/key-decodings-typescript.jsonl` is then the expected one, or
/// neither.
/// The 83 lines that follow TypeScript are the kitty keys of code 0, 1 to 0x1f but the
/// named ones, and 57364 to 57375, and a text field that is empty or zero: Rust names a
/// key after a control character for them, where TypeScript gives none. The 9 lines of
/// `kitty-text-code-zero` follow neither: Rust names a key NUL and TypeScript loses the
/// text, so the key is the one named `Key.unidentifiedName` that types the text.
///
/// The 25 lines of `heldByTheSplitter` are compared in their own terms, and the 22 lines
/// of `string-osc-5522-whole` are not compared with the line either: Rust's key decoder
/// alone reads `ESC ] 5522 ; …` as Alt and `]` and the characters after it, where the
/// decoder here takes it out as a clipboard packet before the keys. Their own test says
/// what it gives.
@Suite(.timeLimit(.minutes(5)))
struct KeyDecoderVectorTests {
  /// A key as the vectors write it, its text kept as scalars, which `String`'s `==` would
  /// fold.
  private struct Shape: Equatable {
    var name: [UInt32]
    var text: [UInt32]?  // swiftlint:disable:this discouraged_optional_collection
    var modifiers: UInt8

    init(_ key: Key) {
      name = key.name.unicodeScalars.map(\.value)
      text = key.text.map { $0.unicodeScalars.map(\.value) }
      modifiers = key.modifiers.rawValue
    }

    init(name: String, text: String?, modifiers: UInt8) {
      self.name = name.unicodeScalars.map(\.value)
      self.text = text.map { $0.unicodeScalars.map(\.value) }
      self.modifiers = modifiers
    }
  }

  /// What the Rust SDK's `Key` answers for a key, which only its lines hold.
  private struct Answers: Equatable {
    var chords: [String]
    var typed: [UInt32]?  // swiftlint:disable:this discouraged_optional_collection
    var display: [UInt32]
  }

  private struct Expected {
    var shape: Shape
    var answers: Answers?
  }

  private enum Chunk {
    case bytes([UInt8])
    case flush
  }

  private struct Line {
    var name: String
    var follow: String
    var chunks: [Chunk]
    var keys: [[Expected]]
    var flush: [Expected]
    var pending: [Bool]
  }

  private enum VectorError: Error {
    case malformed(String)
  }

  private static let repository = URL(filePath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()

  /// How the lines the splitter in front of the keys changes are read: the keys each call
  /// gives (the last call is the closing flush) and `hasPending` after each, where the
  /// vector, which the Rust SDK's key decoder alone wrote, has others. The splitter holds
  /// what could begin a clipboard packet or a paste (`ESC`, `ESC ]`, `ESC ]5`, `ESC [`,
  /// …) until a byte decides it, as the Rust SDK's `Parser` does in front of its decoder:
  /// the keys of those bytes come with the next call, or the flush. Inside a paste the
  /// splitter holds the start of the end marker, which the decoder alone counts as
  /// pending. Every key is still the vector's, in its order.
  private static let heldByTheSplitter: [String: (keys: [Int], pending: [Bool])] = [
    "alt-bracket-close": ([0, 1], [true, false]),
    "alt-bracket-close@1": ([0, 0, 1], [true, true, false]),
    "ss3-esc-final@3": ([0, 2, 0], [true, false, false]),
    "ss3-esc-final@4": ([0, 2, 0], [true, false, false]),
    "paste-alt-start@9": ([1, 0, 0], [false, false, false]),
    "paste-alt-start@10": ([1, 0, 0], [false, false, false]),
    "paste-alt-start@11": ([1, 0, 0], [false, false, false]),
    "paste-alt-start@12": ([1, 0, 0], [false, false, false]),
    "paste-alt-start@13": ([1, 0, 0], [false, false, false]),
    "string-osc-bel@2": ([0, 9, 0], [true, false, false]),
    "string-osc-st@2": ([0, 9, 0], [true, false, false]),
    "string-osc-11-reply@2": ([0, 23, 0], [true, false, false]),
    "string-osc-52-reply@2": ([0, 15, 0], [true, false, false]),
    "string-osc-52-reply@3": ([0, 15, 0], [true, false, false]),
    "string-osc-then-key@2": ([0, 6, 0], [true, false, false]),
    "string-osc-unterminated@2": ([0, 8, 0], [true, false, false]),
    "string-osc-esc-not-st@2": ([0, 6, 0], [true, false, false]),
    "string-osc-then-up@2": ([0, 6, 0], [true, false, false]),
    "string-osc-877-not-tsp@2": ([0, 7, 0], [true, false, false]),
    "string-osc-empty@2": ([0, 2, 0], [true, false, false]),
    "string-osc-nested-esc-esc@2": ([0, 6, 0], [true, false, false]),
    "string-osc-contains-utf8@2": ([0, 6, 0], [true, false, false]),
    "string-osc-contains-csi@2": ([0, 5, 0], [true, false, false]),
    "flush-osc-ending-esc@2": ([0, 8, 1], [true, true, false]),
    "string-control-strings-then-q@2": ([0, 28, 0], [true, false, false]),
  ]

  private static func rows(_ path: String) throws -> [JSONValue] {
    let data = try Data(contentsOf: repository.appending(path: path))
    return try data.split(separator: UInt8(ascii: "\n")).map { row in
      try JSONValue(parsing: Array(row))
    }
  }

  private static func field(_ name: String, of value: JSONValue) throws -> JSONValue {
    guard case .object(let fields) = value, let field = fields[name] else {
      throw VectorError.malformed("no `\(name)`")
    }
    return field
  }

  private static func string(_ name: String, of value: JSONValue) throws -> String {
    guard case .string(let text) = try field(name, of: value) else {
      throw VectorError.malformed("`\(name)` is not a string")
    }
    return text
  }

  private static func array(_ value: JSONValue) throws -> [JSONValue] {
    guard case .array(let items) = value else {
      throw VectorError.malformed("not an array")
    }
    return items
  }

  private static func chunk(_ value: JSONValue) throws -> Chunk {
    switch value {
    case .string(let text):
      return .bytes(Array(text.utf8))
    case .object(let fields):
      if case .string(let encoded)? = fields["base64"] {
        guard let bytes = Data(base64Encoded: encoded) else {
          throw VectorError.malformed("bad base64")
        }
        return .bytes(Array(bytes))
      }
      if case .bool(true)? = fields["flush"] {
        return .flush
      }
      throw VectorError.malformed("a chunk that is neither bytes nor a flush")
    default:
      throw VectorError.malformed("a chunk that is not a string or an object")
    }
  }

  private static func expected(_ value: JSONValue) throws -> Expected {
    guard case .object(let fields) = value else {
      throw VectorError.malformed("a key that is not an object")
    }
    func flag(_ name: String) -> Bool {
      if case .bool(true)? = fields[name] {
        return true
      }
      return false
    }
    var modifiers: UInt8 = 0
    modifiers |= flag("shift") ? Key.Modifiers.shift.rawValue : 0
    modifiers |= flag("alt") ? Key.Modifiers.option.rawValue : 0
    modifiers |= flag("ctrl") ? Key.Modifiers.control.rawValue : 0
    modifiers |= flag("meta") ? Key.Modifiers.command.rawValue : 0
    var text: String?
    if case .string(let value)? = fields["text"] {
      text = value
    }
    let shape = Shape(
      name: try string("name", of: value), text: text, modifiers: modifiers)
    guard case .array(let chords)? = fields["is"] else {
      return Expected(shape: shape, answers: nil)
    }
    var typed: [UInt32]?  // swiftlint:disable:this discouraged_optional_collection
    if case .string(let value)? = fields["typed"] {
      typed = value.unicodeScalars.map(\.value)
    }
    let answers = Answers(
      chords: try chords.map { try Self.string(of: $0) },
      typed: typed,
      display: try string("display", of: value).unicodeScalars.map(\.value))
    return Expected(shape: shape, answers: answers)
  }

  private static func string(of value: JSONValue) throws -> String {
    guard case .string(let text) = value else {
      throw VectorError.malformed("not a string")
    }
    return text
  }

  private static func lines(_ path: String) throws -> [Line] {
    try rows(path).map { row in
      let pending = try array(try field("pending", of: row)).map { value in
        guard case .bool(let flag) = value else {
          throw VectorError.malformed("a pending that is not a boolean")
        }
        return flag
      }
      return Line(
        name: try string("case", of: row),
        follow: try string("follow", of: row),
        chunks: try array(try field("chunks", of: row)).map(chunk),
        keys: try array(try field("keys", of: row)).map { calls in
          try array(calls).map(expected)
        },
        flush: try array(try field("flush", of: row)).map(expected),
        pending: pending)
    }
  }

  /// The chords `Key::is` is asked about in the Rust vectors' lines.
  private static func chords() throws -> [String] {
    let data = try Data(
      contentsOf: repository.appending(path: "Oracles/key-inputs.json"))
    let document = try JSONValue(parsing: Array(data))
    return try array(try field("chords", of: document)).map { try string(of: $0) }
  }

  private static func inputs(_ calls: [TerminalInput]) -> [Key] {
    calls.compactMap { input in
      if case .key(let key) = input {
        return key
      }
      return nil
    }
  }

  /// What the decoder gives for the line: the keys of each call (the flush chunks and the
  /// closing flush included) and `hasPending` after each.
  private static func decode(
    _ chunks: [Chunk]
  ) -> (keys: [[TerminalInput]], pending: [Bool]) {
    var decoder = KeyDecoder()
    var keys: [[TerminalInput]] = []
    var pending: [Bool] = []
    for chunk in chunks {
      switch chunk {
      case .bytes(let bytes):
        keys.append(decoder.feed(bytes))
      case .flush:
        keys.append(decoder.flush())
      }
      pending.append(decoder.hasPending)
    }
    keys.append(decoder.flush())
    pending.append(decoder.hasPending)
    return (keys, pending)
  }

  @Test(.computeBound)
  func `every line of the Rust vectors decodes as the vector says`() throws {
    let rust = try Self.lines("Tests/Vectors/key-decodings-rust.jsonl")
    let typescript = try Self.lines("Tests/Vectors/key-decodings-typescript.jsonl")
    let chords = try Self.chords()
    #expect(rust.count == 5_276)
    #expect(typescript.count == rust.count)
    var compared = 0
    for (rustLine, typescriptLine) in zip(rust, typescript) {
      #expect(rustLine.name == typescriptLine.name)
      #expect(rustLine.chunks.count == typescriptLine.chunks.count)
      if rustLine.follow == "neither" || rustLine.name.hasPrefix("string-osc-5522-whole")
      {
        continue
      }
      let line = rustLine.follow == "typescript" ? typescriptLine : rustLine
      let (calls, pending) = Self.decode(line.chunks)
      let wanted = line.keys + [line.flush]
      let got = calls.map { Self.inputs($0).map(Shape.init) }
      if let held = Self.heldByTheSplitter[line.name] {
        expectNoDifference(
          got.flatMap { $0 }, wanted.flatMap { $0.map(\.shape) }, "\(line.name)")
        expectNoDifference(got.map(\.count), held.keys, "keys of \(line.name)")
        expectNoDifference(pending, held.pending, "pending of \(line.name)")
      } else {
        expectNoDifference(
          got, wanted.map { $0.map(\.shape) }, "keys of \(line.name)")
        expectNoDifference(pending, line.pending, "pending of \(line.name)")
      }
      #expect(
        calls.allSatisfy { $0.count == Self.inputs($0).count },
        "only keys in \(line.name)")
      if line.follow == "rust" {
        let answers = calls.flatMap(Self.inputs).map { key in
          Answers(
            chords: chords.filter(key.matches),
            typed: key.typed.map { $0.unicodeScalars.map(\.value) },
            display: key.description.unicodeScalars.map(\.value))
        }
        expectNoDifference(
          answers, wanted.flatMap { $0.compactMap(\.answers) }, "answers of \(line.name)")
      }
      compared += 1
    }
    // 5,276 lines less the 9 that follow neither and the 22 of `string-osc-5522-whole`.
    #expect(compared == 5_245)
  }

  @Test(.computeBound)
  func `the lines that follow neither name the key that only types, and keep its text`()
    throws
  {
    let rust = try Self.lines("Tests/Vectors/key-decodings-rust.jsonl")
    var compared = 0
    for line in rust where line.follow == "neither" {
      // Rust names the key after the NUL its text field replaces; the key here is the one
      // that has no name of its own.
      func renamed(_ expected: [Expected]) -> [Shape] {
        expected.map { key in
          var shape = key.shape
          if shape.name == [0] {
            shape.name = Key.unidentifiedName.unicodeScalars.map(\.value)
          }
          return shape
        }
      }
      let (calls, pending) = Self.decode(line.chunks)
      expectNoDifference(
        calls.map { Self.inputs($0).map(Shape.init) },
        (line.keys + [line.flush]).map(renamed), "keys of \(line.name)")
      expectNoDifference(pending, line.pending, "pending of \(line.name)")
      compared += 1
    }
    #expect(compared == 9)
  }

  @Test(.computeBound)
  func `a clipboard packet in the lines of string-osc-5522-whole comes out whole`()
    throws
  {
    let packet = Array("\u{1B}]5522;type=read;Zm9v\u{07}".utf8)
    let rust = try Self.lines("Tests/Vectors/key-decodings-rust.jsonl")
    var compared = 0
    for line in rust where line.name.hasPrefix("string-osc-5522-whole") {
      var decoder = KeyDecoder()
      var received: [UInt8] = []
      var gave: [[TerminalInput]] = []
      var pending: [Bool] = []
      for case .bytes(let bytes) in line.chunks {
        received += bytes
        gave.append(decoder.feed(bytes))
        pending.append(decoder.hasPending)
      }
      #expect(received == packet, "the bytes of \(line.name)")
      // Only the feed that brings the terminator gives the packet.
      var wanted = [[TerminalInput]](repeating: [], count: gave.count)
      wanted[gave.count - 1] = [
        .clipboard(ClipboardPacket(payload: Array("type=read;Zm9v".utf8)))
      ]
      expectNoDifference(gave, wanted, "inputs of \(line.name)")
      // Held while the bytes so far could still begin a packet, and not once they have.
      var total = 0
      let introducer = Array("\u{1B}]5522;".utf8)
      var wantedPending: [Bool] = []
      for case .bytes(let bytes) in line.chunks {
        total += bytes.count
        wantedPending.append(total < introducer.count)
      }
      expectNoDifference(pending, wantedPending, "pending of \(line.name)")
      #expect(decoder.flush().isEmpty)
      #expect(!decoder.hasPending)
      compared += 1
    }
    #expect(compared == 22)
  }
}
