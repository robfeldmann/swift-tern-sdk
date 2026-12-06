import CustomDump
import TernWire
import Testing

@testable import TernSDK

/// The tests of the four SDKs on their key decoders, which the vector lines do not
/// restate: the Go regressions at every split, the flush boundaries, the doctest of the
/// Rust decoder, the Python regressions, and the Go example that puts the input parser in
/// front of the decoder.
@Suite(.timeLimit(.minutes(1)))
struct KeyDecoderPortTests {
  private static func key(
    _ name: String, text: String? = nil, _ modifiers: Key.Modifiers = []
  ) -> Key {
    Key(name: name, text: text, modifiers: modifiers)
  }

  private static func keys(_ inputs: [TerminalInput]) -> [Key] {
    inputs.compactMap { input in
      if case .key(let key) = input {
        return key
      }
      return nil
    }
  }

  /// What the decoder gives for `first` then `second`, then a flush.
  private static func decode(_ first: [UInt8], _ second: [UInt8]) -> [Key] {
    var decoder = KeyDecoder()
    var inputs = decoder.feed(first)
    inputs += decoder.feed(second)
    inputs += decoder.flush()
    return keys(inputs)
  }

  @Test
  func `Control, CSI, SS3 and kitty keys decode the same cut at any byte, then flushed`()
  {
    let cases: [(name: String, input: String, want: [Key])] = [
      (
        "controls", "\u{08}\u{7F}\u{1B}\u{1B}\r",
        [
          Self.key("backspace", .control), Self.key("backspace"),
          Self.key("enter", .option),
        ]
      ),
      (
        "modified tab", "\u{1B}[1;13Z",
        [Self.key("tab", [.shift, .control, .command])]
      ),
      ("menu", "\u{1B}[29~", [Self.key("menu")]),
      // The Go decoder reads parameters after `ESC O`; the decoder here follows Rust,
      // which drops `ESC O 1` and reads the rest as typed characters.
      (
        "modified SS3", "\u{1B}O1;5A\u{1B}O1;2R",
        [
          Self.key(";", text: ";"), Self.key("5", text: "5"),
          Self.key("a", text: "A", .shift), Self.key(";", text: ";"),
          Self.key("2", text: "2"), Self.key("r", text: "R", .shift),
        ]
      ),
      // The Go decoder names the shifted character of a key's alternates; the decoder
      // here follows Rust, which names the key by its own code.
      (
        "shifted symbols", "\u{1B}[61;2u\u{1B}[49:64;2u",
        [Self.key("=", text: "=", .shift), Self.key("1", text: "1", .shift)]
      ),
      // The Go decoder keeps the text of a key with Control held; Rust drops it.
      (
        "reported text", "\u{1B}[97;5;98:99u\u{1B}[97;2;65u",
        [Self.key("a", .control), Self.key("a", text: "A", .shift)]
      ),
      (
        "unknown functional codes",
        "\u{1B}[57344u\u{1B}[57441;2u\u{1B}[55296u\u{1B}[1114112u", []
      ),
      // A kitty release and a private mode report are dropped; the decoder here follows
      // Rust in reading the other two as the keys they spell, an arrow with its event
      // type ignored and F3 with modifier 40.
      (
        "releases and reports", "\u{1B}[97;1:3u\u{1B}[1;1:3A\u{1B}[?9u\u{1B}[12;40R",
        [Self.key("up"), Self.key("f3", [.shift, .option, .control, .command])]
      ),
      (
        "unicode", "\u{1F600}\u{754C}\u{E9}",
        [
          Self.key("\u{1F600}", text: "\u{1F600}"),
          Self.key("\u{754C}", text: "\u{754C}"),
          Self.key("\u{E9}", text: "\u{E9}"),
        ]
      ),
    ]
    for (name, input, want) in cases {
      let bytes = Array(input.utf8)
      for split in 0...bytes.count {
        expectNoDifference(
          Self.decode(Array(bytes[..<split]), Array(bytes[split...])), want,
          "\(name), split \(split)")
      }
    }
  }

  @Test
  func `an incomplete sequence is dropped by a flush, and the next key decodes`() {
    for prefix in [
      [UInt8]([0x1B, 0x5B]), [0x1B, 0x4F], Array("\u{1B}[1;5".utf8), [0xC3],
    ] {
      var decoder = KeyDecoder()
      var inputs = decoder.feed(prefix)
      inputs += decoder.flush()
      #expect(inputs.isEmpty, "incomplete \(prefix) produced \(inputs)")
      #expect(!decoder.hasPending)
      expectNoDifference(
        Self.keys(decoder.feed([0x71])), [Self.key("q", text: "q")], "after \(prefix)")
    }
  }

  @Test
  func
    `a paste cut anywhere in its end marker waits through a flush, then comes out whole`()
  {
    let pasteOff = Array("\u{1B}[201~".utf8)
    for split in 0..<pasteOff.count {
      var decoder = KeyDecoder()
      let prefix = Array("\u{1B}[200~\u{1F600}".utf8) + pasteOff[..<split]
      var inputs = decoder.feed(prefix)
      inputs += decoder.flush()
      #expect(inputs.isEmpty, "paste split \(split) flushed \(inputs)")
      expectNoDifference(
        Self.keys(decoder.feed(Array(pasteOff[split...]))),
        [Self.key("paste", text: "\u{1F600}")], "paste split \(split)")
    }
  }

  @Test
  func `a Control and right arrow sequence is the chord ctrl+right`() {
    // The Rust decoder's doctest: `ESC [ 1 ; 5 C` is Control and the right arrow.
    var decoder = KeyDecoder()
    let got = Self.keys(decoder.feed(Array("\u{1B}[1;5C".utf8)))
    #expect(got.count == 1)
    #expect(got.first?.matches("ctrl+right") == true)
  }

  @Test
  func
    `unknown kitty functional codes are no key and no text, and the text after them is`()
  {
    var decoder = KeyDecoder()
    #expect(decoder.feed(Array("\u{1B}[57364u\u{1B}[63743u".utf8)).isEmpty)
    expectNoDifference(
      Self.keys(decoder.feed(Array("\u{1F600}\u{754C}".utf8))),
      [
        Self.key("\u{1F600}", text: "\u{1F600}"), Self.key("\u{754C}", text: "\u{754C}"),
      ])
  }

  @Test(arguments: ["[1;5", "O"])
  func `an incomplete key sequence drops on a flush, and the next key is read`(
    suffix: String
  ) {
    var decoder = KeyDecoder()
    #expect(decoder.feed(Array(("\u{1B}" + suffix).utf8)).isEmpty)
    #expect(decoder.flush().isEmpty)
    expectNoDifference(
      Self.keys(decoder.feed(Array("x".utf8))), [Self.key("x", text: "x")])
  }

  @Test
  func `the protocol's messages come out between the keys the decoder names`() {
    // The Go example: the input parser takes a message out of the keys, and the key
    // decoder names the keys on either side of it.
    var stream = TerminalStreamDecoder()
    var decoder = KeyDecoder()
    let input = Array(
      "a\u{1B}_tsp;e;{\"ev\":\"ack\",\"sf\":\"s1\",\"s\":3}\u{1B}\\\u{1B}[1;5C".utf8)
    var lines: [String] = []
    for item in stream.feed(input) {
      switch item {
      case .bytes(let bytes):
        for key in Self.keys(decoder.feed(bytes)) {
          lines.append("key \(key)")
        }
      case .message(.event(.ack(let ack))):
        lines.append("ack \(ack.sequence)")
      default:
        lines.append("other \(item)")
      }
    }
    expectNoDifference(lines, ["key a", "ack 3", "key ctrl+right"])
  }
}
