import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// A closure where the action belongs, in the initializer's `action:`: reported on the
/// closure's line, since the page's type says what its buttons send.
func page() -> some Element<AppAction> {
  Col {
    // swiftlint:disable:next trailing_closure
    Button("Save", action: {})  // error: 'AppAction' and '() -> ()' be equivalent
  }
}
