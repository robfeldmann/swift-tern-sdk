import Foundation

@testable import TernWire

/// What the encoding tests share: the oracle's vector lines, a message's strings drained
/// from its chunker, and the pieces of a body a chunker wrote.
enum EncodedMessages {
  /// Why a vector line could not be read.
  struct Failure: Error, CustomStringConvertible {
    var description: String

    init(_ description: String) {
      self.description = description
    }
  }

  /// One line of `Tests/Vectors/wire-chunks.jsonl`.
  struct Line {
    var number: Int
    var name: String
    /// Whether the Rust SDK's `Encoder` wrote the line (`via: "encoder"`), not `encode`.
    var isEncoder: Bool
    var verb: String
    var parameters: [Parameter]
    var body: [UInt8]
    var limit: Int
    /// The chunk id an `encode` line was written with; an `Encoder` line draws its own.
    var chunk: String?
    /// How many messages the `Encoder` had chunked before this one.
    var earlier: Int
    /// The body each string carries.
    var pieces: [[UInt8]]
    /// The strings joined.
    var encoded: [UInt8]

    init(number: Int, json: Data) throws {
      guard let fields = try JSONSerialization.jsonObject(with: json) as? [String: Any],
        let name = fields["case"] as? String, let via = fields["via"] as? String,
        let verb = fields["verb"] as? String,
        let params = fields["params"] as? [[String]],
        let limit = fields["limit"] as? Int, let pieces = fields["pieces"] as? [Any]
      else {
        throw Failure("line \(number) is not a vector line")
      }
      self.number = number
      self.name = name
      self.isEncoder = via == "encoder"
      self.verb = verb
      self.parameters = params.map { Parameter(key: $0[0], value: $0[1]) }
      self.body = try Self.bytes(fields["body"] as Any)
      self.limit = limit
      self.chunk = fields["chunk"] as? String
      self.earlier = fields["earlier"] as? Int ?? 0
      self.pieces = try pieces.map { try Self.bytes($0) }
      self.encoded = try Self.bytes(fields["encoded"] as Any)
    }

    /// Bytes as the vectors write them: a string, `{"base64": …}`, or `[bytes, repeat]`
    /// parts.
    private static func bytes(_ value: Any) throws -> [UInt8] {
      if let text = value as? String {
        return Array(text.utf8)
      }
      if let object = value as? [String: Any], let text = object["base64"] as? String,
        let data = Data(base64Encoded: text)
      {
        return Array(data)
      }
      if let parts = value as? [[Any]] {
        var bytes: [UInt8] = []
        for part in parts {
          guard part.count == 2, let count = part[1] as? Int else {
            throw Failure("bytes with a part that is not [bytes, repeat]")
          }
          let unit = try Self.bytes(part[0])
          for _ in 0..<count {
            bytes += unit
          }
        }
        return bytes
      }
      throw Failure("bytes in a form the vectors do not use")
    }
  }

  /// The lines of `wire-chunks.jsonl`, in order; the vectors sit outside every Swift
  /// target, so the file is read by path.
  static var vectorLines: [Line] {
    get throws {
      let file = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "Vectors/wire-chunks.jsonl")
      return try Data(contentsOf: file).split(separator: UInt8(ascii: "\n"))
        .enumerated().map { try Line(number: $0.offset + 1, json: Data($0.element)) }
    }
  }

  /// Bodies that put a parameter-shaped segment, or a character of several bytes, where a
  /// cut would fall.
  static let trickyBodies: [[UInt8]] = [
    "x;k=v;y;m=1;c=2;é€😀 a=1;b=2;c=3;z",
    "{\"t\":\"x;k=v;y;m=1;c=2;\",\"u\":\";a=b;\",\"w\":\"Grüße, 世界 👋🏽 e\u{301} ;k=v;\"}",
    "aaaaaa;k=v;bbbbbb;key=value;cccccc;mime=image/png;é;€;😀;x=y",
    "€€€€€€€€;a=1;😀😀😀😀;b=2;🜁🜁🜁🜁;c=3;end",
    "q;_-=!~;Z=;=x;k=v w;A_z-9=v!~;end",
  ].map { Array($0.utf8) }

  /// A message of `verb`, unread, with `body` as it goes on the wire.
  static func message(
    _ verb: String, _ body: [UInt8], parameters: [Parameter] = []
  ) -> ProgramMessage {
    .other(UnknownMessage(verb: verb, parameters: parameters, body: body))
  }

  /// A blob of `count` bytes drawn from a seeded generator. A `while` loop draws them: a
  /// `map` over a range does the same in about five times the time in a debug build.
  static func blob(count: Int, mime: String? = nil) -> Blob {
    var generator = SplitMix64(seed: UInt64(count))
    var bytes: [UInt8] = []
    bytes.reserveCapacity(count)
    while bytes.count < count {
      bytes.append(UInt8(truncatingIfNeeded: generator.next()))
    }
    return Blob(mime: mime, bytes: bytes)
  }

  /// The message a vector line encodes: a blob for one an `Encoder` took, which the chunker
  /// writes from its bytes, else the body as it was given.
  static func message(of line: Line) throws -> ProgramMessage {
    guard line.isEncoder, line.verb == "b" else {
      return message(line.verb, line.body, parameters: line.parameters)
    }
    guard let data = Data(base64Encoded: Data(line.body)) else {
      throw Failure("line \(line.number) holds a blob that is not base64")
    }
    let mime = line.parameters.first { $0.key == "mime" }?.value
    return .blob(Blob(mime: mime, bytes: Array(data)))
  }

  /// Every string `chunker` gives.
  static func strings(_ chunker: consuming ProgramMessageChunker) -> [[UInt8]] {
    var strings: [[UInt8]] = []
    while let string = chunker.next() {
      strings.append(string)
    }
    return strings
  }

  /// The strings a message is written as under `limit`, the chunker drained.
  static func strings(
    _ message: ProgramMessage, limit: Int, chunk: String = "k7"
  ) throws -> [[UInt8]] {
    strings(try ProgramMessageChunker(message, limit: limit, chunk: chunk))
  }

  /// `bytes` as text, or a note that they are not UTF-8.
  static func text(_ bytes: [UInt8]) -> String {
    String(validating: bytes, as: UTF8.self) ?? "not UTF-8"
  }

  /// The strings joined: the bytes a program writes. Each is appended whole, as a `flatMap`
  /// appends a debug build's bytes one at a time.
  static func joined(_ strings: [[UInt8]]) -> [UInt8] {
    strings.reduce(into: [UInt8]()) { joined, string in
      joined.append(contentsOf: string)
    }
  }

  /// The body each of `strings` carries, after the header it starts with: `ESC _ tsp;
  /// <verb>;`, the message's `parameters` on the first, `c=<chunk>;` on every one of a
  /// chunked message and `m=1;` on all but the last; and before the `ESC \` it ends with.
  static func pieces(
    of strings: [[UInt8]], verb: String, parameters: [Parameter], chunk: String,
    isChunked: Bool
  ) -> [[UInt8]] {
    strings.enumerated().map { index, string in
      var header = "\u{1B}_tsp;\(verb);"
      if index == 0 {
        header += parameters.map { "\($0.key)=\($0.value);" }.joined()
      }
      if isChunked {
        header += "c=\(chunk);"
        if index < strings.count - 1 {
          header += "m=1;"
        }
      }
      return Array(string.dropFirst(header.utf8.count).dropLast(2))
    }
  }

  /// Whether `piece`, placed after a message's parameters, would be read as one more
  /// parameter: a `key=value` segment with a `;` after it.
  static func startsWithParameter(_ piece: [UInt8]) -> Bool {
    let key = piece.prefix { byte in
      switch byte {
      case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"),
        UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "_"), UInt8(ascii: "-"):
        true
      default:
        false
      }
    }
    guard !key.isEmpty, piece.dropFirst(key.count).first == UInt8(ascii: "=") else {
      return false
    }
    let end = piece.dropFirst(key.count + 1).first { byte in
      !(byte >= 0x21 && byte <= 0x7E && byte != UInt8(ascii: ";"))
    }
    return end == UInt8(ascii: ";")
  }
}
