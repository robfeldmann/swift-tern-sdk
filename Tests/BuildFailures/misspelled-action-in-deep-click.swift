import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// A misspelled action in a click handler six levels down is reported on its own line, with
/// the closure overloads of the SDK beside the handler.
func page() -> some Element<AppAction> {
  Col {
    Row {
      Card("Outer") {
        Col {
          Row {
            Card("Deploy") {
              Text("Deploy")
            }
            .onClick(.cacnel)  // error: type 'AppAction' has no member 'cacnel'
          }
        }
      }
    }
  }
}
