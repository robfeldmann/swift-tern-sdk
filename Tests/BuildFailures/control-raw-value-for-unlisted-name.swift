import TernSDK

enum AppAction {
  case refresh
}

/// The line of `string-literal-for-listed-name.swift` written correctly: a listed look is
/// its static member, and an unlisted one is `init(rawValue:)`, so both must build.
func page() -> some Element<AppAction> {
  Col {
    Button("Refresh", action: .refresh).variant(.primary)
    Button("Refresh", action: .refresh).variant(.init(rawValue: "primry"))
  }
}
