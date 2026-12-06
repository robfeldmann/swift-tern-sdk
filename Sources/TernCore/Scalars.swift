import TernWire

// Swift's `==` on `String` is canonical equivalence, under which a precomposed letter
// equals the letter followed by its combining mark. The SDKs compare bytes, and send the
// change between the two, so the reconciler compares every string, id, kind and prop
// value by its UTF-8, which is to say by its scalars.

extension String {
  /// Whether the two strings hold the same scalars.
  func hasSameScalars(as other: String) -> Bool {
    utf8.count == other.utf8.count && utf8.elementsEqual(other.utf8)
  }
}

extension Optional where Wrapped == String {
  /// Whether this is a string with the same scalars as `other`; nil has none.
  func hasSameScalars(as other: String) -> Bool {
    self?.hasSameScalars(as: other) ?? false
  }
}

extension Sequence where Element == String {
  /// Whether an element has the same scalars as `other`.
  func containsScalars(of other: String) -> Bool {
    contains { $0.hasSameScalars(as: other) }
  }
}

/// A string that equals another only with the same scalars, for a set or a dictionary of
/// ids. It hashes as the string does, which canonical equivalence decides, so two equal
/// ones hash alike.
struct ScalarString: Hashable, ExpressibleByStringLiteral {
  /// The string.
  var value: String

  init(value: String) {
    self.value = value
  }

  /// The string `literal`, so a `switch` on a `ScalarString` matches its cases by scalars.
  init(stringLiteral literal: String) {
    value = literal
  }

  static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.value.hasSameScalars(as: rhs.value)
  }

  func hash(into hasher: inout Hasher) {
    hasher.combine(value)
  }
}

extension Kind {
  /// Whether the two kinds have the same name, scalar for scalar.
  func hasSameName(as other: Self) -> Bool {
    rawValue.hasSameScalars(as: other.rawValue)
  }
}

extension Node {
  /// Whether the two trees hold the same ids, kinds and props, scalar for scalar, at
  /// every level. Children in one storage are one set of nodes, so a tree the reconciler
  /// kept compares at the cost of its root. Nodes compare on a stack rather than by
  /// recursion, so a deep tree compares within a thread's stack.
  func isIdentical(to other: Self) -> Bool {
    var pairs = [(self, other)]
    while let (left, right) = pairs.popLast() {
      guard left.id.hasSameScalars(as: right.id), left.kind.hasSameName(as: right.kind),
        left.children.count == right.children.count,
        left.props.hasSameProps(as: right.props)
      else {
        return false
      }
      if !left.children.span.isIdentical(to: right.children.span) {
        pairs.append(contentsOf: zip(left.children, right.children))
      }
    }
    return true
  }
}

extension Dictionary where Key == String, Value == JSONValue {
  /// Whether the two sets of props hold the same names and values, scalar for scalar.
  func hasSameProps(as other: Self) -> Bool {
    JSONValue.object(self).isIdentical(to: .object(other))
  }

  /// The value of the prop named `name` with the same scalars, or nil.
  func value(named name: String) -> JSONValue? {
    guard let index = index(forKey: name), self[index].key.hasSameScalars(as: name) else {
      return nil
    }
    return self[index].value
  }
}

extension JSONValue {
  /// Whether the two values are the same JSON with the same scalars in every string and
  /// key: an integer never equals a number with a fraction or an exponent, and two
  /// numbers compare as doubles do. Nested values compare on a stack rather than by
  /// recursion, so a deep value compares within a thread's stack.
  func isIdentical(to other: Self) -> Bool {
    var pairs = [(self, other)]
    while let (left, right) = pairs.popLast() {
      switch (left, right) {
      case (.array(let left), .array(let right)):
        guard left.count == right.count else {
          return false
        }
        pairs.append(contentsOf: zip(left, right))
      case (.bool(let left), .bool(let right)):
        guard left == right else {
          return false
        }
      case (.integer(let left), .integer(let right)):
        guard left == right else {
          return false
        }
      case (.null, .null):
        continue
      case (.number(let left), .number(let right)):
        guard left == right else {
          return false
        }
      case (.object(let left), .object(let right)):
        guard left.count == right.count else {
          return false
        }
        for (key, leftField) in left {
          guard let rightField = right.value(named: key) else {
            return false
          }
          pairs.append((leftField, rightField))
        }
      case (.string(let left), .string(let right)):
        guard left.hasSameScalars(as: right) else {
          return false
        }
      default:
        return false
      }
    }
    return true
  }
}
