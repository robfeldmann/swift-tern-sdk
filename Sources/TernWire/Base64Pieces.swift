extension Base64 {
  /// How many bytes `count` bytes are as base64, padding included.
  static func encodedCount(of count: Int) -> Int {
    (count + 2) / 3 * 4
  }

  /// Appends the characters `start..<end` of the base64 of `bytes` to `text`, each written
  /// from the 3-byte group that holds it, so no array of the bytes or of the characters
  /// between is made.
  static func append(
    piece start: Int, to end: Int, of bytes: [UInt8], into text: inout [UInt8]
  ) {
    var index = start
    while index < end {
      let group = index / 4 * 3
      let first = bytes[group]
      let second = group + 1 < bytes.count ? bytes[group + 1] : 0
      let third = group + 2 < bytes.count ? bytes[group + 2] : 0
      let characters = (
        character(first >> 2),
        character((first & 0x03) << 4 | second >> 4),
        group + 1 < bytes.count ? character((second & 0x0F) << 2 | third >> 6) : 0x3D,
        group + 2 < bytes.count ? character(third & 0x3F) : 0x3D
      )
      var offset = index % 4
      while offset < 4, index < end {
        switch offset {
        case 0: text.append(characters.0)
        case 1: text.append(characters.1)
        case 2: text.append(characters.2)
        default: text.append(characters.3)
        }
        offset += 1
        index += 1
      }
    }
  }

  /// The character of the alphabet for the 6-bit `value`.
  private static func character(_ value: UInt8) -> UInt8 {
    switch value {
    case 0..<26:
      UInt8(ascii: "A") + value
    case 26..<52:
      UInt8(ascii: "a") + value - 26
    case 52..<62:
      UInt8(ascii: "0") + value - 52
    case 62:
      UInt8(ascii: "+")
    default:
      UInt8(ascii: "/")
    }
  }
}
