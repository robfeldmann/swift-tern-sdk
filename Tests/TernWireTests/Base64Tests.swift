import Testing

@testable import TernWire

/// A blob's base64: a piece of it, which may start and end at any character, and the
/// whole read back, both against a plain encoder written here a character at a time.
struct Base64Tests {
  /// The base64 of `bytes` written the plain way: a character for each 6 bits of the
  /// bytes read as one number, `=` for the bits that are missing.
  static func reference(_ bytes: [UInt8]) -> [UInt8] {
    let alphabet = Array(
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".utf8)
    var text: [UInt8] = []
    var index = 0
    while index < bytes.count {
      let left = bytes.count - index
      var number = Int(bytes[index]) << 16
      if left > 1 {
        number |= Int(bytes[index + 1]) << 8
      }
      if left > 2 {
        number |= Int(bytes[index + 2])
      }
      text.append(alphabet[number >> 18 & 0x3F])
      text.append(alphabet[number >> 12 & 0x3F])
      text.append(left > 1 ? alphabet[number >> 6 & 0x3F] : UInt8(ascii: "="))
      text.append(left > 2 ? alphabet[number & 0x3F] : UInt8(ascii: "="))
      index += 3
    }
    return text
  }

  /// The offsets a piece of a `total`-character encoding is cut at: each side of every
  /// group edge near the start, the middle and the end.
  static func edges(of total: Int) -> [Int] {
    let anchors =
      Array(stride(from: 0, through: 28, by: 4))
      + Array(stride(from: total / 8 * 4, through: total / 8 * 4 + 8, by: 4))
      + Array(stride(from: total - 28, through: total, by: 4))
    return Array(Set(anchors.flatMap { $0 - 2...$0 + 2 }.filter { 0...total ~= $0 }))
      .sorted()
  }

  /// The bytes `0..<count`, so that no two neighbours are alike.
  static func counting(_ count: Int) -> [UInt8] {
    (0..<count).map { UInt8(truncatingIfNeeded: $0 &* 37 &+ $0 / 3) }
  }

  @Test
  func `the plain encoder writes the standard's vectors`() {
    let vectors = ["", "Zg==", "Zm8=", "Zm9v", "Zm9vYg==", "Zm9vYmE=", "Zm9vYmFy"]
    for (count, expected) in vectors.enumerated() {
      let bytes = Array("foobar".utf8.prefix(count))

      #expect(Self.reference(bytes) == Array(expected.utf8), "\(count) bytes")
      #expect(Base64.encode(bytes) == Array(expected.utf8), "\(count) bytes")
    }
  }

  @Test(arguments: 0...10)
  func `every piece of a short blob's base64 is the same slice of the whole`(count: Int) {
    let bytes = Self.counting(count)
    let whole = Self.reference(bytes)

    for start in 0...whole.count {
      for end in start...whole.count {
        var piece: [UInt8] = []
        Base64.append(piece: start, to: end, of: bytes, into: &piece)

        #expect(piece == Array(whole[start..<end]), "\(count) bytes, \(start)..<\(end)")
      }
    }
  }

  @Test(arguments: [301, 302])
  func `a piece of a long blob's base64 cut near group edges is the same slice`(
    count: Int
  ) {
    let bytes = Self.counting(count)
    let whole = Self.reference(bytes)
    let offsets = Self.edges(of: whole.count)

    for start in offsets {
      for end in offsets where end >= start {
        var piece: [UInt8] = []
        Base64.append(piece: start, to: end, of: bytes, into: &piece)

        #expect(piece == Array(whole[start..<end]), "\(count) bytes, \(start)..<\(end)")
      }
    }
  }

  @Test
  func `a piece is appended after what the text already holds`() {
    let bytes = Self.counting(20)
    let whole = Self.reference(bytes)
    var text = Array("head".utf8)
    Base64.append(piece: 3, to: 11, of: bytes, into: &text)
    Base64.append(piece: 11, to: whole.count, of: bytes, into: &text)

    #expect(text == Array("head".utf8) + whole[3...])
  }

  @Test(arguments: [0...20, 255...257, 300...302, 1_000...1_000])
  func `a blob's base64 from the plain encoder reads back as its bytes`(
    counts: ClosedRange<Int>
  ) throws {
    for count in counts {
      let bytes = Self.counting(count)
      let text = Self.reference(bytes)

      #expect(try Base64.decode(text.span) == bytes, "\(count) bytes")
    }
  }

  @Test
  func `every value of the alphabet reads back`() throws {
    let bytes = (0...255).map { UInt8($0) }
    let text = Self.reference(bytes)

    #expect(try Base64.decode(text.span) == bytes)
    #expect(try Base64.decode(Array("+/+/".utf8).span) == [0xFB, 0xFF, 0xBF])
  }

  @Test
  func `padding stands only for bits that are zero`() {
    let alphabet = Array(
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".utf8)
    for (value, character) in alphabet.enumerated() {
      let one = Array("Zm".utf8) + [character, UInt8(ascii: "=")]
      let two = Array("Z".utf8) + [character, UInt8(ascii: "="), UInt8(ascii: "=")]

      let readsOne = (try? Base64.decode(one.span)) != nil
      let readsTwo = (try? Base64.decode(two.span)) != nil

      #expect(readsOne == value.isMultiple(of: 4), "\(value)")
      #expect(readsTwo == value.isMultiple(of: 16), "\(value)")
    }
  }

  @Test(arguments: [
    "Zm9", "Zm9vY", "Zm9vYmF", "Z", "Zm9v====",
    "Zm9!", "Zm!v", "Z!9v", "!m9v", "Zm9v!m9v", "Zm9v Zm9v", "Zm9v\n",
    "Zg==Zm9v", "Zm=vYmFy", "Zm9=YmFy", "=m9vYmFy",
    "Z===", "====", "Zg=A", "Zg=\u{0}", "Zm9=", "Zh==", "Zm9vYh==", "Zm9vYmF=",
    "Zm9vYmFz=", "-_-_",
  ])
  func `text that is not whole padded groups of the alphabet is not read`(text: String) {
    #expect(throws: WireError.invalidBase64) {
      try Base64.decode(Array(text.utf8).span)
    }
  }

  @Test(arguments: [0x00, 0x2A, 0x2C, 0x3A, 0x40, 0x5B, 0x60, 0x7B, 0x80, 0xAB, 0xFF])
  func `a byte that is not in the alphabet is refused wherever it stands`(
    byte: UInt8
  ) {
    let text = Self.reference(Self.counting(75))
    for position in 0..<text.count {
      var changed = text
      changed[position] = byte

      #expect(throws: WireError.invalidBase64, "\(byte) at \(position)") {
        try Base64.decode(changed.span)
      }
    }
  }

  @Test
  func `a padding character before the last group is refused wherever it stands`() {
    let text = Self.reference(Self.counting(75))
    for position in 0..<text.count - 4 {
      var changed = text
      changed[position] = UInt8(ascii: "=")

      #expect(throws: WireError.invalidBase64, "= at \(position)") {
        try Base64.decode(changed.span)
      }
    }
  }
}
