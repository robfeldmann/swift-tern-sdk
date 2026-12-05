import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

enum OtherAction {
  case go
}

/// A tag inside a tag's content whose handler sends another action type than the page's is
/// reported on its own line, and on the line of the tag that holds it, which names the
/// node's type: `El<OtherAction>`.
func page() -> some Element<AppAction> {
  form {
    div {  // error: 'El<OtherAction>' conform to 'StringProtocol'
      button { "Go" }.onSubmit { _ in OtherAction.go }  // error: no exact matches in call to static method 'buildExpression'
    }
  }
}
