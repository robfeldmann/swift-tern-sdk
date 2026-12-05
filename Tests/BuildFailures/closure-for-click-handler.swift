import TernSDK

enum AppAction {
  case copy
  case refresh
}

/// A closure where a click handler's action belongs, in a modifier of a kind with children:
/// reported on the closure's line, with what to write. Without the SDK's unavailable
/// overloads the compiler reports it a few lines above, in words about `StringProtocol`.
func click() -> some Element<AppAction> {
  Col {
    Row {
      Text("Deploy")
    }.onClick {}  // error: 'onClick' is unavailable
  }
}

func doubleClick() -> some Element<AppAction> {
  Col {
    Row {
      Text("Deploy")
    }.onDoubleClick {}  // error: 'onDoubleClick' is unavailable
  }
}

func menu() -> some Element<AppAction> {
  Col {
    Row {
      Text("Deploy")
    }.onMenu(.copy) {}  // error: 'onMenu(_:label:action:)' is unavailable
  }
}

func hold() -> some Element<AppAction> {
  Col {
    Row {
      Text("Deploy")
      // swiftlint:disable:next trailing_closure
    }.onHold(.copy, action: {})  // error: 'onHold(_:label:action:)' is unavailable
  }
}
