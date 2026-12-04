import CustomDump
import TernWire
import Testing

/// A `hello` reply with a field missing is still the reply, and the field stays absent
/// when it is written back. A reply with a field of the wrong type is a reply this
/// package does not read (`.other`), kept whole, as the Rust SDK keeps it; so is a
/// `blobs` reply without `have`. A `cell` that does not fit costs only the `cell`.
@Suite(.timeLimit(.minutes(1)))
struct HelloReplyFitTests {
  /// A reply as Tern 0.4.3 sends it, every field of it present.
  private static let full = #"""
    {"r":"hello","v":1,"term":"tern","ver":"0.4.3",
     "kinds":["col","row","text","md","table","el"],
     "features":["blobs","settle","adopt","dock"],
     "apc":65536,"credits":2,
     "cols":120,"cell":{"w":8,"h":17},"dark":true,"reduceMotion":false,"hour12":false}
    """#

  /// Each field of a reply, with values of the wrong type for it.
  private static let wrongTyped: [(key: String, values: [String])] = [
    ("v", [#""1""#, "1.5", "[1]", "true"]),
    ("term", ["7", "[7]", "true", "{}"]),
    ("ver", ["7", "[7]", "true"]),
    ("kinds", [#""col""#, "[7]", #"["col",7]"#, "{}"]),
    ("features", [#""blobs""#, "[7]", #"["blobs",7]"#, "{}"]),
    ("apc", [#""big""#, "1.5", "[1]"]),
    ("credits", [#""2""#, "1.5", "true"]),
    ("cols", [#""80""#, "1.5", "[1]"]),
    // `cell` is not here: a `cell` that does not fit costs only the `cell`.
    ("dark", [#""yes""#, "1", "[true]"]),
    ("reduceMotion", [#""no""#, "0", "[false]"]),
    ("hour12", [#""yes""#, "1", "[false]"]),
  ]

  private static func fields(_ text: String) throws -> [String: JSONValue] {
    guard case .object(let fields) = try JSONValue(parsing: Array(text.utf8)) else {
      Issue.record("a reply is an object: \(text)")
      return [:]
    }
    return fields
  }

  /// The message an `r` body of `fields` reads as, checked to write back to equal JSON
  /// when it is a reply this package reads.
  private static func message(_ fields: [String: JSONValue]) throws -> TerminalMessage {
    let body = JSONValue.object(fields).encoded()
    let message = try TerminalMessage(verb: "r", body: body)
    #expect(try JSONValue(parsing: message.encodedBody()) == .object(fields))
    return message
  }

  @Test
  func `a hello reply without the fields a program needs reads as the reply`() throws {
    // A program gets this through a Windows ConPTY.
    expectNoDifference(
      try Self.message(Self.fields(#"{"r":"hello","v":1}"#)),
      .reply(.hello(HelloReply(version: 1, terminal: nil, kinds: nil))))

    // A reply with `term`, `apc` and `credits` but no `kinds`, ended by a BEL.
    expectNoDifference(
      try Self.message(
        Self.fields(#"{"r":"hello","v":1,"term":"tern","apc":4096,"credits":1}"#)),
      .reply(
        .hello(
          HelloReply(
            version: 1, terminal: "tern", kinds: nil, bodyLimit: 4_096, credits: 1))))

    // Not even the version.
    expectNoDifference(
      try Self.message(Self.fields(#"{"r":"hello"}"#)),
      .reply(.hello(HelloReply(version: nil, terminal: nil, kinds: nil))))
  }

  @Test
  func `a hello reply with an ill-typed field is kept whole`() throws {
    let fields = try Self.fields(#"{"r":"hello","v":1,"apc":"big"}"#)

    expectNoDifference(try Self.message(fields), .reply(.other(fields)))
  }

  @Test
  func `a hello reply that names no kinds says so, and one that names none says that`()
    throws
  {
    guard
      case .reply(.hello(let absent)) = try Self.message(
        Self.fields(#"{"r":"hello","v":1,"term":"tern"}"#)),
      case .reply(.hello(let empty)) = try Self.message(
        Self.fields(#"{"r":"hello","v":1,"term":"tern","kinds":[]}"#))
    else {
      Issue.record("a hello reply")
      return
    }

    #expect(absent.kinds == nil)
    #expect(empty.kinds?.isEmpty == true)
  }

  @Test
  func
    `a hello reply with any field missing reads as the reply and writes back as it came`()
    throws
  {
    let full = try Self.fields(Self.full)
    guard case .reply(.hello(let typed)) = try Self.message(full) else {
      Issue.record("a full reply is a `hello` reply")
      return
    }
    #expect(typed.version == 1 && typed.terminal == "tern" && typed.kinds?.count == 6)
    #expect(typed.bodyLimit == 65_536 && typed.cell == CellSize(width: 8, height: 17))

    for key in full.keys where key != "r" {
      var fields = full
      fields[key] = nil
      guard case .reply(.hello(let reply)) = try Self.message(fields) else {
        Issue.record("a reply without `\(key)` is a `hello` reply")
        continue
      }
      #expect(JSONValue.object(fields) == reply.json, "no \(key)")
    }
  }

  @Test
  func `a hello reply with any field of the wrong type is kept whole`() throws {
    let full = try Self.fields(Self.full)

    for (key, values) in Self.wrongTyped {
      for text in values {
        var fields = full
        fields[key] = try JSONValue(parsing: Array(text.utf8))
        expectNoDifference(
          try Self.message(fields), .reply(.other(fields)), "\(key) \(text)")
      }
    }
  }

  @Test
  func `a reply as Tern 0.4.3 sends it reads and writes back`() throws {
    let full = try Self.fields(Self.full)

    expectNoDifference(
      try Self.message(full),
      .reply(
        .hello(
          HelloReply(
            version: 1, terminal: "tern",
            kinds: ["col", "row", "text", "md", "table", "el"],
            terminalVersion: "0.4.3",
            features: [.blobs, .settle, .adopt, .dock], bodyLimit: 65_536, credits: 2,
            columns: 120, cell: CellSize(width: 8, height: 17), dark: true,
            reduceMotion: false, hour12: false))))
  }

  @Test
  func `a blobs reply with a field of the wrong type is kept whole`() throws {
    for text in [
      #"{"r":"blobs","have":"a"}"#, #"{"r":"blobs","have":[7]}"#,
      #"{"r":"blobs","have":{}}"#,
    ] {
      let fields = try Self.fields(text)

      expectNoDifference(try Self.message(fields), .reply(.other(fields)), text)
    }
    expectNoDifference(
      try Self.message(Self.fields(#"{"r":"blobs","have":["a"]}"#)),
      .reply(.blobs(BlobsReply(have: ["a"]))))
  }

  @Test
  func `a blobs reply without have is kept whole, where Rust reads it as empty`() throws {
    let fields = try Self.fields(#"{"r":"blobs"}"#)

    expectNoDifference(try Self.message(fields), .reply(.other(fields)))
  }

  @Test
  func
    `a hello reply with a null kinds is typed, with no kinds, and writes the null back`()
    throws
  {
    let fields = try Self.fields(#"{"r":"hello","v":1,"term":"tern","kinds":null}"#)

    guard case .reply(.hello(let reply)) = try Self.message(fields) else {
      Issue.record("a hello reply")
      return
    }
    #expect(reply.kinds == nil)
    #expect(reply.json == .object(fields))
  }

  @Test
  func `a hello reply with a fractional cell is typed, with the cell`() throws {
    var fields = try Self.fields(Self.full)
    fields["cell"] = try JSONValue(parsing: Array(#"{"w":7.5,"h":15}"#.utf8))

    guard case .reply(.hello(let reply)) = try Self.message(fields) else {
      Issue.record("a hello reply with a fractional `cell` is typed")
      return
    }
    #expect(reply.cell == CellSize(width: 7.5, height: 15))
    #expect(reply.otherFields["cell"] == nil)
    expectNoDifference(reply.json, .object(fields))
  }

  @Test(arguments: [
    "7", #""x""#, "null", #"{"w":8}"#, #"{"h":17}"#,
    #"{"w":"x","h":17}"#, #"{"w":8,"h":[17]}"#, "{}", "[]",
  ])
  func `a hello reply with a cell that does not fit is typed, with no cell`(
    _ cell: String
  ) throws {
    var fields = try Self.fields(Self.full)
    fields["cell"] = try JSONValue(parsing: Array(cell.utf8))

    guard case .reply(.hello(let reply)) = try Self.message(fields) else {
      Issue.record("a hello reply with `cell` \(cell) is typed")
      return
    }
    #expect(reply.cell == nil && reply.terminal == "tern" && reply.bodyLimit == 65_536)
    #expect(reply.kinds?.count == 6 && reply.credits == 2 && reply.columns == 120)
    #expect(reply.otherFields["cell"] == fields["cell"])
  }
}
