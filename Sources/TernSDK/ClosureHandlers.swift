// A closure where an action belongs (`.onClick { refresh() }`) is the mistake an author
// coming from SwiftUI makes first. Each handler that takes an action and has no other
// overload also takes a closure here, unavailable, so that the compiler reports the
// closure's line and says what to write; without it a page more than two levels deep is
// reported on a line above the closure, in words about `StringProtocol`. An unavailable
// overload is the one the compiler picks last, so a page whose action is a function
// (`Element<() -> Void>`) still takes closure literals and local values as its actions
// (with Swift 6.3 not a global function, which it refuses as not `Sendable`).
//
// `onAction` and `Tabs.onSelect` have none. `onAction` has two overloads already, and one
// more multiplies each failure in a page with an `onAction` on every level (9 seconds of
// type-checking at twelve levels with one misspelled action, 21 at eighteen, with
// Swift 6.3); a closure given to `onSelect` is reported on its own line without one.

extension Element {
  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message:
      "a handler takes a value of the page's action type, not a closure, such as .onClick(.refresh)"
  )
  public func onClick(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message:
      "a handler takes a value of the page's action type, not a closure, such as .onDoubleClick(.refresh)"
  )
  public func onDoubleClick(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message:
      "a handler takes a value of the page's action type, not a closure, such as .onMenu(.copy, action: .refresh)"
  )
  public func onMenu(_ act: Act, label: String? = nil, action: @escaping () -> Void)
    -> Self
  {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message:
      "a handler takes a value of the page's action type, not a closure, such as .onHold(.copy, action: .refresh)"
  )
  public func onHold(_ act: Act, label: String? = nil, action: @escaping () -> Void)
    -> Self
  {
    fatalError("unavailable: a closure is not a handler")
  }
}

extension Button {
  /// Never available: the button takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message:
      "a button takes a value of the page's action type, not a closure, such as Button(\"Refresh\", action: .refresh)"
  )
  public init(_ title: String, icon: IconName? = nil, action: @escaping () -> Void) {
    fatalError("unavailable: a closure is not a handler")
  }
}
