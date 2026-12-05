import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// An `input`'s type written as a member is one `ElType` names, `.checkbox` or `.radio`;
/// any other is a missing member of `ElType`. A type the SDK does not name yet is written
/// as its name, `input(type: "range")`.
func page() -> some Element<AppAction> {
  form {
    label {
      input(type: .text, name: "host")  // error: type 'ElType' has no member 'text'
    }
  }
}
