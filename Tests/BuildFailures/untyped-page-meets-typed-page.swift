import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// A node whose type is not written infers a function as its action: nothing is reported
/// where it is built, and the error is where it meets a `Page<AppAction>`.
func page() -> Page<AppAction> {
  let col = Col { Button("Save") {} }
  return Page(main: col)  // error: requires the types 'AppAction' and '() -> ()'
}
