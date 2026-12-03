/// Standard base64 (RFC 4648, `+` and `/`, `=` padding, no line breaks), as a blob's body
/// carries its bytes.
enum Base64 {
  private static let alphabet = Array(
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".utf8)

  /// Decodes `text`; anything but whole, padded groups of the alphabet is not base64.
  static func decode(_ text: Span<UInt8>) throws(WireError) -> [UInt8] {
    guard text.count.isMultiple(of: 4) else {
      throw WireError.invalidBase64
    }
    var bytes: [UInt8] = []
    bytes.reserveCapacity(text.count / 4 * 3)
    var group = 0
    while group < text.count {
      let last = group + 4 == text.count
      let first = try value(text[group])
      let second = try value(text[group + 1])
      bytes.append(first << 2 | second >> 4)
      if last, text[group + 2] == UInt8(ascii: "=") {
        guard text[group + 3] == UInt8(ascii: "="), second & 0x0F == 0 else {
          throw WireError.invalidBase64
        }
        return bytes
      }
      let third = try value(text[group + 2])
      bytes.append(second << 4 | third >> 2)
      if last, text[group + 3] == UInt8(ascii: "=") {
        guard third & 0x03 == 0 else {
          throw WireError.invalidBase64
        }
        return bytes
      }
      let fourth = try value(text[group + 3])
      bytes.append(third << 6 | fourth)
      group += 4
    }
    return bytes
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
        index + 1 < bytes.count ? alphabet[Int((second & 0x0F) << 2 | third >> 6)] : 0x3D)
      text.append(index + 2 < bytes.count ? alphabet[Int(third & 0x3F)] : 0x3D)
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
