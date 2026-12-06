/// Collects a node's children, of any kinds, whose handlers send `Action`: nodes, `if`
/// and `else`, `if let`, `switch` and `for`. A string is a `text` child, as the
/// reference's builders make one of a string among a container's children.
@resultBuilder
public enum ElementBuilder<Action> {
  /// One child, of any kind.
  public static func buildExpression(_ element: some Element<Action>) -> [AnyElement<
    Action
  >] {
    [element.anyElement]
  }

  /// A `text` child holding `text`.
  ///
  /// Generic rather than `String` on purpose: with a concrete `String` overload, a
  /// misspelled action in a container's handler modifier is reported on a correct node
  /// higher in the page as "cannot convert … to expected argument type 'String'"; with
  /// this one it is reported on its own line as "type 'Action' has no member …", on Swift
  /// 6.3 and 6.4.
  public static func buildExpression(_ text: some StringProtocol) -> [AnyElement<Action>]
  {
    [Text(String(text)).anyElement]
  }

  /// The children in order.
  public static func buildBlock(_ parts: [AnyElement<Action>]...) -> [AnyElement<Action>]
  {
    parts.flatMap { $0 }
  }

  // A result builder takes the children of an `if` optional.
  // swiftlint:disable discouraged_optional_collection
  /// The children of an `if` that held, or none.
  public static func buildOptional(_ part: [AnyElement<Action>]?) -> [AnyElement<Action>]
  {
    part ?? []
  }
  // swiftlint:enable discouraged_optional_collection

  /// The children of an `if`'s first branch.
  public static func buildEither(first: [AnyElement<Action>]) -> [AnyElement<Action>] {
    first
  }

  /// The children of an `if`'s second branch.
  public static func buildEither(second: [AnyElement<Action>]) -> [AnyElement<Action>] {
    second
  }

  /// The children of a `for` loop, each pass's in order.
  public static func buildArray(_ parts: [[AnyElement<Action>]]) -> [AnyElement<Action>] {
    parts.flatMap { $0 }
  }

  /// The children of an `if #available` that held.
  public static func buildLimitedAvailability(
    _ part: [AnyElement<Action>]
  ) -> [AnyElement<Action>] {
    part
  }
}
