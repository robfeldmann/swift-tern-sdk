import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// A statement among a node's children that is not an element is reported on its line.
func page() -> some Element<AppAction> {
  Col {
    Text("Count")
    42  // error: 'Int' conform to 'Element'
  }
}
