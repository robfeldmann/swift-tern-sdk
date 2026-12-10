import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

enum OtherAction {
  case go
}

/// A tag inside a tag's content whose handler is given another action type than the
/// page's is reported on its own line. (A closure that returns an action, of the page's
/// own type or another, is not, on a handler whose event carries no value: it is taken
/// for a closure handler that drops what it makes, so the click sends nothing, and the
/// compiler only warns that its result is unused.)
func page() -> some Element<AppAction> {
  form {
    div {
      button { "Go" }.onClick(OtherAction.go)  // error: cannot convert value of type
    }
  }
}
