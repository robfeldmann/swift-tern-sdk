/// A `card`'s look (`variant`). Any other name reads as the default.
public struct CardVariant: NamedValue, PropValue {
  /// No ring, fill or rounding: the head a plain row, the body indented.
  public static let bare = Self(rawValue: "bare")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}
