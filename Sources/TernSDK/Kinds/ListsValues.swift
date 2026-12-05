import TernWire

/// A tab of a `tabs` (`items`).
public struct TabsItem: Hashable, PropValue, Sendable {
  /// The tab's id, which a `select` event names.
  let id: String
  /// Its label.
  let label: Spans

  var json: JSONValue {
    .object(["id": .string(id), "label": label.json])
  }

  /// A tab labeled `label`, whose id is `id`.
  public init(_ label: some SpansConvertible, id: String) {
    self.id = id
    self.label = label.spans
  }
}

/// A `tabs`'s look (`variant`). Any other name reads as ``underline``.
public struct TabsVariant: NamedValue, PropValue {
  /// A segmented control.
  public static let segmented = Self(rawValue: "segmented")
  /// Tabs over an underline, the default.
  public static let underline = Self(rawValue: "underline")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}
