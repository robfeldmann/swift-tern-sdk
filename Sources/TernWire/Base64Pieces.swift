extension Base64 {
  /// How many bytes `count` bytes are as base64, padding included.
  static func encodedCount(of count: Int) -> Int {
    (count + 2) / 3 * 4
  }

  /// Appends the characters `start..<end` of the base64 of `bytes` to `text`, each written
  /// from the 3-byte group that holds it, so no array of the bytes or of the characters
  /// between is made.
  ///
  /// A piece may start and end at any character. The groups it holds whole, which is
  /// nearly all of a long piece, are written in one tight loop; the few characters before
  /// the first whole group and after the last, and any padding, are written one at a
  /// time.
  static func append(
    piece start: Int, to end: Int, of bytes: [UInt8], into text: inout [UInt8]
  ) {
    guard start < end else {
      return
    }
    let table = alphabet
    // The groups from `first` up to `last` lie inside the piece and have all 3 bytes.
    let first = (start + 3) / 4
    let last = min(end / 4, bytes.count / 3)
    text.append(addingCapacity: end - start) { (output: inout OutputSpan<UInt8>) in
      guard first < last else {
        appendCharacters(start..<end, of: bytes, to: &output)
        return
      }
      appendCharacters(start..<first * 4, of: bytes, to: &output)
      var source = first * 3
      for _ in first..<last {
        let one = bytes[source]
        let two = bytes[source + 1]
        let three = bytes[source + 2]
        output.append(table[Int(one >> 2)])
        output.append(table[Int((one & 0x03) << 4 | two >> 4)])
        output.append(table[Int((two & 0x0F) << 2 | three >> 6)])
        output.append(table[Int(three & 0x3F)])
        source += 3
      }
      appendCharacters(last * 4..<end, of: bytes, to: &output)
    }
  }

  /// Appends the characters `indices` of the base64 of `bytes` to `output`, one at a time.
  private static func appendCharacters(
    _ indices: Range<Int>, of bytes: [UInt8], to output: inout OutputSpan<UInt8>
  ) {
    for index in indices {
      output.append(character(at: index, of: bytes))
    }
  }

  /// The character at `index` of the base64 of `bytes`, padding included.
  private static func character(at index: Int, of bytes: [UInt8]) -> UInt8 {
    let group = index / 4 * 3
    let one = bytes[group]
    let two = group + 1 < bytes.count ? bytes[group + 1] : 0
    let three = group + 2 < bytes.count ? bytes[group + 2] : 0
    switch index % 4 {
    case 0:
      return alphabet[Int(one >> 2)]
    case 1:
      return alphabet[Int((one & 0x03) << 4 | two >> 4)]
    case 2:
      guard group + 1 < bytes.count else {
        return padding
      }
      return alphabet[Int((two & 0x0F) << 2 | three >> 6)]
    default:
      guard group + 2 < bytes.count else {
        return padding
      }
      return alphabet[Int(three & 0x3F)]
    }
  }
}
