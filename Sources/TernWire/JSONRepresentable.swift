/// A value that travels as JSON: a node, a frame operation, a message's body or an
/// event.
///
/// Reading a value and writing it back gives equal JSON. A type keeps the fields it does
/// not read in its `otherFields`, and reads a collection field that is absent as empty.
public protocol JSONRepresentable: Equatable, Sendable {
  /// The value as JSON, with the fields it kept.
  var json: JSONValue { get }

  /// Reads the value from JSON, keeping what it does not read.
  init(json: JSONValue) throws(WireError)
}

/// Reads an object's fields one by one, leaving the ones it does not take.
///
/// A field that holds what its absence means (`null`, or an empty array or object where
/// a collection goes) is read as absent and left among the others, so writing the value
/// back gives the field as it arrived.
struct FieldReader {
  /// The fields not taken yet.
  private(set) var others: [String: JSONValue]

  /// Reads `json` as an object; `field` names it in an error.
  init(_ json: JSONValue, field: String) throws(WireError) {
    guard case .object(let fields) = json else {
      throw WireError.malformed(field: field, expected: "an object")
    }
    others = fields
  }

  private static func elements<T>(
    of value: JSONValue, _ key: String, _ expected: String,
    _ element: (JSONValue) throws(WireError) -> T?
  ) throws(WireError) -> [T] {
    guard case .array(let values) = value else {
      throw WireError.malformed(field: key, expected: expected)
    }
    var result: [T] = []
    result.reserveCapacity(values.count)
    for value in values {
      guard let read = try element(value) else {
        throw WireError.malformed(field: key, expected: expected)
      }
      result.append(read)
    }
    return result
  }

  /// Takes `key`'s value, or leaves a `null` and gives nil.
  private mutating func take(_ key: String) -> JSONValue? {
    guard let value = others[key], value != .null else {
      return nil
    }
    others[key] = nil
    return value
  }

  private mutating func take<T>(
    _ key: String, _ expected: String, _ read: (JSONValue) throws(WireError) -> T?
  ) throws(WireError) -> T? {
    guard let value = take(key) else {
      return nil
    }
    guard let result = try read(value) else {
      throw WireError.malformed(field: key, expected: expected)
    }
    return result
  }

  private func required<T>(_ value: T?, _ key: String, _ expected: String)
    throws(WireError) -> T
  {
    guard let value else {
      throw WireError.malformed(field: key, expected: expected)
    }
    return value
  }

  /// Takes a field that holds any JSON value, `null` included.
  mutating func optionalValue(_ key: String) -> JSONValue? {
    others.removeValue(forKey: key)
  }

  /// Takes `key`'s value when `read` understands it, else leaves it among the others
  /// (so it is written back as it arrived) and gives nil: a value of another type is
  /// the program's, not an error.
  mutating func tolerant<T>(_ key: String, _ read: (JSONValue) -> T?) -> T? {
    guard let value = others[key], let result = read(value) else {
      return nil
    }
    others[key] = nil
    return result
  }

  mutating func optionalString(_ key: String) throws(WireError) -> String? {
    try take(key, "a string", JSONValue.readString)
  }

  mutating func string(_ key: String) throws(WireError) -> String {
    try required(optionalString(key), key, "a string")
  }

  mutating func optionalInteger(_ key: String) throws(WireError) -> Int? {
    try take(key, "an integer", JSONValue.readInteger)
  }

  mutating func integer(_ key: String) throws(WireError) -> Int {
    try required(optionalInteger(key), key, "an integer")
  }

  mutating func optionalNumber(_ key: String) throws(WireError) -> Double? {
    try take(key, "a number", JSONValue.readNumber)
  }

  mutating func number(_ key: String) throws(WireError) -> Double {
    try required(optionalNumber(key), key, "a number")
  }

  // swiftlint:disable:next discouraged_optional_boolean
  mutating func optionalBool(_ key: String) throws(WireError) -> Bool? {
    try take(key, "a Boolean", JSONValue.readBool)
  }

  mutating func bool(_ key: String) throws(WireError) -> Bool {
    try required(optionalBool(key), key, "a Boolean")
  }

  mutating func optionalDecoded<T: JSONRepresentable>(_ key: String, as _: T.Type)
    throws(WireError) -> T?
  {
    guard let value = take(key) else {
      return nil
    }
    return try T(json: value)
  }

  mutating func decoded<T: JSONRepresentable>(_ key: String, as type: T.Type)
    throws(WireError) -> T
  {
    try required(optionalDecoded(key, as: type), key, "an object")
  }

  // An array absent from a message is not an empty one: it is written back absent.
  // swiftlint:disable discouraged_optional_collection
  /// Takes an array that may be absent, each element read by `element`; a `null` is
  /// absent.
  mutating func optionalArray<T>(
    _ key: String, _ expected: String, _ element: (JSONValue) throws(WireError) -> T?
  ) throws(WireError) -> [T]? {
    guard let value = take(key) else {
      return nil
    }
    return try Self.elements(of: value, key, expected, element)
  }
  // swiftlint:enable discouraged_optional_collection

  /// Takes a required array, each element read by `element`.
  mutating func array<T>(
    _ key: String, _ expected: String, _ element: (JSONValue) throws(WireError) -> T?
  ) throws(WireError) -> [T] {
    try required(optionalArray(key, expected, element), key, expected)
  }

  /// Takes an array that may be absent or empty, each element read by `element`.
  mutating func collection<T>(
    _ key: String, _ expected: String, _ element: (JSONValue) throws(WireError) -> T?
  ) throws(WireError) -> [T] {
    guard let value = others[key], value != .null, value != .array([]) else {
      return []
    }
    others[key] = nil
    return try Self.elements(of: value, key, expected, element)
  }

  /// Takes an object that may be absent or empty.
  mutating func fields(_ key: String) throws(WireError) -> [String: JSONValue] {
    guard let value = others[key], value != .null, value != .object([:]) else {
      return [:]
    }
    guard case .object(let fields) = value else {
      throw WireError.malformed(field: key, expected: "an object")
    }
    others[key] = nil
    return fields
  }
}

/// Writes an object's fields over the ones a value kept, leaving out the absent ones.
struct FieldWriter {
  private(set) var fields: [String: JSONValue]

  var json: JSONValue {
    .object(fields)
  }

  init(others: [String: JSONValue]) {
    fields = others
  }

  mutating func set(_ key: String, _ value: JSONValue?) {
    if let value {
      fields[key] = value
    }
  }

  mutating func set(_ key: String, _ value: String?) {
    set(key, value.map(JSONValue.string))
  }

  mutating func set(_ key: String, _ value: Int?) {
    set(key, value.map(JSONValue.integer))
  }

  // swiftlint:disable:next discouraged_optional_boolean
  mutating func set(_ key: String, _ value: Bool?) {
    set(key, value.map(JSONValue.bool))
  }

  /// Sets a number, written as an integer when it is one an `Int` holds.
  mutating func set(_ key: String, _ value: Double?) {
    guard let value else {
      return
    }
    if let integer = Int(exactly: value) {
      fields[key] = .integer(integer)
    } else {
      fields[key] = .number(value)
    }
  }

  mutating func set(_ key: String, _ value: (some JSONRepresentable)?) {
    set(key, value?.json)
  }

  /// Sets an array that is left out when empty.
  mutating func set(_ key: String, collection: [JSONValue]) {
    if !collection.isEmpty {
      fields[key] = .array(collection)
    }
  }

  /// Sets an object that is left out when empty.
  mutating func set(_ key: String, fields value: [String: JSONValue]) {
    if !value.isEmpty {
      fields[key] = .object(value)
    }
  }
}

extension JSONValue {
  static func readString(_ value: Self) -> String? {
    guard case .string(let string) = value else {
      return nil
    }
    return string
  }

  static func readInteger(_ value: Self) -> Int? {
    guard case .integer(let integer) = value else {
      return nil
    }
    return integer
  }

  /// A finite number, integer or not, as a `Double`.
  static func readNumber(_ value: Self) -> Double? {
    switch value {
    case .integer(let integer): Double(integer)
    case .number(let number) where number.isFinite: number
    default: nil
    }
  }

  // swiftlint:disable:next discouraged_optional_boolean
  static func readBool(_ value: Self) -> Bool? {
    guard case .bool(let bool) = value else {
      return nil
    }
    return bool
  }

  static func strings(_ strings: [String]) -> Self {
    .array(strings.map(Self.string))
  }
}
