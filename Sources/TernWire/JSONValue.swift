/// A JSON value as a message body carries it: what a node's props hold, and what a
/// message keeps of the fields this package does not read.
///
/// A JSON number is an ``integer(_:)`` when it is written without a fraction or an
/// exponent and fits an `Int`, and a ``number(_:)`` otherwise, so a sequence number or an
/// offset reads back exactly. An object's keys are unordered: two objects are equal when
/// they hold the same keys with equal values, and an object is written with its keys
/// sorted.
///
/// Strings and keys compare as Swift strings do, by canonical equivalence: `"é"` written
/// precomposed equals `"é"` written as `e` and a combining accent, and two keys of one
/// object that differ only so read as one key, the last.
public enum JSONValue: Equatable, Sendable {
  /// A JSON array.
  case array([Self])
  /// `true` or `false`.
  case bool(Bool)
  /// A JSON number written without a fraction or an exponent, within `Int`'s range.
  case integer(Int)
  /// `null`.
  case null
  /// A JSON number written with a fraction or an exponent, or outside `Int`'s range. A
  /// value that is not finite is written as `null`.
  case number(Double)
  /// A JSON object.
  case object([String: Self])
  /// A JSON string.
  case string(String)
}

extension JSONValue {
  /// Whether two values are equal JSON, compared on a stack rather than by recursion, so
  /// a deeply nested value compares within a thread's stack. Two scalars, or two empty
  /// arrays or objects, compare without allocating.
  public static func == (lhs: Self, rhs: Self) -> Bool {
    switch shallowComparison(lhs, rhs) {
    case .equal:
      return true
    case .inside:
      break
    case .unequal:
      return false
    }
    // Only pairs whose contents decide wait here.
    var pairs = [(lhs, rhs)]
    while let (left, right) = pairs.popLast() {
      switch (left, right) {
      case (.array(let left), .array(let right)):
        for (leftElement, rightElement) in zip(left, right) {
          switch shallowComparison(leftElement, rightElement) {
          case .equal:
            continue
          case .inside:
            pairs.append((leftElement, rightElement))
          case .unequal:
            return false
          }
        }
      case (.object(let left), .object(let right)):
        for (key, leftField) in left {
          guard let rightField = right[key] else {
            return false
          }
          switch shallowComparison(leftField, rightField) {
          case .equal:
            continue
          case .inside:
            pairs.append((leftField, rightField))
          case .unequal:
            return false
          }
        }
      default:
        continue
      }
    }
    return true
  }

  /// Compares two values without looking inside an array or object that holds
  /// something.
  private static func shallowComparison(_ lhs: Self, _ rhs: Self) -> ShallowComparison {
    switch (lhs, rhs) {
    case (.array(let left), .array(let right)):
      left.count != right.count ? .unequal : left.isEmpty ? .equal : .inside
    case (.bool(let left), .bool(let right)):
      left == right ? .equal : .unequal
    case (.integer(let left), .integer(let right)):
      left == right ? .equal : .unequal
    case (.null, .null):
      .equal
    case (.number(let left), .number(let right)):
      left == right ? .equal : .unequal
    case (.object(let left), .object(let right)):
      left.count != right.count ? .unequal : left.isEmpty ? .equal : .inside
    case (.string(let left), .string(let right)):
      left == right ? .equal : .unequal
    default:
      .unequal
    }
  }
}

/// What comparing two values without looking inside them tells.
private enum ShallowComparison {
  /// They are equal.
  case equal
  /// They are arrays, or objects, of one size holding something: their contents decide.
  case inside
  /// They differ.
  case unequal
}

extension JSONValue: ExpressibleByArrayLiteral {
  /// A JSON array of the elements.
  public init(arrayLiteral elements: Self...) {
    self = .array(elements)
  }
}

extension JSONValue: ExpressibleByBooleanLiteral {
  /// `true` or `false`.
  public init(booleanLiteral value: Bool) {
    self = .bool(value)
  }
}

extension JSONValue: ExpressibleByDictionaryLiteral {
  /// A JSON object of the pairs; of two pairs with one key, the last wins, as in a body.
  public init(dictionaryLiteral elements: (String, Self)...) {
    self = .object(Dictionary(elements) { _, last in last })
  }
}

extension JSONValue: ExpressibleByFloatLiteral {
  /// A JSON number with a fraction.
  public init(floatLiteral value: Double) {
    self = .number(value)
  }
}

extension JSONValue: ExpressibleByIntegerLiteral {
  /// A JSON integer.
  public init(integerLiteral value: Int) {
    self = .integer(value)
  }
}

extension JSONValue: ExpressibleByNilLiteral {
  /// `null`.
  public init(nilLiteral: ()) {
    self = .null
  }
}

extension JSONValue: ExpressibleByStringLiteral {
  /// A JSON string.
  public init(stringLiteral value: String) {
    self = .string(value)
  }
}
