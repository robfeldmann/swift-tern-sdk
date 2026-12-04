/// A key the program's own reader knows: what a terminal that is not Tern sends as
/// plain bytes once the session is gone. No other byte is a key, so an escape sequence
/// the terminal sends is ignored.
enum Key {
  case minus
  case plus
  case quit

  /// The key a byte is, if it is one: `+` and `=` add, `-` takes away, and `q`,
  /// Control-C and Control-D quit.
  init?(byte: UInt8) {
    switch byte {
    case UInt8(ascii: "+"), UInt8(ascii: "="):
      self = .plus
    case UInt8(ascii: "-"):
      self = .minus
    case UInt8(ascii: "q"), 0x03, 0x04:
      self = .quit
    default:
      return nil
    }
  }
}
