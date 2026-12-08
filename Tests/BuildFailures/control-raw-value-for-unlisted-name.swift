import TernSDK

enum AppAction {
  case refresh
}

/// The lines of `string-literal-for-listed-name.swift` and
/// `string-literal-for-icon-name.swift` written correctly: a listed look or icon is its
/// static member, an icon of an open family is its function, and an unlisted name is
/// `init(rawValue:)`, so all of them must build.
func page() -> some Element<AppAction> {
  Col {
    Button("Refresh", action: .refresh).variant(.primary)
    Button("Refresh", action: .refresh).variant(.init(rawValue: "primry"))
    Button("Refresh", icon: .redo, action: .refresh)
    Button("Refresh", icon: .app(.vim), action: .refresh)
    Button("Refresh", icon: .app(.init(rawValue: "zed")), action: .refresh)
    Button("Refresh", icon: .material("rust"), action: .refresh)
    Button("Refresh", icon: .provider("llama.cpp"), action: .refresh)
    Button("Refresh", icon: .init(rawValue: "refresh"), action: .refresh)
  }
}
