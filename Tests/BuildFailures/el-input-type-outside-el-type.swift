import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// An `input`'s type is one of `ElType`'s cases; any other is a missing member of `ElType`.
func page() -> some Element<AppAction> {
  form {
    label {
      input(type: .text, name: "host")  // error: type 'ElType' has no member 'text'
    }
  }
}
