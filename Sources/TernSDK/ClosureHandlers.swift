// A closure where an action belongs (`.onClick { refresh() }`) is the mistake an author
// coming from SwiftUI makes first. Each handler that takes an action and has no other
// overload also takes a closure here, unavailable, so that the compiler reports the
// closure's line and says what to write; without it a page more than two levels deep is
// reported on a line above the closure, in words about `StringProtocol`. An unavailable
// overload is the one the compiler picks last, so a page whose action is a function
// (`Element<() -> Void>`) still takes closure literals and local values as its actions
// (with Swift 6.3 not a global function, which it refuses as not `Sendable`).
//
// `onAction`, `Toast.onAction` and `Tabs.onSelect` have none. `onAction` has two
// overloads already, and one more multiplies each failure in a page with an `onAction` on
// every level (9 seconds of type-checking at twelve levels with one misspelled action, 21
// at eighteen, with Swift 6.3); a closure given to `onSelect` is reported on its own line
// without one.
//
// A value of another action type given to a handler inside a tag is reported as not
// convertible to `() -> Void`: these overloads are the compiler's best failing match.
// Without them it is "no exact matches in call to 'buildExpression'". A generic
// unavailable overload taking any other value names the mistake, but turns a misspelled
// action's "has no member" into "cannot infer contextual base", disfavored or not.

extension Element {
  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onClick(.refresh)
      """
  )
  public func onClick(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onDoubleClick(.refresh)
      """
  )
  public func onDoubleClick(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onMenu(.copy, action: .refresh)
      """
  )
  public func onMenu(_ act: Act, label: String? = nil, action: @escaping () -> Void)
    -> Self
  {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onHold(.copy, action: .refresh)
      """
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
    message: """
      a button takes a value of the page's action type, not a closure, \
      such as Button("Refresh", action: .refresh)
      """
  )
  public init(_ title: String, icon: IconName? = nil, action: @escaping () -> Void) {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the button takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a button takes a value of the page's action type, not a closure, \
      such as Button(icon: "branch", action: .refresh)
      """
  )
  public init(icon: IconName, action: @escaping () -> Void) {
    fatalError("unavailable: a closure is not a handler")
  }
}

extension Item {
  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onSelect(.open)
      """
  )
  public func onSelect(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onActivate(.open)
      """
  )
  public func onActivate(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }
}

extension Attachment {
  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onRemove(.remove)
      """
  )
  public func onRemove(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onRetry(.retry)
      """
  )
  public func onRetry(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }
}

extension Editor {
  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onFocus(.focus)
      """
  )
  public func onFocus(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onUndo(.undo)
      """
  )
  public func onUndo(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }
}

extension Input {
  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onClear(.clear)
      """
  )
  public func onClear(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onIncrement(.increment)
      """
  )
  public func onIncrement(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onDecrement(.decrement)
      """
  )
  public func onDecrement(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onFocus(.focus)
      """
  )
  public func onFocus(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }

  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onUndo(.undo)
      """
  )
  public func onUndo(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }
}

extension Checklist {
  /// Never available: the handler takes a value of the page's action type, not a closure.
  @available(
    *, unavailable,
    message: """
      a handler takes a value of the page's action type, not a closure, \
      such as .onActivate(.open)
      """
  )
  public func onActivate(_ action: @escaping () -> Void) -> Self {
    fatalError("unavailable: a closure is not a handler")
  }
}
