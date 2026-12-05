import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// A hovercard's content is an element of `Never`: it has no handler to send an action.
func page() -> some Element<AppAction> {
  Button("Info", action: .save).hovercard(
    Button("Delete", action: .save)  // error: type 'Never' has no member 'save'
  )
}
