public import TernWire

/// What an `el` `input` is (`type`): the terminal draws `checkbox` and `radio`, and
/// reports any other type as an unknown tag.
public struct ElType: NamedValue, PropValue {
  /// A box that toggles: `true` or `false` in its form's values when it is alone under
  /// its name, else its `value` among the checked ones'.
  public static let checkbox = Self(rawValue: "checkbox")
  /// One of the radios of its `name`, of which one is checked: the checked one's `value`
  /// in its form's values.
  public static let radio = Self(rawValue: "radio")

  /// The name.
  public let rawValue: String

  /// The type named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The value of one attribute of an `el`'s `attrs`: a string, a number or a boolean, as
/// the terminal sets them; `.data("count", 3)`, `.data("open", true)`.
public struct ElAttr: ExpressibleByBooleanLiteral, ExpressibleByFloatLiteral,
  ExpressibleByIntegerLiteral, ExpressibleByStringInterpolation, Hashable, PropValue,
  Sendable
{
  /// The value, of one of the types an attribute takes.
  private enum Value: Hashable, Sendable {
    case bool(Bool)
    case double(Double)
    case int(Int)
    case string(String)
  }

  /// The value.
  private let value: Value

  var json: JSONValue {
    switch value {
    case .bool(let bool): .bool(bool)
    case .double(let double): .number(double)
    case .int(let int): .integer(int)
    case .string(let string): .string(string)
    }
  }

  /// The boolean `value`, written `true` or `false`.
  public init(_ value: Bool) {
    self.value = .bool(value)
  }

  /// The number `value`, written as a decimal (`1.5`).
  public init(_ value: Double) {
    self.value = .double(value)
  }

  /// The number `value`, written as an integer (`2`).
  public init(_ value: Int) {
    self.value = .int(value)
  }

  /// The string `value`.
  public init(_ value: String) {
    self.value = .string(value)
  }

  /// The boolean `value`.
  public init(booleanLiteral value: Bool) {
    self.init(value)
  }

  /// The number `value`, as a decimal.
  public init(floatLiteral value: Double) {
    self.init(value)
  }

  /// The number `value`, as an integer.
  public init(integerLiteral value: Int) {
    self.init(value)
  }

  /// The string `value`.
  public init(stringLiteral value: String) {
    self.init(value)
  }
}

/// The values of an `el` `form` an event carries (`values`): the form's enabled controls
/// that have a `name`, as drawn when the event was sent, the user's flips included. Each
/// name holds the checked radio's `value` (or nothing when none is), a lone checkbox's
/// checked state, or the `value`s of the checked boxes among several. Outside every form
/// there are none.
public struct FormValues: Equatable, Sendable {
  /// The values by the controls' name, as the wire carries them.
  public var fields: [String: JSONValue]

  /// The values `fields`.
  public init(_ fields: [String: JSONValue]) {
    self.fields = fields
  }

  /// The `value` of the checked radio named `name`, or nil when none is checked or no
  /// control has the name: `choice("size")`.
  public func choice(_ name: String) -> String? {
    guard case .string(let value) = fields[name] else {
      return nil
    }
    return value
  }

  /// Whether the one checkbox named `name` is checked: false when it is not, or when no
  /// lone checkbox has the name.
  public func isChecked(_ name: String) -> Bool {
    fields[name] == .bool(true)
  }

  /// The `value`s of the checked boxes among the several named `name`, in the form's
  /// order: empty when none is checked or no group of boxes has the name.
  public func checkedValues(_ name: String) -> [String] {
    guard case .array(let values) = fields[name] else {
      return []
    }
    return values.compactMap { value in
      guard case .string(let string) = value else {
        return nil
      }
      return string
    }
  }
}
