/// Reads the bytes a terminal sends a program that are not the protocol's, as the Rust
/// SDK's `keys::Decoder` and the `OSC 5522` split of its `input::Parser` read them: keys
/// (legacy xterm input, kitty's `CSI <code>[;<mods>] u`, bracketed paste) and clipboard
/// packets, each as it completes.
///
/// Feed it what ``/TernWire/TerminalStreamDecoder`` passes through, in pieces of any
/// size. A sequence that is not yet decided (an `ESC` that may begin a key, a partial
/// `CSI`, a UTF-8 character not yet whole) is held until more bytes decide it or the
/// owner's timer calls ``flush()``: the owner keeps a short timer, started after a feed
/// that leaves ``hasPending`` true, since the Escape key arrives as such a prefix.
///
/// A paste ends only at its end marker, and a clipboard packet only at its terminator, so
/// ``flush()`` leaves both held. A clipboard packet whose bytes before its terminator
/// number more than 32 MiB when a feed ends inside it is dropped, up to its terminator,
/// as the Rust SDK's parser drops a message of that size.
struct KeyDecoder {
  /// Takes `OSC 5522` packets out of the bytes, passing every other byte on.
  private var splitter = ClipboardSplitter()
  /// Reads the bytes the splitter passes on.
  private var keys = KeyParser()

  /// Whether bytes are held that ``flush()`` would decide: an undecided prefix. A paste
  /// being collected, or a clipboard packet not yet ended, is not.
  var hasPending: Bool {
    splitter.isUndecided || keys.isUndecided
  }

  /// A decoder with nothing held.
  init() {}

  /// Reads more bytes, giving the keys and clipboard packets they complete, in order.
  mutating func feed(_ bytes: Span<UInt8>) -> [TerminalInput] {
    var inputs: [TerminalInput] = []
    splitter.feed(bytes, keys: &keys, into: &inputs)
    return inputs
  }

  /// Reads more bytes; see ``feed(_:)-(Span<UInt8>)``.
  mutating func feed(_ bytes: [UInt8]) -> [TerminalInput] {
    feed(bytes.span)
  }

  /// Decides what is held: a lone `ESC` is the Escape key, and an incomplete sequence is
  /// dropped. A paste in progress and a clipboard packet not yet ended keep waiting.
  mutating func flush() -> [TerminalInput] {
    var inputs: [TerminalInput] = []
    splitter.release(keys: &keys, into: &inputs)
    keys.flush(into: &inputs)
    return inputs
  }
}

extension Key {
  /// The name of a key that has none of its own and only types: kitty's key code 0, which
  /// a terminal sends with the text typed when no key code is known for it.
  static let unidentifiedName = "unidentified"
}

extension Array where Element == UInt8 {
  /// Appends a copy of the borrowed bytes, growing as `append` does.
  fileprivate mutating func append(copying bytes: Span<UInt8>) {
    let added = bytes.count
    if count + added > capacity {
      reserveCapacity(Swift.max(count + added, 2 * capacity))
    }
    append(addingCapacity: added) { (output: inout OutputSpan<UInt8>) in
      var index = 0
      while index < added {
        output.append(bytes[index])
        index += 1
      }
    }
  }
}

/// What the byte `ESC` begins in the bytes `KeyDecoder` reads.
private enum Sequences {
  static let escape: UInt8 = 0x1b
  /// The start of a bracketed paste, `ESC [ 200 ~`.
  static let pasteStart = Array("\u{1B}[200~".utf8)
  /// The end of a bracketed paste, `ESC [ 201 ~`.
  static let pasteEnd = Array("\u{1B}[201~".utf8)
  /// The start of a clipboard packet, `ESC ] 5522 ;`.
  static let clipboardStart = Array("\u{1B}]5522;".utf8)
  /// A clipboard packet's size, from its `ESC`, above which a feed that ends inside it
  /// drops it.
  static let packetLimit = 32 << 20

  /// Whether `bytes` holds `pattern` at `index`.
  static func matches(_ pattern: [UInt8], in bytes: Span<UInt8>, at index: Int) -> Bool {
    guard index + pattern.count <= bytes.count else {
      return false
    }
    var offset = 0
    while offset < pattern.count {
      if bytes[index + offset] != pattern[offset] {
        return false
      }
      offset += 1
    }
    return true
  }

  /// Whether the bytes from `index` to the end are a proper prefix of `pattern`.
  static func isProperPrefix(
    of pattern: [UInt8], in bytes: Span<UInt8>, from index: Int
  ) -> Bool {
    let length = bytes.count - index
    guard length < pattern.count else {
      return false
    }
    var offset = 0
    while offset < length {
      if bytes[index + offset] != pattern[offset] {
        return false
      }
      offset += 1
    }
    return true
  }

  /// The first index at or after `index` of `byte`, or the end.
  static func first(_ byte: UInt8, in bytes: Span<UInt8>, from index: Int) -> Int {
    var at = index
    while at < bytes.count, bytes[at] != byte {
      at += 1
    }
    return at
  }

  /// The first index at or after `index` where `pattern` begins, if any.
  static func find(_ pattern: [UInt8], in bytes: Span<UInt8>, from index: Int) -> Int? {
    var at = first(escape, in: bytes, from: index)
    while at < bytes.count {
      if matches(pattern, in: bytes, at: at) {
        return at
      }
      at = first(escape, in: bytes, from: at + 1)
    }
    return nil
  }

  /// The length of the longest proper prefix of `pattern` that the bytes from `index` end
  /// with.
  static func partialSuffix(of pattern: [UInt8], in bytes: Span<UInt8>, from index: Int)
    -> Int
  {
    var length = Swift.min(pattern.count - 1, bytes.count - index)
    while length > 0 {
      var offset = 0
      while offset < length, bytes[bytes.count - length + offset] == pattern[offset] {
        offset += 1
      }
      if offset == length {
        return length
      }
      length -= 1
    }
    return 0
  }
}

/// The first stage: it takes `OSC 5522` clipboard packets out of the bytes and passes
/// every other byte to the key parser, as the Rust SDK's `input::Parser` does. A
/// bracketed paste's bytes pass through unexamined, so a pasted packet is pasted text.
private struct ClipboardSplitter {
  enum Mode {
    /// Inside a clipboard packet.
    case packet
    /// Inside a bracketed paste.
    case paste
    /// Inside a clipboard packet dropped for its size.
    case skipping
    /// Between packets.
    case text
  }

  var mode = Mode.text
  /// In text, a prefix of `ESC [ 200 ~` or `ESC ] 5522 ;` that more bytes decide; in a
  /// paste, what has arrived of its end marker; in a packet, its bytes after `5522;` so
  /// far; while skipping, an `ESC` that may begin the terminator.
  var held: [UInt8] = []

  /// Whether bytes are held that ``release(keys:into:)`` would pass on.
  var isUndecided: Bool {
    mode == .text && !held.isEmpty
  }

  /// The index of the terminator (`BEL`, or `ESC \`) at or after `index`, and its length.
  private static func terminator(
    in bytes: Span<UInt8>, from index: Int
  ) -> (at: Int, length: Int)? {
    var at = index
    while at < bytes.count {
      if bytes[at] == 0x07 {
        return (at, 1)
      }
      if bytes[at] == Sequences.escape, at + 1 < bytes.count, bytes[at + 1] == 0x5c {
        return (at, 2)
      }
      at += 1
    }
    return nil
  }

  mutating func feed(
    _ bytes: Span<UInt8>, keys: inout KeyParser, into inputs: inout [TerminalInput]
  ) {
    if (mode == .text || mode == .paste) && !held.isEmpty {
      var joined = held
      held = []
      joined.append(copying: bytes)
      process(joined.span, keys: &keys, into: &inputs)
    } else {
      process(bytes, keys: &keys, into: &inputs)
    }
  }

  /// Passes an undecided prefix on as the bytes it is.
  mutating func release(keys: inout KeyParser, into inputs: inout [TerminalInput]) {
    guard isUndecided else {
      return
    }
    let released = held
    held = []
    keys.feed(released.span, into: &inputs)
  }

  private mutating func process(
    _ bytes: Span<UInt8>, keys: inout KeyParser, into inputs: inout [TerminalInput]
  ) {
    let count = bytes.count
    var index = 0
    // The bytes before `passed` have gone to the key parser, or into a packet.
    var passed = 0
    // The bytes from `heldFrom` are held, to be decided by what follows.
    var heldFrom = count
    scan: while index < count {
      switch mode {
      case .text:
        let escape = Sequences.first(Sequences.escape, in: bytes, from: index)
        guard escape < count else {
          break scan
        }
        if Sequences.matches(Sequences.pasteStart, in: bytes, at: escape) {
          index = escape + Sequences.pasteStart.count
          mode = .paste
        } else if Sequences.matches(Sequences.clipboardStart, in: bytes, at: escape) {
          keys.feed(bytes.extracting(passed..<escape), into: &inputs)
          index = escape + Sequences.clipboardStart.count
          passed = index
          held = []
          mode = .packet
        } else if Sequences.isProperPrefix(
          of: Sequences.pasteStart, in: bytes, from: escape)
          || Sequences.isProperPrefix(
            of: Sequences.clipboardStart, in: bytes, from: escape)
        {
          heldFrom = escape
          break scan
        } else {
          index = escape + 1
        }
      case .paste:
        if let end = Sequences.find(Sequences.pasteEnd, in: bytes, from: index) {
          index = end + Sequences.pasteEnd.count
          mode = .text
        } else {
          heldFrom =
            count
            - Sequences.partialSuffix(of: Sequences.pasteEnd, in: bytes, from: index)
          break scan
        }
      case .packet, .skipping:
        if held.last == Sequences.escape, bytes[index] == 0x5c {
          held.removeLast()
          if mode == .packet {
            inputs.append(.clipboard(ClipboardPacket(payload: held)))
          }
          held = []
          index += 1
          passed = index
          mode = .text
        } else if let end = Self.terminator(in: bytes, from: index) {
          if mode == .packet {
            held.append(copying: bytes.extracting(index..<end.at))
            inputs.append(.clipboard(ClipboardPacket(payload: held)))
          }
          held = []
          index = end.at + end.length
          passed = index
          mode = .text
        } else {
          if mode == .packet {
            held.append(copying: bytes.extracting(index..<count))
            if Sequences.clipboardStart.count + held.count > Sequences.packetLimit {
              mode = .skipping
            }
          }
          if mode == .skipping {
            held = bytes[count - 1] == Sequences.escape ? [Sequences.escape] : []
          }
          passed = count
          break scan
        }
      }
    }
    if passed < heldFrom {
      keys.feed(bytes.extracting(passed..<heldFrom), into: &inputs)
    }
    if heldFrom < count {
      held = []
      held.append(copying: bytes.extracting(heldFrom..<count))
    }
  }
}

/// What decoding the start of the held bytes gave.
private enum Step {
  /// This many bytes were consumed, giving maybe a key.
  case took(Int, Key?)
  /// Not decidable yet.
  case wait
}

/// The second stage: it turns the bytes the splitter passes on into keys, as the Rust
/// SDK's `keys::Decoder` does.
private struct KeyParser {
  /// Bytes of an undecided sequence.
  var buffer: [UInt8] = []
  /// Whether a paste is being collected.
  var isPasting = false
  /// The text of the paste in progress.
  var paste: [UInt8] = []

  /// Whether bytes are held that ``flush(into:)`` would decide.
  var isUndecided: Bool {
    !buffer.isEmpty && !isPasting
  }

  mutating func feed(_ bytes: Span<UInt8>, into inputs: inout [TerminalInput]) {
    buffer.append(copying: bytes)
    run(flush: false, into: &inputs)
  }

  mutating func flush(into inputs: inout [TerminalInput]) {
    run(flush: true, into: &inputs)
  }

  /// Decodes as much of the buffer as it can.
  private mutating func run(flush: Bool, into inputs: inout [TerminalInput]) {
    var data: [UInt8] = []
    swap(&data, &buffer)
    let count = data.count
    var at = 0
    reading: while at < count {
      if isPasting {
        let rest = data.span
        if let end = Sequences.find(Sequences.pasteEnd, in: rest, from: at) {
          paste.append(copying: rest.extracting(at..<end))
          at = end + Sequences.pasteEnd.count
          // swiftlint:disable:next optional_data_string_conversion
          let text = String(decoding: paste, as: UTF8.self)
          paste = []
          isPasting = false
          inputs.append(.key(Key(name: "paste", text: text)))
          continue reading
        }
        let hold = Sequences.partialSuffix(of: Sequences.pasteEnd, in: rest, from: at)
        paste.append(copying: rest.extracting(at..<(count - hold)))
        at = count - hold
        break reading
      }
      switch KeyReading.decode(data.span, at: at, flush: flush) {
      case .wait:
        break reading
      case .took(let length, let key):
        if Sequences.matches(Sequences.pasteStart, in: data.span, at: at),
          length == Sequences.pasteStart.count
        {
          isPasting = true
        }
        at += length
        if let key {
          inputs.append(.key(key))
        }
      }
    }
    data.removeSubrange(..<at)
    buffer = data
  }
}

/// The reading of one key at the start of some bytes.
private enum KeyReading {
  /// Decodes one key at `at` in the bytes, which are not all read.
  static func decode(_ bytes: Span<UInt8>, at: Int, flush: Bool) -> Step {
    let first = bytes[at]
    if first == Sequences.escape {
      return escape(bytes, at: at, flush: flush)
    }
    if first < 0x20 || first == 0x7f {
      return .took(1, control(first))
    }
    guard let (length, scalar) = utf8(bytes, at: at, flush: flush) else {
      return .wait
    }
    return .took(length, scalar.map(printable))
  }

  /// A control character's key.
  private static func control(_ byte: UInt8) -> Key {
    switch byte {
    case 0x0d, 0x0a:
      return Key(name: "enter")
    case 0x09:
      return Key(name: "tab")
    case 0x7f:
      return Key(name: "backspace")
    case 0x08:
      return Key(name: "backspace", modifiers: .control)
    case 0x1b:
      return Key(name: "escape")
    case 0x00:
      return Key(name: "space", modifiers: .control)
    case 0x01...0x1a:
      return Key(
        name: String(Unicode.Scalar(UInt8(ascii: "a") + byte - 1)), modifiers: .control)
    case 0x1c:
      return Key(name: "\\", modifiers: .control)
    case 0x1d:
      return Key(name: "]", modifiers: .control)
    case 0x1e:
      return Key(name: "^", modifiers: .control)
    default:
      return Key(name: "_", modifiers: .control)
    }
  }

  /// A typed character's key.
  private static func printable(_ scalar: Unicode.Scalar) -> Key {
    if scalar == " " {
      return Key(name: "space", text: " ")
    }
    let lower = scalar.properties.lowercaseMapping
    let isUpper = !lower.unicodeScalars.elementsEqual(CollectionOfOne(scalar))
    return Key(name: lower, text: String(scalar), modifiers: isUpper ? .shift : [])
  }

  /// One UTF-8 character at `at`: its length and the character (nil for an invalid
  /// byte), or nil when it is incomplete.
  private static func utf8(
    _ bytes: Span<UInt8>, at: Int, flush: Bool
  ) -> (length: Int, scalar: Unicode.Scalar?)? {
    let lead = bytes[at]
    let length: Int
    switch lead {
    case 0x00...0x7f:
      return (1, Unicode.Scalar(lead))
    case 0xc0...0xdf:
      length = 2
    case 0xe0...0xef:
      length = 3
    case 0xf0...0xf7:
      length = 4
    default:
      return (1, nil)
    }
    let available = bytes.count - at
    guard available >= length else {
      return flush ? (available, nil) : nil
    }
    // The range the second byte must be in, and the bits of the lead.
    var low: UInt8 = 0x80
    var high: UInt8 = 0xbf
    var bits: UInt32
    switch length {
    case 2:
      bits = UInt32(lead & 0x1f)
      if lead < 0xc2 {
        return (1, nil)
      }
    case 3:
      bits = UInt32(lead & 0x0f)
      if lead == 0xe0 {
        low = 0xa0
      } else if lead == 0xed {
        high = 0x9f
      }
    default:
      bits = UInt32(lead & 0x07)
      if lead == 0xf0 {
        low = 0x90
      } else if lead == 0xf4 {
        high = 0x8f
      } else if lead > 0xf4 {
        return (1, nil)
      }
    }
    var offset = 1
    while offset < length {
      let byte = bytes[at + offset]
      let valid =
        offset == 1 ? (byte >= low && byte <= high) : (byte >= 0x80 && byte <= 0xbf)
      guard valid else {
        return (1, nil)
      }
      bits = bits << 6 | UInt32(byte & 0x3f)
      offset += 1
    }
    return (length, Unicode.Scalar(bits))
  }

  /// `key` with Alt held and no text: the key after an `ESC`.
  private static func alt(_ key: Key) -> Key {
    var key = key
    key.modifiers.insert(.option)
    key.text = nil
    return key
  }

  /// A sequence starting with `ESC`.
  private static func escape(_ bytes: Span<UInt8>, at: Int, flush: Bool) -> Step {
    let available = bytes.count - at
    guard available > 1 else {
      return flush ? .took(1, Key(name: "escape")) : .wait
    }
    switch bytes[at + 1] {
    case 0x5b:
      return csi(bytes, at: at, flush: flush)
    case 0x4f:
      guard available > 2 else {
        return flush ? .took(2, nil) : .wait
      }
      return .took(3, ss3(bytes[at + 2]))
    case Sequences.escape:
      guard case .took(let length, let key) = escape(bytes, at: at + 1, flush: flush)
      else {
        return .wait
      }
      return .took(length + 1, key.map(alt))
    default:
      guard case .took(let length, let key) = decode(bytes, at: at + 1, flush: flush)
      else {
        return .wait
      }
      return .took(length + 1, key.map(alt))
    }
  }

  /// An SS3 key (`ESC O <c>`).
  private static func ss3(_ byte: UInt8) -> Key? {
    let name: String
    switch byte {
    case UInt8(ascii: "A"): name = "up"
    case UInt8(ascii: "B"): name = "down"
    case UInt8(ascii: "C"): name = "right"
    case UInt8(ascii: "D"): name = "left"
    case UInt8(ascii: "H"): name = "home"
    case UInt8(ascii: "F"): name = "end"
    case UInt8(ascii: "E"): name = "begin"
    case UInt8(ascii: "P"): name = "f1"
    case UInt8(ascii: "Q"): name = "f2"
    case UInt8(ascii: "R"): name = "f3"
    case UInt8(ascii: "S"): name = "f4"
    case UInt8(ascii: "M"): name = "enter"
    default: return nil
    }
    return Key(name: name)
  }

  /// A CSI sequence (`ESC [ … final`).
  private static func csi(_ bytes: Span<UInt8>, at: Int, flush: Bool) -> Step {
    var end = at + 2
    while end < bytes.count {
      let byte = bytes[end]
      switch byte {
      case 0x20...0x3f:
        end += 1
      case 0x40...0x7e:
        return .took(
          end + 1 - at, csiKey(bytes.extracting((at + 2)..<end), final: byte))
      default:
        return .took(end - at, nil)
      }
    }
    return flush ? .took(bytes.count - at, nil) : .wait
  }

  /// The number `bytes[range]` writes: digits, with a leading `+` allowed, empty as 0;
  /// nil if it is anything else or does not fit 32 bits.
  private static func number(_ bytes: Span<UInt8>) -> UInt32? {
    var index = 0
    if !bytes.isEmpty, bytes[0] == UInt8(ascii: "+") {
      index = 1
      if bytes.count == 1 {
        return nil
      }
    }
    var value: UInt64 = 0
    while index < bytes.count {
      let digit = bytes[index] &- UInt8(ascii: "0")
      guard digit < 10 else {
        return nil
      }
      value = value * 10 + UInt64(digit)
      if value > UInt64(UInt32.max) {
        return nil
      }
      index += 1
    }
    return UInt32(value)
  }

  /// Parses `a;b:c;d` into numeric fields, each a list of its `:` parts; empty when a
  /// part is not a number.
  private static func fields(_ params: Span<UInt8>) -> [[UInt32]] {
    var fields: [[UInt32]] = []
    var parts: [UInt32] = []
    var start = 0
    var index = 0
    while index <= params.count {
      if index == params.count || params[index] == 0x3a || params[index] == 0x3b {
        guard let value = number(params.extracting(start..<index)) else {
          return []
        }
        parts.append(value)
        if index == params.count || params[index] == 0x3b {
          fields.append(parts)
          parts = []
        }
        start = index + 1
      }
      index += 1
    }
    return fields
  }

  /// `key` with the modifiers of xterm's parameter `parameter` (1 and the bits).
  private static func with(_ key: Key, modifiers parameter: UInt32) -> Key {
    let bits = parameter > 0 ? parameter - 1 : 0
    var key = key
    key.modifiers.formUnion(Key.Modifiers(rawValue: UInt8(bits & 0x0f)))
    if bits & 32 != 0 {
      key.modifiers.insert(.command)
    }
    return key
  }

  /// The key of a CSI sequence with parameters `params` and final byte `final`.
  private static func csiKey(_ params: Span<UInt8>, final: UInt8) -> Key? {
    if !params.isEmpty {
      switch params[0] {
      case UInt8(ascii: "?"), UInt8(ascii: "<"), UInt8(ascii: ">"), UInt8(ascii: "="):
        return nil
      default:
        break
      }
    }
    let numbers = fields(params)
    guard !numbers.isEmpty else {
      return nil
    }
    func number(_ index: Int) -> UInt32 {
      numbers.count > index ? numbers[index][0] : 0
    }
    let modifiers = Swift.max(number(1), 1)
    let name: String
    switch final {
    case UInt8(ascii: "A"): name = "up"
    case UInt8(ascii: "B"): name = "down"
    case UInt8(ascii: "C"): name = "right"
    case UInt8(ascii: "D"): name = "left"
    case UInt8(ascii: "H"): name = "home"
    case UInt8(ascii: "F"): name = "end"
    case UInt8(ascii: "E"): name = "begin"
    case UInt8(ascii: "P"): name = "f1"
    case UInt8(ascii: "Q"): name = "f2"
    case UInt8(ascii: "R"): name = "f3"
    case UInt8(ascii: "S"): name = "f4"
    case UInt8(ascii: "Z"):
      return with(Key(name: "tab", modifiers: .shift), modifiers: modifiers)
    case UInt8(ascii: "~"):
      return tilde(number(0)).map { with(Key(name: $0), modifiers: modifiers) }
    case UInt8(ascii: "u"):
      return kitty(numbers)
    default:
      return nil
    }
    return with(Key(name: name), modifiers: modifiers)
  }

  /// The name of a `CSI <n> ~` key.
  private static func tilde(_ number: UInt32) -> String? {
    switch number {
    case 1, 7: "home"
    case 2: "insert"
    case 3: "delete"
    case 4, 8: "end"
    case 5: "page_up"
    case 6: "page_down"
    case 11: "f1"
    case 12: "f2"
    case 13: "f3"
    case 14: "f4"
    case 15: "f5"
    case 17: "f6"
    case 18: "f7"
    case 19: "f8"
    case 20: "f9"
    case 21: "f10"
    case 23: "f11"
    case 24: "f12"
    case 25: "f13"
    case 26: "f14"
    case 28: "f15"
    case 29: "menu"
    case 31: "f17"
    case 32: "f18"
    case 33: "f19"
    case 34: "f20"
    default: nil
    }
  }

  /// A kitty `CSI code[:alt…][;mods[:event]][;text] u` key.
  ///
  /// Where the Rust SDK names a key after a control character (code 0 to 0x1f but the
  /// named keys), or after F1 to F12 for the codes 57_364 to 57_375, which kitty's table
  /// does not give, this reads no key, as the TypeScript SDK does. Code 0 with text is a
  /// key that only types. A text field that is empty or zero is no text field.
  private static func kitty(_ fields: [[UInt32]]) -> Key? {
    let code = fields[0][0]
    let modifiers = Swift.max(fields.count > 1 ? fields[1][0] : 1, 1)
    // Event type 3 is a release, which is never delivered.
    if fields.count > 1, fields[1].count > 1, fields[1][1] == 3 {
      return nil
    }
    let text = fields.count > 2 && fields[2] != [0] ? fields[2] : []
    func named(_ name: String) -> Key {
      with(Key(name: name), modifiers: modifiers)
    }
    let key: Key
    switch code {
    case 27: key = named("escape")
    case 13: key = named("enter")
    case 9: key = named("tab")
    case 127, 8: key = named("backspace")
    case 32: key = named("space")
    case 0:
      guard !text.isEmpty else {
        return nil
      }
      key = named(Key.unidentifiedName)
    case 1..<32:
      return nil
    case 57_358: key = named("caps_lock")
    case 57_359: key = named("scroll_lock")
    case 57_360: key = named("num_lock")
    case 57_361: key = named("print_screen")
    case 57_362: key = named("pause")
    case 57_363: key = named("menu")
    case 57_376...57_398: key = named("f\(code - 57_376 + 13)")
    case 57_399...57_427:
      guard let name = keypad(code) else {
        return nil
      }
      key = named(name)
    // Unmapped functional keys, media keys and lone modifiers are not delivered.
    case 57_344...63_743:
      return nil
    default:
      guard let scalar = Unicode.Scalar(code) else {
        return nil
      }
      key = named(scalar.properties.lowercaseMapping)
    }
    let typed = withText(key, text: text, code: code)
    return code == 0 && typed.text == nil ? nil : typed
  }

  /// Adds the text a kitty key types: its text field, or for a printable key without
  /// Control, Alt or Meta, the (shifted) character.
  private static func withText(_ key: Key, text: [UInt32], code: UInt32) -> Key {
    var key = key
    if !key.modifiers.isDisjoint(with: [.control, .option, .command]) {
      return key
    }
    if !text.isEmpty {
      var typed = String.UnicodeScalarView()
      for point in text {
        if let scalar = Unicode.Scalar(point) {
          typed.append(scalar)
        }
      }
      if !typed.isEmpty {
        key.text = String(typed)
      }
      return key
    }
    if key.name == "space" {
      key.text = " "
    } else if key.name.unicodeScalars.count == 1 && code >= 0x20 {
      key.text = key.modifiers.contains(.shift) ? key.name.uppercased() : key.name
    }
    return key
  }

  /// The character or name a keypad key stands for.
  private static func keypad(_ code: UInt32) -> String? {
    switch code {
    case 57_399: "0"
    case 57_400: "1"
    case 57_401: "2"
    case 57_402: "3"
    case 57_403: "4"
    case 57_404: "5"
    case 57_405: "6"
    case 57_406: "7"
    case 57_407: "8"
    case 57_408: "9"
    case 57_409: "."
    case 57_410: "/"
    case 57_411: "*"
    case 57_412: "-"
    case 57_413: "+"
    case 57_414: "enter"
    case 57_415: "="
    case 57_416: ","
    case 57_417: "left"
    case 57_418: "right"
    case 57_419: "up"
    case 57_420: "down"
    case 57_421: "page_up"
    case 57_422: "page_down"
    case 57_423: "home"
    case 57_424: "end"
    case 57_425: "insert"
    case 57_426: "delete"
    case 57_427: "begin"
    default: nil
    }
  }
}
