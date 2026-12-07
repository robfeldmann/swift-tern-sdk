import TernSDK

enum AppAction {
  case refresh
}

/// A string literal for a value the reference lists is refused: a look is a static
/// member, so a misspelled one is an error on its own line, not a name the terminal reads
/// as its default (`control-raw-value-for-unlisted-name.swift` writes the line correctly).
func page() -> some Element<AppAction> {
  Button("Refresh", action: .refresh)
    .variant("primry")  // error: expected argument type 'ButtonVariant'
}
