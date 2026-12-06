import TernSDK

enum AppAction {
  case refresh
}

/// A closure where the action of an icon button belongs: reported on the closure's line,
/// as the titled button's is.
func page() -> some Element<AppAction> {
  Col {
    Button(icon: "branch") {}  // error: 'init(icon:action:)' is unavailable
  }
}
