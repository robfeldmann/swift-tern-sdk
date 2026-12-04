import TernWire

/// The program's own view tree, the kind a framework holds before any wire exists: it
/// knows layouts, text and buttons, and nothing of nodes, ids or frames.
enum View {
  case button(key: String, label: String, variant: String, action: String)
  case column(key: String, [Self])
  case row(key: String, [Self])
  case text(key: String, String)

  /// The part that distinguishes this view among its siblings.
  var key: String {
    switch self {
    case .button(let key, _, _, _), .column(let key, _), .row(let key, _),
      .text(let key, _):
      key
    }
  }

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
    case .column(_, let children), .row(_, let children):
      for child in children {
        kinds.formUnion(child.kinds)
      }
    case .text, .button:
      break
    }
    return kinds
  }

  /// The wire's node for the view, named `id`. A child's id is its parent's, a dot and
  /// its key, which is the id the reconciler derives for it, so a button keeps its id
  /// as the view changes around it.
  func node(id: String) -> Node {
    var props: [String: JSONValue] = ["key": .string(key)]
    var children: [Node] = []
    switch self {
    case .column(_, let views), .row(_, let views):
      props["gap"] = "sm"
      children = views.map { $0.node(id: "\(id).\($0.key)") }
    case .text(_, let text):
      props["text"] = .string(text)
    case .button(_, let label, let variant, let action):
      props["text"] = .string(label)
      props["variant"] = .string(variant)
      props["actions"] = ["click": .string(action)]
    }
    return Node(id: id, kind: kind, props: props, children: children)
  }
}

/// What the counter shows: a title, the count and three buttons whose actions are
/// `plus`, `minus` and `quit`.
func counterView(count: Int) -> View {
  .column(
    key: "counter",
    [
      .text(key: "title", "Counter"),
      .text(key: "count", "count: \(count)"),
      .row(
        key: "buttons",
        [
          .button(key: "plus", label: "+1", variant: "primary", action: "plus"),
          .button(key: "minus", label: "-1", variant: "default", action: "minus"),
          .button(key: "quit", label: "Quit", variant: "quiet", action: "quit"),
        ]),
    ])
}
