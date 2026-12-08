import TernSDK

enum AppAction {
  case refresh
}

/// An icon written as a string literal is refused: a listed icon is a static member, the
/// open families are `app(_:)`, `material(_:)` and `provider(_:)`, and any other name is
/// `init(rawValue:)` (`control-raw-value-for-unlisted-name.swift` writes them correctly).
func page() -> some Element<AppAction> {
  Button("Refresh", icon: "redo", action: .refresh)  // error: type 'IconName'
}
