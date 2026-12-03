/// A node of a surface's document: `{"id": string, "k": kind, "p": props, "c": [children]}`.
///
/// Its props are carried as JSON, uninterpreted: the views that draw a kind read them. An
/// absent `p` or `c` reads as no props or no children, and a `null` prop stays as it
/// arrived.
public struct Node: JSONRepresentable {
  /// The node's id (`id`): the program's name for it, unique within its surface.
  public var id: String
  /// The node's kind (`k`), from the element vocabulary or newer.
  public var kind: Kind
  /// The node's props (`p`): the kind's own and the ones every node takes.
  public var props: [String: JSONValue]
  /// The node's children (`c`), in order.
  public var children: [Self]
  /// The node's fields other than `id`, `k`, `p` and `c`, kept as they arrived, and a
  /// `p` or `c` that arrived as `null` or empty; written only while ``props`` or
  /// ``children`` is empty.
  public var otherFields: [String: JSONValue]

  /// The primary text of a text kind (the `text` prop that the `text` and `splice`
  /// operations address), or nil for another kind or a text kind without one.
  public var text: String? {
    guard kind.isText, case .string(let text) = props["text"] else {
      return nil
    }
    return text
  }

  /// The node as JSON.
  public var json: JSONValue {
    // Each node waits on a stack, rather than in a recursion, for its children's JSON,
    // which is added where the node sits so nothing it holds is copied.
    var stack: [(node: Self, written: [JSONValue])] = [(self, [])]
    while true {
      let top = stack.count - 1
      let next = stack[top].written.count
      if next < stack[top].node.children.count {
        stack.append((stack[top].node.children[next], []))
        continue
      }
      let (node, written) = stack.removeLast()
      var writer = FieldWriter(others: node.otherFields)
      writer.set("id", node.id)
      writer.set("k", node.kind.rawValue)
      writer.set("p", fields: node.props)
      writer.set("c", collection: written)
      guard !stack.isEmpty else {
        return writer.json
      }
      stack[stack.count - 1].written.append(writer.json)
    }
  }

  /// A node of `kind` with `id`, its props and children.
  public init(
    id: String, kind: Kind, props: [String: JSONValue] = [:], children: [Self] = [],
    otherFields: [String: JSONValue] = [:]
  ) {
    self.id = id
    self.kind = kind
    self.props = props
    self.children = children
    self.otherFields = otherFields
  }

  /// Reads a node and its subtree; a node anywhere in it that is not one fails the
  /// whole.
  public init(json: JSONValue) throws(WireError) {
    // Each node waits on a stack, rather than in a recursion, for its children to read,
    // which are added where the node sits so nothing it holds is copied.
    var stack = [try Self.withoutChildren(json)]
    while true {
      let top = stack.count - 1
      let next = stack[top].node.children.count
      if next < stack[top].children.count {
        stack.append(try Self.withoutChildren(stack[top].children[next]))
        continue
      }
      let node = stack.removeLast().node
      guard !stack.isEmpty else {
        self = node
        return
      }
      stack[stack.count - 1].node.children.append(node)
    }
  }

  /// Reads a node's own fields, giving its children's JSON unread.
  private static func withoutChildren(_ json: JSONValue) throws(WireError)
    -> (node: Self, children: [JSONValue])
  {
    var reader = try FieldReader(json, field: "node")
    let id = try reader.string("id")
    let kind = Kind(rawValue: try reader.string("k"))
    let props = try reader.fields("p")
    let children = try reader.collection("c", "an array of nodes") { value in value }
    var node = Self(id: id, kind: kind, props: props, otherFields: reader.others)
    node.children.reserveCapacity(children.count)
    return (node, children)
  }
}

extension Node {
  /// Whether two nodes are equal with equal subtrees. Children that share storage are
  /// equal without a look, and the others are compared in order, so the first difference
  /// ends the comparison. The first levels compare by recursion; deeper ones keep their
  /// place on a stack, so a subtree as deep as a body may nest compares within a
  /// thread's stack as reading and writing it do. Comparing allocates only below the
  /// levels that compare by recursion, where the stack is allocated.
  ///
  /// Every stored property is compared here: a property added to ``Node`` is added to
  /// this comparison too.
  public static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.isEqual(to: rhs, recursing: 16)
  }

  /// Whether two arrays of nodes are equal, node by node and in order, whatever the depth
  /// of the nodes below them.
  private static func childrenAreEqual(_ lhs: [Self], _ rhs: [Self]) -> Bool {
    // A frame holds two arrays of children and the index of the next pair to compare.
    var frames = [(left: lhs, right: rhs, next: 0)]
    while let frame = frames.last {
      guard frame.next < frame.left.count else {
        frames.removeLast()
        continue
      }
      frames[frames.count - 1].next += 1
      let (left, right) = (frame.left[frame.next], frame.right[frame.next])
      guard left.equalBesidesChildren(right) else {
        return false
      }
      if !areIdentical(left.children, right.children) {
        frames.append((left.children, right.children, 0))
      }
    }
    return true
  }

  /// Whether two arrays of nodes share one storage: equal without a look.
  private static func areIdentical(_ left: [Self], _ right: [Self]) -> Bool {
    left.span.isIdentical(to: right.span)
  }

  /// Whether the two nodes are equal, comparing their children by recursion for
  /// `levels` more levels and on a stack below them.
  private func isEqual(to other: Self, recursing levels: Int) -> Bool {
    guard equalBesidesChildren(other) else {
      return false
    }
    guard !Self.areIdentical(children, other.children) else {
      return true
    }
    guard levels > 0 else {
      return Self.childrenAreEqual(children, other.children)
    }
    for index in children.indices
    where !children[index].isEqual(to: other.children[index], recursing: levels - 1) {
      return false
    }
    return true
  }

  /// Whether the two nodes agree in every stored property but the children, of which
  /// only the count is compared.
  private func equalBesidesChildren(_ other: Self) -> Bool {
    id == other.id && kind == other.kind && props == other.props
      && otherFields == other.otherFields && children.count == other.children.count
  }
}

/// A node's kind (`k`): one of the element vocabulary's, or one newer than this package.
public struct Kind: Hashable, RawRepresentable, Sendable {
  /// `ansi`: pre-rendered ANSI output, carried as it arrived. A text kind.
  public static let ansi = Self(rawValue: "ansi")
  /// `attachment`: a file a message carries or a composer is about to send (see
  /// ``AttachmentProps``).
  public static let attachment = Self(rawValue: "attachment")
  /// `chart`: a series, a split or dots over time or two axes (the `scatter` kind's
  /// props are ``ScatterChartProps``).
  public static let chart = Self(rawValue: "chart")
  /// `code`: a block of source code. A text kind.
  public static let code = Self(rawValue: "code")
  /// `col`: a column, the kind of a surface's root and its regions.
  public static let col = Self(rawValue: "col")
  /// `doc`: a rich Markdown document the user reads, and in a terminal that supports it
  /// edits in place and comments on (see ``DocProps``). A text kind. Not in the
  /// reference's element pages: omp sends it.
  public static let doc = Self(rawValue: "doc")
  /// `editor`: a multi-line field the program edits. A text kind.
  public static let editor = Self(rawValue: "editor")
  /// `el`: an HTML element. A text kind.
  public static let el = Self(rawValue: "el")
  /// `input`: a one-line field the program edits. A text kind.
  public static let input = Self(rawValue: "input")
  /// `math`: a formula. A text kind.
  public static let math = Self(rawValue: "math")
  /// `md`: Markdown. A text kind.
  public static let md = Self(rawValue: "md")
  /// `shimmer`: a working label. A text kind.
  public static let shimmer = Self(rawValue: "shimmer")
  /// `text`: plain or styled text. A text kind.
  public static let text = Self(rawValue: "text")
  /// The text kinds: the ones whose primary text is the `text` prop, which the `text`
  /// and `splice` operations address.
  public static let textKinds: Set<Self> = [
    .ansi, .code, .doc, .editor, .el, .input, .math, .md, .shimmer, .text,
  ]

  /// The element vocabulary: every kind of the reference's element pages, in the order
  /// Tern 0.4.3 lists them in its `hello` reply, which offers all of them.
  public static let reference: [Self] = [
    "col", "row", "card", "section", "rule", "spacer", "text", "md", "code", "diff",
    "ansi",
    "math", "image", "media", "kv", "stats", "table", "tree", "json", "badge", "kbd",
    "icon",
    "spinner", "shimmer", "elapsed", "progress", "rate", "list", "item", "tabs", "editor",
    "input", "button", "status", "seg", "overlay", "toast", "rows", "picker", "prefs",
    "tool", "checklist", "agent", "chart", "meter", "block", "effort", "select", "switch",
    "slider", "field", "otp", "buttons", "avatar", "avatars", "breadcrumb", "pager",
    "empty", "skeleton", "calendar", "date", "menu", "menubar", "nav", "split", "scroll",
    "carousel", "message", "attachment", "trace", "stacktrace", "suggestions",
    "questions",
    "el",
  ]

  /// The kind's name on the wire.
  public var rawValue: String

  /// Whether this is a text kind, whose primary text the `text` prop holds.
  public var isText: Bool {
    Self.textKinds.contains(self)
  }

  /// The kind named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

extension Kind: ExpressibleByStringLiteral {
  /// The kind named `value`.
  public init(stringLiteral value: String) {
    self.init(rawValue: value)
  }
}
