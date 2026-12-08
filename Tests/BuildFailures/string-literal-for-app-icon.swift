import TernSDK

enum AppAction {
  case refresh
}

/// A program's icon written as a string literal is refused: `app(_:)` takes an
/// `AppIcon`, which has a static member for each program the reference lists (the
/// control writes a member and a program it does not list correctly).
func page() -> some Element<AppAction> {
  Button("Refresh", icon: .app("vim"), action: .refresh)  // error: 'AppIcon'
}
