import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// A misspelled action in a handler modifier of a kind with children, three levels deep, is
/// reported on its own line as a missing member of the action type. The builder's text
/// overload is generic (`some StringProtocol`) for this: with a concrete `String` overload
/// the error moves to a correct line higher in the page.
func page() -> some Element<AppAction> {
  Col {
    Row {
      Card("Deploy") {
        Button("Cancel", action: .cancel)
        "A bare string"
      }.onClick(.cacnel)  // error: type 'AppAction' has no member 'cacnel'
    }.onClick(.refresh)
  }
}
