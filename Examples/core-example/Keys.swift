/// A key the program's own reader knows: what a terminal that is not Tern sends as
/// plain bytes once the session is gone.
enum Key {
  case minus
  case plus
  case quit
}

/// The program's key reader: `+` and `=` add, `-` takes away, and `q`, Control-C and
/// Control-D quit. An escape sequence is no key, whatever its bytes are: the reader skips
/// it whole, from `ESC` to its end, even when a read cuts it in two, so the `q` in an
/// arrow key's or a report's text is not a quit.
struct KeyReader {
  /// Where the reader is in the bytes it was given.
  private enum Place {
    /// After `ESC`: the next byte says what kind of sequence this is.
    case escape
    /// Between sequences.
    case ground
    /// Inside a CSI sequence, after `ESC [`, up to its final byte (0x40 to 0x7E).
    case sequence
    /// Inside an OSC, DCS, APC, PM or SOS string, up to ST (`ESC \`) or BEL.
    case string
    /// After an `ESC` inside such a string.
    case stringEscape
  }

  private var place = Place.ground

  /// The keys in `bytes`, in order, which continue where the last call stopped.
  mutating func keys(in bytes: [UInt8]) -> [Key] {
    var keys: [Key] = []
    for byte in bytes {
      switch place {
      case .ground:
        switch byte {
        case 0x1B:
          place = .escape
        case UInt8(ascii: "+"), UInt8(ascii: "="):
          keys.append(.plus)
        case UInt8(ascii: "-"):
          keys.append(.minus)
        case UInt8(ascii: "q"), 0x03, 0x04:
          keys.append(.quit)
        default:
          break
        }
      case .escape:
        switch byte {
        case UInt8(ascii: "["):
          place = .sequence
        case UInt8(ascii: "P"), UInt8(ascii: "]"), UInt8(ascii: "_"), UInt8(ascii: "^"),
          UInt8(ascii: "X"):
          place = .string
        case 0x1B:
          break
        default:
          place = .ground
        }
      case .sequence:
        if byte == 0x1B {
          place = .escape
        } else if (0x40...0x7E).contains(byte) {
          place = .ground
        }
      case .string:
        if byte == 0x07 {
          place = .ground
        } else if byte == 0x1B {
          place = .stringEscape
        }
      case .stringEscape:
        switch byte {
        case UInt8(ascii: "\\"):
          place = .ground
        case 0x1B:
          break
        default:
          place = .string
        }
      }
    }
    return keys
  }
}
