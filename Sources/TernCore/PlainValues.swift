import TernWire

extension JSONValue {
  /// The string, or nil for another value.
  var stringValue: String? {
    guard case .string(let text) = self else {
      return nil
    }
    return text
  }

  /// The number as a double, an integer included, or nil for another value.
  var numberValue: Double? {
    switch self {
    case .integer(let integer): Double(integer)
    case .number(let number): number
    default: nil
    }
  }

  /// The elements of an array, or nil for another value.
  var arrayValue: [Self]? {  // swiftlint:disable:this discouraged_optional_collection
    guard case .array(let elements) = self else {
      return nil
    }
    return elements
  }

  /// Whether the value is a string or a number.
  var isStringOrNumber: Bool {
    switch self {
    case .string, .integer, .number: true
    default: false
    }
  }

  /// The value as text: a string as it is, spans joined, a number as `serde_json` writes
  /// it and a boolean as `true` or `false`; anything else is empty.
  var shown: String {
    switch self {
    case .string(let text): text
    case .array(let spans): PlainText.spansText(spans)
    case .integer(let integer): String(integer)
    case .number(let number): DecimalText.scientific(number, plusSign: false)
    case .bool(let flag): flag ? "true" : "false"
    default: ""
    }
  }

  /// A number as a JavaScript program prints it (`72`, `0.6`), or the value as text.
  var shownAsNumber: String {
    numberValue.map(DecimalText.display) ?? shown
  }

  /// Whether two optional values are both absent or the same JSON, scalar for scalar.
  static func areIdentical(_ left: Self?, _ right: Self?) -> Bool {
    switch (left, right) {
    case (nil, nil): true
    case (let left?, let right?): left.isIdentical(to: right)
    default: false
    }
  }

  /// The member of an object named `name`, scalar for scalar, or nil for any other value
  /// or a name the object lacks.
  func member(_ name: String) -> Self? {
    guard case .object(let fields) = self else {
      return nil
    }
    return fields.value(named: name)
  }

  /// The member named `name`, or `null` where `member(_:)` is nil: what indexing a
  /// `serde_json::Value` by a name gives.
  func field(_ name: String) -> Self {
    member(name) ?? .null
  }

  /// Whether the value is the string `text`.
  func isString(_ text: String) -> Bool {
    stringValue.map { $0.hasSameScalars(as: text) } ?? false
  }
}

extension Dictionary where Key == String, Value == JSONValue {
  /// A prop read as text, a string or spans joined, left out when empty.
  func textProp(_ name: String) -> String? {
    let text: String
    switch value(named: name) {
    case .string(let string)?: text = string
    case .array(let spans)?: text = PlainText.spansText(spans)
    default: return nil
    }
    return text.isEmpty ? nil : text
  }

  /// A prop that is a string.
  func stringProp(_ name: String) -> String? {
    value(named: name)?.stringValue
  }

  /// A prop that is a number.
  func numberProp(_ name: String) -> Double? {
    value(named: name)?.numberValue
  }

  /// A prop that is an array, or an empty one.
  func listProp(_ name: String) -> [JSONValue] {
    value(named: name)?.arrayValue ?? []
  }

  /// Whether a prop is `true`.
  func isTrue(_ name: String) -> Bool {
    if case .bool(true)? = value(named: name) {
      return true
    }
    return false
  }
}

extension Unicode.Scalar {
  /// Whether Unicode's `White_Space` property holds, as Rust's `char::is_whitespace`.
  var isPlainWhitespace: Bool {
    switch value {
    case 0x09...0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F,
      0x205F, 0x3000:
      true
    default:
      false
    }
  }
}

extension String {
  /// The number of Unicode scalars: what Rust's `chars().count()` counts.
  var scalarCount: Int {
    unicodeScalars.count
  }

  /// The text without the whitespace that ends it.
  func trimmingEnd() -> String {
    var end = unicodeScalars.endIndex
    while end > unicodeScalars.startIndex {
      let before = unicodeScalars.index(before: end)
      guard unicodeScalars[before].isPlainWhitespace else {
        break
      }
      end = before
    }
    return String(Substring(unicodeScalars[..<end]))
  }

  /// The text without the whitespace that begins and ends it.
  func trimmed() -> String {
    var start = unicodeScalars.startIndex
    while start < unicodeScalars.endIndex, unicodeScalars[start].isPlainWhitespace {
      start = unicodeScalars.index(after: start)
    }
    return String(Substring(unicodeScalars[start...])).trimmingEnd()
  }

  /// The text split at each `\n`, the empty text giving one empty line. A `\r` before a
  /// `\n` stays, though Swift reads the pair as one character.
  func splitAtNewlines() -> [String] {
    utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false).map {
      String(Substring($0))
    }
  }
}
