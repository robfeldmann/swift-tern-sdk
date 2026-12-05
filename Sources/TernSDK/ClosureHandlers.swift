import TernWire

// A closure where an action belongs (`.onClick { refresh() }`) is the mistake an author
// coming from SwiftUI makes first. Each handler that takes an action and has no other
// overload also takes a closure here, unavailable, so that the compiler reports the
// closure's line and says what to write; without it a page more than two levels deep is
// reported on a line above the closure, in words about `StringProtocol`. An unavailable
// overload is the one the compiler picks last, so a page whose action is a function
// (`Element<() -> Void>`) still takes its closures as actions.
//
// `onAction` and `Tabs.onSelect` have none. `onAction` has two overloads already, and one
// more multiplies each failure in a page with an `onAction` on every level (9 seconds of
// type-checking at twelve levels with one misspelled action, 21 at eighteen, with
// Swift 6.3); a closure given to `onSelect` is reported on its own line without one.

extension Element {
  /// A closure is not a handler: write the action that is to be sent.
  @available(
    *, unavailable, message: "a handler takes an action here: write .onClick(.refresh)"
  )
  public func onClick(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }

  /// A closure is not a handler: write the action that is to be sent.
  @available(
    *, unavailable,
    message: "a handler takes an action here: write .onDoubleClick(.refresh)"
  )
  public func onDoubleClick(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }

  /// A closure is not a handler: write the action that is to be sent.
  @available(
    *, unavailable,
    message: "a handler takes an action here: write .onMenu(.copy, action: .refresh)"
  )
  public func onMenu(_ act: Act, label: String? = nil, action: @escaping () -> Void)
    -> Self
  {
    fatalError("unavailable: a closure is not a handler")
  }

  /// A closure is not a handler: write the action that is to be sent.
  @available(
    *, unavailable,
    message: "a handler takes an action here: write .onHold(.copy, action: .refresh)"
  )
  public func onHold(_ act: Act, label: String? = nil, action: @escaping () -> Void)
    -> Self
  {
    fatalError("unavailable: a closure is not a handler")
  }
}

extension Button {
  /// A closure is not a handler: write the action that is to be sent.
  @available(
    *, unavailable,
    message: "a handler takes an action here: write Button(\"Refresh\", action: .refresh)"
  )
  public init(_ title: String, icon: IconName? = nil, action: @escaping () -> Void) {
    fatalError("unavailable: a closure is not a handler")
  }
}
