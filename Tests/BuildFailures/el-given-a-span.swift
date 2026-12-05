import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// A styled run among an `el`'s children is refused, as the TypeScript SDK refuses it: an
/// `el` takes strings and elements, and a styled run goes in a `Text` child. The builder has
/// no unavailable overload naming spans: one makes a misspelled action in a tag's handler
/// report on a correct line above it (`misspelled-action-in-tag.swift`).
func page() -> some Element<AppAction> {
  div {
    p {
      "Deployed to "
      TextSpan("prod", .strong)  // error: no exact matches in call to static method 'buildExpression'
    }
  }
}
