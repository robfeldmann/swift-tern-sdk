import CustomDump
import Foundation
import TernWire
import Testing

@Suite(.timeLimit(.minutes(1)))
struct JSONValueTests {
  private static func parse(_ text: String) throws(WireError) -> JSONValue {
    try JSONValue(parsing: Array(text.utf8))
  }

  private static func text(_ value: JSONValue) -> String {
    String(validating: value.encoded(), as: UTF8.self) ?? "not UTF-8"
  }

  private static func onThread(
    stackKiB: Int, _ work: @escaping @Sendable () -> Bool
  ) async -> Bool {
    await withCheckedContinuation { continuation in
      let thread = Thread {
        continuation.resume(returning: work())
      }
      thread.stackSize = stackKiB * 1_024
      thread.start()
    }
  }

  @Test
  func `a body reads into the values it spells`() throws {
    let value = try Self.parse(
      #" { "a" : [ 1 , -2.5 , true , false , null , "x" ] , "b" : { } , "c" : [ ] } "#)

    expectNoDifference(
      value,
      .object([
        "a": .array([.integer(1), .number(-2.5), .bool(true), .bool(false), .null, "x"]),
        "b": .object([:]),
        "c": .array([]),
      ]))
  }

  @Test
  func `a string's escapes read as the characters they name`() throws {
    let value = try Self.parse(#""\"\\\/\b\f\n\r\t\u00e9\ud83d\ude00""#)

    #expect(value == .string("\"\\/\u{08}\u{0C}\n\r\té😀"))
  }

  @Test
  func `numbers read as integers when written as integers within range`() throws {
    #expect(try Self.parse("0") == .integer(0))
    #expect(try Self.parse("-0") == .integer(0))
    #expect(try Self.parse("-12") == .integer(-12))
    #expect(try Self.parse("9223372036854775807") == .integer(.max))
    #expect(try Self.parse("-9223372036854775808") == .integer(.min))
    #expect(try Self.parse("9223372036854775808") == .number(9_223_372_036_854_775_808))
    #expect(try Self.parse("1.0") == .number(1))
    #expect(try Self.parse("1e3") == .number(1_000))
    #expect(try Self.parse("-2.5E-3") == .number(-0.0025))
  }

  @Test
  func `a value is written compact with its keys sorted`() {
    let value: JSONValue = [
      "b": [1, 2.5, true, nil], "a": "x", "c": [:], "d": .number(1_000),
      "e": .number(.nan),
    ]

    #expect(
      Self.text(value) == #"{"a":"x","b":[1,2.5,true,null],"c":{},"d":1000.0,"e":null}"#)
  }

  @Test
  func `a string is written with its controls escaped and the rest as it is`() {
    let value = JSONValue.string("\"\\/\u{08}\u{0C}\n\r\t\u{01}\u{1F}é😀\u{7F}")

    #expect(Self.text(value) == #""\"\\/\b\f\n\r\t\u0001\u001fé😀\#u{7F}""#)
  }

  @Test
  func `C1 controls are written as escapes so a ConPTY passes them`() {
    let value = JSONValue.string("a\u{80}b\u{9C}c\u{9F}d\u{A0}e")

    #expect(Self.text(value) == #""a\u0080b\u009cc\u009fd\#u{A0}e""#)
  }

  @Test(arguments: [
    #"{"a":[1,-2.5,1e300,true,null,"é\u0001"],"b":{"c":{}},"d":-9223372036854775808}"#,
    #""\u0080\u009c\u2028""#,
    "1.5e-7",
  ])
  func `a written value reads back equal`(text: String) throws {
    let value = try Self.parse(text)

    #expect(try JSONValue(parsing: value.encoded()) == value)
  }

  @Test(arguments: [
    ("", WireError.invalidJSON(reason: "unexpected end", offset: 0)),
    ("[1,]", .invalidJSON(reason: "unexpected byte", offset: 3)),
    (#"{"a" 1}"#, .invalidJSON(reason: "expected ':'", offset: 5)),
    ("{1:2}", .invalidJSON(reason: "expected a key", offset: 1)),
    ("[1 2]", .invalidJSON(reason: "expected ',' or ']'", offset: 3)),
    ("01", .invalidJSON(reason: "leading zero", offset: 0)),
    ("1.", .invalidJSON(reason: "expected a digit", offset: 2)),
    ("-", .invalidJSON(reason: "expected a digit", offset: 1)),
    ("1e999", .invalidJSON(reason: "number out of range", offset: 0)),
    ("t", .invalidJSON(reason: "unexpected end", offset: 0)),
    ("nul!", .invalidJSON(reason: "unexpected byte", offset: 3)),
    ("[] []", .invalidJSON(reason: "unexpected byte after the value", offset: 3)),
    ("\"a\u{01}\"", .invalidJSON(reason: "control character in a string", offset: 2)),
    (#""\x""#, .invalidJSON(reason: "invalid escape", offset: 1)),
    (#""\u12g4""#, .invalidJSON(reason: "invalid escape", offset: 1)),
    ("\"abc", .invalidJSON(reason: "unexpected end", offset: 4)),
  ])
  func `a body that is not JSON is not read`(text: String, error: WireError) {
    #expect(throws: error) {
      try Self.parse(text)
    }
  }

  @Test
  func `a string that is not UTF-8 is not read`() {
    #expect(throws: WireError.invalidJSON(reason: "invalid UTF-8 in a string", offset: 2))
    {
      try JSONValue(parsing: [0x22, 0x61, 0xFF, 0x22])
    }
    #expect(throws: WireError.invalidJSON(reason: "invalid UTF-8 in a string", offset: 1))
    {
      try JSONValue(parsing: [0x22, 0x5C, 0x6E, 0xC3, 0x22])
    }
  }

  @Test(arguments: [
    (#""\ud800""#, "\u{FFFD}"),
    (#""\ud800\u0041""#, "\u{FFFD}A"),
    (#""\ud800x""#, "\u{FFFD}x"),
    (#""\udc00""#, "\u{FFFD}"),
    (#""\ude01\ud83d""#, "\u{FFFD}\u{FFFD}"),
    (#""\ud83d\ud83d\ude00""#, "\u{FFFD}😀"),
  ])
  func `an unpaired surrogate escape reads as one replacement character`(
    text: String, expected: String
  ) throws {
    #expect(try Self.parse(text) == .string(expected))
  }

  @Test
  func `nesting deeper than the limit is not read`() throws {
    let limit = JSONValue.nestingLimit
    let deepest =
      String(repeating: "[", count: limit) + String(repeating: "]", count: limit)
    let deeper = "[" + deepest + "]"

    #expect(limit == 256)
    _ = try Self.parse(deepest)
    #expect(throws: WireError.invalidJSON(reason: "nested deeper than 256", offset: 256))
    {
      try Self.parse(deeper)
    }
  }

  @Test
  func `the deepest tree the reference allows reads and writes back`() throws {
    // 64 nodes in one `add`, under a surface's root and `main`, the leaf an `input`
    // whose `decor` nests two levels more.
    var node = Node(
      id: "leaf", kind: .input, props: ["decor": [["from": 0, "to": 1, "s": "hl"]]])
    for level in 0..<63 {
      node = Node(id: "n\(level)", kind: .col, children: [node])
    }
    let frame = ProgramMessage.frame(
      Frame(
        surface: "s1", sequence: 1,
        operations: [.add(id: node.id, parent: "main", before: nil, node: node)]))

    #expect(
      try ProgramMessage(verb: "f", parameters: [], body: frame.encodedBody()) == frame)
  }

  // An exit test starts a process of its own, which iOS does not allow.
  #if !os(iOS)
    @Test
    func `a body as deep as the limit is read, walked and freed on a quarter of a stack`()
      async
    {
      // The smallest stack a secondary thread, or a Swift concurrency thread, gets by
      // default is Apple's, 512 KiB (`Thread.stackSize`'s documentation); Windows's is
      // 1 MiB, what an executable reserves unless it asks for more, and glibc's is 8 MiB,
      // the `RLIMIT_STACK` soft limit. 128 KiB is a quarter of Apple's.
      //
      // A stack too small ends the process, on every platform, so the work runs in a
      // process of its own: an overflow fails this test, and the run goes on.
      await #expect(processExitsWith: .success) {
        let passed = await Self.onThread(stackKiB: 128) {
          let limit = JSONValue.nestingLimit
          let arrays = Array(
            (String(repeating: "[", count: limit) + String(repeating: "]", count: limit))
              .utf8)
          // Each node nests two levels; a frame's object, its ops and the op take three.
          var tree = Node(id: "leaf", kind: .text)
          for level in 0..<((limit - 3) / 2 - 1) {
            tree = Node(id: "n\(level)", kind: .col, children: [tree])
          }
          let frame = ProgramMessage.frame(
            Frame(
              surface: "s1", sequence: 1,
              operations: [.add(id: tree.id, parent: "main", before: nil, node: tree)]))
          let body = frame.encodedBody()

          guard let value = try? JSONValue(parsing: arrays),
            let again = try? JSONValue(parsing: value.encoded()),
            let read = try? ProgramMessage(verb: "f", parameters: [], body: body)
          else {
            return false
          }
          return value == again && read == frame && read.encodedBody() == body
        }
        if !passed {
          exit(EXIT_FAILURE)
        }
      }
    }
  #endif

  @Test
  func `of two keys alike the last wins`() throws {
    #expect(try Self.parse(#"{"a":1,"a":2}"#) == ["a": 2])
  }

  @Test
  func `equal values hash alike, objects built in two key orders included`() {
    let keys = (0..<40).map { "k\($0)" }
    // Two dictionaries of one set of keys, filled in opposite orders and of different
    // capacities, keep their keys in different orders.
    var forward = [String: JSONValue]()
    for (index, key) in keys.enumerated() {
      forward[key] = [.integer(index), ["x": .number(-0.0)]]
    }
    var backward = [String: JSONValue](minimumCapacity: 400)
    for (index, key) in keys.enumerated().reversed() {
      backward[key] = [.integer(index), ["x": .number(0)]]
    }
    let pairs: [(JSONValue, JSONValue)] = [
      (.object(forward), .object(backward)),
      (["a": .object(forward), "b": "é"], ["b": "e\u{301}", "a": .object(backward)]),
      ([.object(forward), nil, true], [.object(backward), nil, true]),
    ]

    #expect(Array(forward.keys) != Array(backward.keys))
    for (one, other) in pairs {
      #expect(one == other)
      #expect(one.hashValue == other.hashValue)
    }
    #expect(Set<JSONValue>([.integer(2), .number(2), 2, "2"]).count == 3)
  }

  // An exit test starts a process of its own, which iOS does not allow.
  #if !os(iOS)
    @Test
    func `a value nested 100,000 deep hashes on a quarter of a stack`() async {
      // A stack too small ends the process, so the work runs in a process of its own.
      await #expect(processExitsWith: .success) {
        let passed = await Self.onThread(stackKiB: 128) {
          func nested() -> JSONValue {
            var value: JSONValue = ["leaf": 1]
            for _ in 0..<100_000 {
              value = [value]
            }
            return value
          }
          // Freed a level at a time: freeing a value whole recurses as deep as it nests.
          func free(_ value: inout JSONValue) {
            while case .array(let elements) = value, let inner = elements.first {
              value = inner
            }
          }
          var one = nested()
          var other = nested()
          let alike = one.hashValue == other.hashValue
          free(&one)
          free(&other)
          return alike
        }
        if !passed {
          exit(EXIT_FAILURE)
        }
      }
    }
  #endif
}
