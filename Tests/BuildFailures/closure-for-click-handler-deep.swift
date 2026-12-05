import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// The closure of the case above on a card six levels down, the title a variable: still
/// reported on the closure's line, though the compiler tries the page's outer levels first.
func page(title: String) -> some Element<AppAction> {
  Col {
    Row {
      Card("Outer") {
        Col {
          Row {
            Card(title) {
              Text("Deploy")
            }
            .onClick {}  // error: a handler takes an action here
          }
        }
      }
    }
  }
}
