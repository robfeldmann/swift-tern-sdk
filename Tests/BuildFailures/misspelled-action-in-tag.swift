import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// A misspelled action in a handler modifier of a tag three levels deep is reported on its
/// own line as a missing member of the action type, as it is for the other kinds.
func page() -> some Element<AppAction> {
  div {
    section {
      ul {
        li { "Cancel" }.onClick(.cacnel)  // error: type 'AppAction' has no member 'cacnel'
      }
    }
  }
}
