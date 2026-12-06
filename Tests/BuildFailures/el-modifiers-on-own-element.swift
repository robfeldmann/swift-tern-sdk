import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// A program's own element type does not get the `el` kinds' modifiers: `class`, `data`,
/// `aria` and `attribute` are methods of `El` and `ElInput`, not of a public protocol a
/// program could conform its type to.
struct Badge: Element {
  var anyElement: AnyElement<AppAction>
}

func badge(_ badge: Badge) -> Badge {
  badge.class("badge")  // error: value of type 'Badge' has no member 'class'
}
