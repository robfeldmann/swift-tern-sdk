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
/// page's is reported on its own line. (A closure that returns another action type is
/// not: it is taken for a closure handler, and the compiler only warns that its result is
/// unused.)
func page() -> some Element<AppAction> {
  form {
    div {
      button { "Go" }.onClick(OtherAction.go)  // error: cannot convert value of type
    }
  }
}
