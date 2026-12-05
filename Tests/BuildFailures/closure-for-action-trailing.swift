import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// A trailing closure where the action belongs: reported on the closure's line.
func page() -> some Element<AppAction> {
  Col {
    Button("Save") {}  // error: 'AppAction' and '() -> ()' be equivalent
  }
}
