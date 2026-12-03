extension JSONValue {
  /// How deeply arrays and objects may nest in one body; a deeper body is not read, and
  /// the program gets an `error` event for that message alone.
  ///
  /// The protocol's reference (`operations.md`, "Security and limits") lets a document
  /// nest nodes 64 levels deep, and a node takes two levels in a frame, so a full-depth
  /// frame nests about 131; the rest is room for props. Reading and writing keep no
  /// recursion; comparing recurses a bounded number of levels and keeps its place on a
  /// stack below them; freeing a value still recurses, which needs about 80 KiB at this
  /// depth, well within a thread's stack.
  public static let nestingLimit = 256

  /// Reads a body as JSON (RFC 8259): one value, with whitespace around it.
  ///
  /// A string must be valid UTF-8 and hold no unescaped control character. An escape
  /// holding half a surrogate pair reads as U+FFFD, one UTF-16 unit as the half was, so
  /// the UTF-16 offsets around it still count right. A number too large for a `Double`,
  /// and arrays and objects nested deeper than ``nestingLimit``, are not read.
  public init(parsing body: Span<UInt8>) throws(WireError) {
    var parser = JSONParser()
    self = try parser.document(body)
  }

  /// Reads a body as JSON; see ``init(parsing:)-(Span<UInt8>)``.
  public init(parsing body: [UInt8]) throws(WireError) {
    try self.init(parsing: body.span)
  }

  /// This value written as compact JSON, its objects' keys sorted.
  ///
  /// The C1 control characters (U+0080 to U+009F) are written as escapes, so the body
  /// passes through a parser that takes them as controls, as a Windows ConPTY's does.
  public func encoded() -> [UInt8] {
    var writer = JSONWriter()
    writer.write(self)
    return writer.bytes
  }
}

/// An array or object being read, with what it holds so far: an object waits for the
/// value of `key`, and an array has none. It is changed where it sits on the reader's
/// stack, so adding to it never copies what it holds.
private struct OpenContainer {
  var key: String?
  var elements: [JSONValue] = []
  var fields: [String: JSONValue] = [:]
}

/// A JSON reader over a borrowed body, which keeps the arrays and objects it is inside
/// on a stack of its own rather than by recursion.
private struct JSONParser {
  private static let replacement: Unicode.Scalar = "\u{FFFD}"

  private var index = 0

  private static func digit(_ byte: UInt8) -> Int? {
    guard (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) else {
      return nil
    }
    return Int(byte - UInt8(ascii: "0"))
  }

  mutating func document(_ bytes: Span<UInt8>) throws(WireError) -> JSONValue {
    var open: [OpenContainer] = []
    reading: while true {
      guard var value = try begin(bytes, &open) else {
        continue reading
      }
      // The value is whole: close the containers it completes, up to one waiting for
      // another value.
      while !open.isEmpty {
        skipWhitespace(bytes)
        guard index < bytes.count else {
          throw failure("unexpected end")
        }
        let byte = bytes[index]
        let top = open.count - 1
        if let key = open[top].key {
          open[top].fields[key] = value
          if byte == UInt8(ascii: ",") {
            index += 1
            open[top].key = try self.key(bytes)
            continue reading
          }
          guard byte == UInt8(ascii: "}") else {
            throw failure("expected ',' or '}'")
          }
          index += 1
          value = .object(open.removeLast().fields)
        } else {
          open[top].elements.append(value)
          if byte == UInt8(ascii: ",") {
            index += 1
            continue reading
          }
          guard byte == UInt8(ascii: "]") else {
            throw failure("expected ',' or ']'")
          }
          index += 1
          value = .array(open.removeLast().elements)
        }
      }
      skipWhitespace(bytes)
      guard index == bytes.count else {
        throw failure("unexpected byte after the value")
      }
      return value
    }
  }

  private func failure(_ reason: String) -> WireError {
    .invalidJSON(reason: reason, offset: index)
  }

  private mutating func skipWhitespace(_ bytes: Span<UInt8>) {
    while index < bytes.count {
      switch bytes[index] {
      case 0x20, 0x09, 0x0A, 0x0D:
        index += 1
      default:
        return
      }
    }
  }

  /// Reads the start of a value: a whole scalar or empty array or object, or the opening
  /// of one that holds something, which it pushes on `open`, giving nil.
  private mutating func begin(_ bytes: Span<UInt8>, _ open: inout [OpenContainer])
    throws(WireError) -> JSONValue?
  {
    skipWhitespace(bytes)
    guard index < bytes.count else {
      throw failure("unexpected end")
    }
    switch bytes[index] {
    case UInt8(ascii: "{"):
      try enter(open.count)
      skipWhitespace(bytes)
      if index < bytes.count, bytes[index] == UInt8(ascii: "}") {
        index += 1
        return .object([:])
      }
      open.append(OpenContainer(key: try key(bytes)))
      return nil
    case UInt8(ascii: "["):
      try enter(open.count)
      skipWhitespace(bytes)
      if index < bytes.count, bytes[index] == UInt8(ascii: "]") {
        index += 1
        return .array([])
      }
      open.append(OpenContainer())
      return nil
    case UInt8(ascii: "\""):
      return .string(try string(bytes))
    case UInt8(ascii: "t"):
      try literal("true", bytes)
      return .bool(true)
    case UInt8(ascii: "f"):
      try literal("false", bytes)
      return .bool(false)
    case UInt8(ascii: "n"):
      try literal("null", bytes)
      return .null
    case UInt8(ascii: "-"), UInt8(ascii: "0")...UInt8(ascii: "9"):
      return try number(bytes)
    default:
      throw failure("unexpected byte")
    }
  }

  private mutating func literal(_ word: StaticString, _ bytes: Span<UInt8>)
    throws(WireError)
  {
    let text = word.description.utf8
    guard index + text.count <= bytes.count else {
      throw failure("unexpected end")
    }
    for expected in text {
      guard bytes[index] == expected else {
        throw failure("unexpected byte")
      }
      index += 1
    }
  }

  /// Steps over the `[` or `{` at `index`, inside `depth` containers already.
  private mutating func enter(_ depth: Int) throws(WireError) {
    guard depth < JSONValue.nestingLimit else {
      throw failure("nested deeper than \(JSONValue.nestingLimit)")
    }
    index += 1
  }

  /// Reads an object's key and the `:` after it.
  private mutating func key(_ bytes: Span<UInt8>) throws(WireError) -> String {
    skipWhitespace(bytes)
    guard index < bytes.count, bytes[index] == UInt8(ascii: "\"") else {
      throw failure(index < bytes.count ? "expected a key" : "unexpected end")
    }
    let key = try string(bytes)
    skipWhitespace(bytes)
    guard index < bytes.count, bytes[index] == UInt8(ascii: ":") else {
      throw failure(index < bytes.count ? "expected ':'" : "unexpected end")
    }
    index += 1
    return key
  }

  /// Reads a string whose opening quote is at `index`.
  private mutating func string(_ bytes: Span<UInt8>) throws(WireError) -> String {
    index += 1
    let start = index
    while index < bytes.count {
      switch bytes[index] {
      case UInt8(ascii: "\""):
        let text = try validated(bytes.extracting(start..<index), at: start)
        index += 1
        return text
      case UInt8(ascii: "\\"):
        var buffer: [UInt8] = []
        buffer.reserveCapacity(index - start + 16)
        for offset in start..<index {
          buffer.append(bytes[offset])
        }
        return try escapedString(bytes, buffer: buffer, start: start)
      case 0x00..<0x20:
        throw failure("control character in a string")
      default:
        index += 1
      }
    }
    throw failure("unexpected end")
  }

  /// Reads the rest of a string from its first escape at `index`, after `buffer`.
  private mutating func escapedString(
    _ bytes: Span<UInt8>, buffer: consuming [UInt8], start: Int
  ) throws(WireError) -> String {
    var buffer = buffer
    while index < bytes.count {
      let byte = bytes[index]
      switch byte {
      case UInt8(ascii: "\""):
        index += 1
        guard let text = String(validating: buffer, as: UTF8.self) else {
          throw WireError.invalidJSON(reason: "invalid UTF-8 in a string", offset: start)
        }
        return text
      case UInt8(ascii: "\\"):
        try escape(bytes, into: &buffer)
      case 0x00..<0x20:
        throw failure("control character in a string")
      default:
        buffer.append(byte)
        index += 1
      }
    }
    throw failure("unexpected end")
  }

  private func validated(_ bytes: Span<UInt8>, at start: Int) throws(WireError) -> String
  {
    do {
      return String(copying: try UTF8Span(validating: bytes))
    } catch {
      throw WireError.invalidJSON(
        reason: "invalid UTF-8 in a string", offset: start + error.byteOffsets.lowerBound)
    }
  }

  /// Reads the escape whose backslash is at `index` into `buffer` as UTF-8.
  private mutating func escape(_ bytes: Span<UInt8>, into buffer: inout [UInt8])
    throws(WireError)
  {
    guard index + 1 < bytes.count else {
      throw failure("unexpected end")
    }
    let letter = bytes[index + 1]
    let simple: UInt8? =
      switch letter {
      case UInt8(ascii: "\""): UInt8(ascii: "\"")
      case UInt8(ascii: "\\"): UInt8(ascii: "\\")
      case UInt8(ascii: "/"): UInt8(ascii: "/")
      case UInt8(ascii: "b"): 0x08
      case UInt8(ascii: "f"): 0x0C
      case UInt8(ascii: "n"): 0x0A
      case UInt8(ascii: "r"): 0x0D
      case UInt8(ascii: "t"): 0x09
      default: nil
      }
    if let simple {
      buffer.append(simple)
      index += 2
      return
    }
    guard letter == UInt8(ascii: "u") else {
      throw failure("invalid escape")
    }
    let first = try hexUnit(bytes)
    var scalar = Unicode.Scalar(first) ?? Self.replacement
    if (0xD800...0xDBFF).contains(first), index + 1 < bytes.count,
      bytes[index] == UInt8(ascii: "\\"), bytes[index + 1] == UInt8(ascii: "u")
    {
      // A high surrogate pairs with a low one escaped right after it; any other escape
      // after it is read on its own.
      let next = index
      let second = try hexUnit(bytes)
      if (0xDC00...0xDFFF).contains(second) {
        scalar =
          Unicode.Scalar(0x10000 + ((first - 0xD800) << 10) + (second - 0xDC00))
          ?? Self.replacement
      } else {
        index = next
      }
    }
    buffer.append(contentsOf: scalar.utf8)
  }

  /// Reads `\uXXXX` at `index` as a UTF-16 code unit.
  private mutating func hexUnit(_ bytes: Span<UInt8>) throws(WireError) -> UInt32 {
    guard index + 6 <= bytes.count else {
      throw failure("unexpected end")
    }
    var unit: UInt32 = 0
    for offset in 2..<6 {
      let byte = bytes[index + offset]
      let digit: UInt8
      switch byte {
      case UInt8(ascii: "0")...UInt8(ascii: "9"):
        digit = byte - UInt8(ascii: "0")
      case UInt8(ascii: "a")...UInt8(ascii: "f"):
        digit = byte - UInt8(ascii: "a") + 10
      case UInt8(ascii: "A")...UInt8(ascii: "F"):
        digit = byte - UInt8(ascii: "A") + 10
      default:
        throw failure("invalid escape")
      }
      unit = unit << 4 | UInt32(digit)
    }
    index += 6
    return unit
  }

  private mutating func number(_ bytes: Span<UInt8>) throws(WireError) -> JSONValue {
    let start = index
    let negative = bytes[index] == UInt8(ascii: "-")
    if negative {
      index += 1
    }
    var integer = 0
    var fits = true
    let digitsStart = index
    while index < bytes.count, let digit = Self.digit(bytes[index]) {
      if fits {
        let shifted = integer.multipliedReportingOverflow(by: 10)
        let next =
          negative
          ? shifted.partialValue.subtractingReportingOverflow(digit)
          : shifted.partialValue.addingReportingOverflow(digit)
        fits = !shifted.overflow && !next.overflow
        integer = next.partialValue
      }
      index += 1
    }
    guard index > digitsStart else {
      throw failure("expected a digit")
    }
    guard bytes[digitsStart] != UInt8(ascii: "0") || index == digitsStart + 1 else {
      throw WireError.invalidJSON(reason: "leading zero", offset: digitsStart)
    }
    var whole = true
    if index < bytes.count, bytes[index] == UInt8(ascii: ".") {
      whole = false
      index += 1
      try digits(bytes)
    }
    if index < bytes.count,
      bytes[index] == UInt8(ascii: "e") || bytes[index] == UInt8(ascii: "E")
    {
      whole = false
      index += 1
      if index < bytes.count,
        bytes[index] == UInt8(ascii: "+") || bytes[index] == UInt8(ascii: "-")
      {
        index += 1
      }
      try digits(bytes)
    }
    if whole, fits {
      return .integer(integer)
    }
    guard let utf8 = try? UTF8Span(validating: bytes.extracting(start..<index)),
      let value = Double(String(copying: utf8)), value.isFinite
    else {
      throw WireError.invalidJSON(reason: "number out of range", offset: start)
    }
    return .number(value)
  }

  private mutating func digits(_ bytes: Span<UInt8>) throws(WireError) {
    let first = index
    while index < bytes.count, Self.digit(bytes[index]) != nil {
      index += 1
    }
    guard index > first else {
      throw failure("expected a digit")
    }
  }
}

/// What a writer has still to write, last first.
private enum Pending {
  /// One byte: a comma, or the end of an array or object.
  case byte(UInt8)
  /// An object's key and the `:` after it.
  case key(String)
  /// A value.
  case value(JSONValue)
}

/// A compact JSON writer, which keeps what it has still to write on a stack of its own
/// rather than by recursion.
private struct JSONWriter {
  private static let hexDigits = Array("0123456789abcdef".utf8)

  private(set) var bytes: [UInt8] = []

  mutating func write(_ value: JSONValue) {
    var pending: [Pending] = [.value(value)]
    while let next = pending.popLast() {
      switch next {
      case .byte(let byte):
        bytes.append(byte)
      case .key(let key):
        write(key)
        bytes.append(UInt8(ascii: ":"))
      case .value(let value):
        write(value, then: &pending)
      }
    }
  }

  /// Writes a scalar, or the start of an array or object with what it holds pushed on
  /// `pending`.
  private mutating func write(_ value: JSONValue, then pending: inout [Pending]) {
    switch value {
    case .array(let elements):
      bytes.append(UInt8(ascii: "["))
      pending.append(.byte(UInt8(ascii: "]")))
      for offset in elements.indices.reversed() {
        pending.append(.value(elements[offset]))
        if offset > 0 {
          pending.append(.byte(UInt8(ascii: ",")))
        }
      }
    case .bool(let flag):
      bytes.append(contentsOf: (flag ? "true" : "false").utf8)
    case .integer(let integer):
      bytes.append(contentsOf: String(integer).utf8)
    case .null:
      bytes.append(contentsOf: "null".utf8)
    case .number(let number):
      bytes.append(contentsOf: (number.isFinite ? number.description : "null").utf8)
    case .object(let fields):
      bytes.append(UInt8(ascii: "{"))
      pending.append(.byte(UInt8(ascii: "}")))
      let keys = fields.keys.sorted()
      for offset in keys.indices.reversed() {
        if let field = fields[keys[offset]] {
          pending.append(.value(field))
        }
        pending.append(.key(keys[offset]))
        if offset > 0 {
          pending.append(.byte(UInt8(ascii: ",")))
        }
      }
    case .string(let text):
      write(text)
    }
  }

  private mutating func write(_ text: String) {
    bytes.append(UInt8(ascii: "\""))
    // A lead byte 0xC2 waits for its continuation: 0x80 to 0x9F make a C1 control.
    var leadC2 = false
    for byte in text.utf8 {
      if leadC2 {
        leadC2 = false
        if byte < 0xA0 {
          writeUnicodeEscape(byte)
        } else {
          bytes.append(0xC2)
          bytes.append(byte)
        }
        continue
      }
      switch byte {
      case UInt8(ascii: "\""):
        bytes.append(contentsOf: #"\""#.utf8)
      case UInt8(ascii: "\\"):
        bytes.append(contentsOf: #"\\"#.utf8)
      case 0x08:
        bytes.append(contentsOf: #"\b"#.utf8)
      case 0x09:
        bytes.append(contentsOf: #"\t"#.utf8)
      case 0x0A:
        bytes.append(contentsOf: #"\n"#.utf8)
      case 0x0C:
        bytes.append(contentsOf: #"\f"#.utf8)
      case 0x0D:
        bytes.append(contentsOf: #"\r"#.utf8)
      case 0x00..<0x20:
        writeUnicodeEscape(byte)
      case 0xC2:
        leadC2 = true
      default:
        bytes.append(byte)
      }
    }
    bytes.append(UInt8(ascii: "\""))
  }

  private mutating func writeUnicodeEscape(_ unit: UInt8) {
    bytes.append(contentsOf: #"\u00"#.utf8)
    bytes.append(Self.hexDigits[Int(unit >> 4)])
    bytes.append(Self.hexDigits[Int(unit & 0x0F)])
  }
}
