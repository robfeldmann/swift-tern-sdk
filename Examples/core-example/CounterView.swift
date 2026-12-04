import TernWire

/// The program's own view tree, the kind a framework holds before any wire exists: it
/// knows layouts, text and buttons, and nothing of ids or frames. A view gives each child
/// a key that tells it from its siblings; the reconciler derives every id from them.
enum View {
  case button(label: String, variant: String, action: String)
  case column([Child])
  case row([Child])
  case text(String)

  /// A view and the key it has among its siblings.
  typealias Child = (key: String, view: Self)

  /// The kind of element that draws the view.
  var kind: Kind {
    switch self {
    case .column: .col
    case .row: "row"
    case .text: .text
    case .button: "button"
    }
  }

  /// Every kind the view and what it holds are drawn with.
  var kinds: Set<Kind> {
    var kinds: Set<Kind> = [kind]
    switch self {
    case .column(let children), .row(let children):
      for child in children {
        kinds.formUnion(child.view.kinds)
      }
    case .text, .button:
      break
    }
    return kinds
  }

  /// The wire's node for the view, with `key` among its siblings if it has one. The id is
  /// empty: the reconciler gives every node its id, the region's name for a root and the
  /// parent's id, a dot and the key for a child, so a button keeps its id as the view
  /// changes around it.
  func node(key: String? = nil) -> Node {
    var props: [String: JSONValue] = [:]
    var children: [Node] = []
    if let key {
      props["key"] = .string(key)
    }
    switch self {
    case .column(let views), .row(let views):
      props["gap"] = "sm"
      children = views.map { $0.view.node(key: $0.key) }
    case .text(let text):
      props["text"] = .string(text)
    case .button(let label, let variant, let action):
      props["text"] = .string(label)
      props["variant"] = .string(variant)
      props["actions"] = ["click": .string(action)]
    }
    return Node(id: "", kind: kind, props: props, children: children)
  }
}

/// What the counter shows: a title, the count and three buttons whose actions are
/// `plus`, `minus` and `quit`.
func counterView(count: Int) -> View {
  .column([
    (key: "title", view: .text("Counter")),
    (key: "count", view: .text("count: \(count)")),
    (
      key: "buttons",
      view: .row([
        (key: "plus", view: .button(label: "+1", variant: "primary", action: "plus")),
        (key: "minus", view: .button(label: "-1", variant: "default", action: "minus")),
        (key: "quit", view: .button(label: "Quit", variant: "quiet", action: "quit")),
      ])
    ),
  ])
}
