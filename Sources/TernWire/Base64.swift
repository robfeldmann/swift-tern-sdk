/// Standard base64 (RFC 4648, `+` and `/`, `=` padding, no line breaks), as a blob's body
/// carries its bytes.
enum Base64 {
  /// The 64 characters that stand for the values 0 to 63, in order.
  static let alphabet = Array(
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".utf8)

  /// The character that pads the last group.
  static let padding = UInt8(ascii: "=")

  /// The value of each of the 256 bytes as a character: 0 to 63 for a character of the
  /// alphabet, ``invalid`` for any other, padding included.
  private static let values: [UInt8] = {
    var values = [UInt8](repeating: invalid, count: 256)
    for (value, character) in alphabet.enumerated() {
      values[Int(character)] = UInt8(value)
    }
    return values
  }()

  /// What ``values`` holds for a byte that is not in the alphabet; no value has its top
  /// bit set, so one test of the bits of a whole group finds any such byte.
  private static let invalid: UInt8 = 0xFF

  /// Decodes `text`; anything but whole, padded groups of the alphabet is not base64.
  ///
  /// The groups before the last are decoded in one tight loop: only the last may be
  /// padded.
  static func decode(_ text: Span<UInt8>) throws(WireError) -> [UInt8] {
    guard text.count.isMultiple(of: 4) else {
      throw WireError.invalidBase64
    }
    let groups = text.count / 4
    guard groups > 0 else {
      return []
    }
    return try [UInt8](capacity: groups * 3) { output throws(WireError) in
      try decodeGroups(of: text, into: &output)
    }
  }

  /// Appends the bytes of the whole, padded groups of `text`, which is not empty, to
  /// `output`.
  private static func decodeGroups(
    of text: Span<UInt8>, into output: inout OutputSpan<UInt8>
  ) throws(WireError) {
    let values = values
    let groups = text.count / 4
    var group = 0
    while group < groups - 1 {
      let index = group * 4
      let first = values[Int(text[index])]
      let second = values[Int(text[index + 1])]
      let third = values[Int(text[index + 2])]
      let fourth = values[Int(text[index + 3])]
      guard (first | second | third | fourth) & 0x80 == 0 else {
        throw WireError.invalidBase64
      }
      output.append(first << 2 | second >> 4)
      output.append(second << 4 | third >> 2)
      output.append(third << 6 | fourth)
      group += 1
    }
    let index = group * 4
    let first = values[Int(text[index])]
    let second = values[Int(text[index + 1])]
    guard (first | second) & 0x80 == 0 else {
      throw WireError.invalidBase64
    }
    output.append(first << 2 | second >> 4)
    if text[index + 2] == padding {
      guard text[index + 3] == padding, second & 0x0F == 0 else {
        throw WireError.invalidBase64
      }
      return
    }
    let third = values[Int(text[index + 2])]
    guard third & 0x80 == 0 else {
      throw WireError.invalidBase64
    }
    output.append(second << 4 | third >> 2)
    if text[index + 3] == padding {
      guard third & 0x03 == 0 else {
        throw WireError.invalidBase64
      }
      return
    }
    let fourth = values[Int(text[index + 3])]
    guard fourth & 0x80 == 0 else {
      throw WireError.invalidBase64
    }
    output.append(third << 6 | fourth)
  }

  /// Encodes `bytes` with padding.
  static func encode(_ bytes: [UInt8]) -> [UInt8] {
    var text: [UInt8] = []
    text.reserveCapacity((bytes.count + 2) / 3 * 4)
    var index = 0
    while index < bytes.count {
      let first = bytes[index]
      let second = index + 1 < bytes.count ? bytes[index + 1] : 0
      let third = index + 2 < bytes.count ? bytes[index + 2] : 0
      text.append(alphabet[Int(first >> 2)])
      text.append(alphabet[Int((first & 0x03) << 4 | second >> 4)])
      text.append(
        index + 1 < bytes.count
          ? alphabet[Int((second & 0x0F) << 2 | third >> 6)] : padding)
      text.append(index + 2 < bytes.count ? alphabet[Int(third & 0x3F)] : padding)
      index += 3
    }
    return text
  }

  private static func value(_ character: UInt8) throws(WireError) -> UInt8 {
    switch character {
    case UInt8(ascii: "A")...UInt8(ascii: "Z"):
      character - UInt8(ascii: "A")
    case UInt8(ascii: "a")...UInt8(ascii: "z"):
      character - UInt8(ascii: "a") + 26
    case UInt8(ascii: "0")...UInt8(ascii: "9"):
      character - UInt8(ascii: "0") + 52
    case UInt8(ascii: "+"):
      62
    case UInt8(ascii: "/"):
      63
    default:
      throw WireError.invalidBase64
    }
  }
}

extension Array where Element == UInt8 {
  /// A copy of the borrowed bytes.
  init(copying bytes: Span<UInt8>) {
    self.init()
    reserveCapacity(bytes.count)
    for index in bytes.indices {
      append(bytes[index])
    }
  }
}
