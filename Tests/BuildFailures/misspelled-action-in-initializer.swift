import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// A misspelled action in the initializer of a kind with no children is reported on its own
/// line.
func page() -> some Element<AppAction> {
  Col {
    Button("Refresh", action: .cacnel)  // error: type 'AppAction' has no member 'cacnel'
  }
}
