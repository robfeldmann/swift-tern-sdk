import TernSDK

enum AppAction {
  case refresh
}

/// The same for the `icon` node, whose name is its first argument.
func page() -> some Element<AppAction> {
  Icon("redo")  // error: type 'IconName'
}
