import TernWire

/// A node of the last view accepted, as given (`source`) and as built, with its ids
/// (`built`).
struct BuiltNode {
  /// The node as the view gave it.
  var source: Node
  /// The node with the id derived for it and for each node below it.
  var built: Node
}

/// How a view's nodes take their ids: a region's root its region's name, and a child
/// `<parent>.<key>`, where `key` is its `key` prop (a string as it is, a number in
/// decimal), else its index among its siblings. A node the view shares with the last one
/// accepted, at the same id, keeps the node built for it then.
enum IdentityDerivation {
  /// One node whose children are being built.
  private struct Frame {
    /// The node as the view gave it.
    var source: Node
    /// Its id.
    var id: String
    /// The node of the last view at this id, if it had one.
    var last: BuiltNode?
    /// Its children built so far, in order.
    var children: [Node] = []
    /// Whether ``seen`` holds the ids of ``children``: from the first child whose id is
    /// not the last view's child's at its index. Until then the ids are distinct as
    /// those were.
    var checksIDs = false
    /// The ids of ``children``, once ``checksIDs``.
    var seen: Set<ScalarString> = []
    /// The index of each child of ``last`` by its id, made when a child is first looked
    /// up by id.
    var lastIndices: [ScalarString: Int] = [:]

    /// Takes `id` for the next child, whose key is `key`, and gives the last view's node
    /// at that id, if any.
    mutating func admit(_ id: String, key: String) throws(ReconciliationError)
      -> BuiltNode?
    {
      let index = children.count
      var atIndex: BuiltNode?
      if let last, index < last.built.children.count,
        last.built.children[index].id.hasSameScalars(as: id)
      {
        atIndex = BuiltNode(
          source: last.source.children[index], built: last.built.children[index])
      }
      if atIndex == nil, !checksIDs {
        checksIDs = true
        seen.reserveCapacity(source.children.count)
        for child in children {
          seen.insert(ScalarString(value: child.id))
        }
      }
      if checksIDs, !seen.insert(ScalarString(value: id)).inserted {
        throw .duplicateID(parent: self.id, key: key)
      }
      if let atIndex {
        return atIndex
      }
      guard let last, !last.built.children.isEmpty else {
        return nil
      }
      if lastIndices.isEmpty {
        lastIndices.reserveCapacity(last.built.children.count)
        for (index, child) in last.built.children.enumerated() {
          lastIndices[ScalarString(value: child.id)] = index
        }
      }
      guard let found = lastIndices[ScalarString(value: id)] else {
        return nil
      }
      return BuiltNode(
        source: last.source.children[found], built: last.built.children[found])
    }
  }

  /// The view's regions with their ids, keeping the nodes of `last` that the view shares
  /// with it.
  static func regions(_ regions: SurfaceRegions, last: ReconciledDocument)
    throws(ReconciliationError) -> SurfaceRegions
  {
    var built = SurfaceRegions()
    for region in SurfaceRegions.names.indices {
      guard let node = regions[region] else {
        continue
      }
      var lastNode: BuiltNode?
      if let source = last.sources[region], let node = last.regions[region] {
        lastNode = BuiltNode(source: source, built: node)
      }
      built[region] = try tree(node, id: SurfaceRegions.names[region], last: lastNode)
    }
    return built
  }

  /// The tree of `source` under `id`, where the last view had `last`. Its nodes wait on
  /// a stack, rather than in a recursion, for their children, so a tree as deep as a
  /// view may nest builds within a thread's stack.
  static func tree(_ source: Node, id: String, last: BuiltNode?)
    throws(ReconciliationError) -> Node
  {
    if let last, shares(source, with: last.source) {
      return last.built
    }
    var stack = [Frame(source: source, id: id, last: last)]
    while true {
      let top = stack.count - 1
      let index = stack[top].children.count
      guard index < stack[top].source.children.count else {
        let frame = stack.removeLast()
        let node = Node(
          id: frame.id, kind: frame.source.kind, props: frame.source.props,
          children: frame.children)
        guard !stack.isEmpty else {
          return node
        }
        stack[stack.count - 1].children.append(node)
        continue
      }
      let child = stack[top].source.children[index]
      let key = Self.key(of: child, at: index)
      let childID = stack[top].id + "." + key
      let lastChild = try stack[top].admit(childID, key: key)
      if let lastChild, shares(child, with: lastChild.source) {
        stack[top].children.append(lastChild.built)
        continue
      }
      stack[top].children.reserveCapacity(stack[top].source.children.count)
      stack.append(Frame(source: child, id: childID, last: lastChild))
    }
  }

  /// Whether `source` is the node `last` was, unchanged: the same kind and props, and
  /// children in the same storage, which holds the same nodes, since the last view keeps
  /// its nodes alive.
  private static func shares(_ source: Node, with last: Node) -> Bool {
    source.children.span.isIdentical(to: last.children.span)
      && source.kind.hasSameName(as: last.kind)
      && source.props.hasSameProps(as: last.props)
  }

  /// The key of `node`, the child at `index`: its `key` prop, a string as it is and a
  /// number in decimal, or else the index.
  static func key(of node: Node, at index: Int) -> String {
    switch node.props["key"] {
    case .string(let key): key
    case .integer(let key): String(key)
    case .number(let key): decimal(key)
    default: String(index)
    }
  }

  /// `value` in the shortest decimal that reads back as it, as the Rust SDK writes a
  /// float: `1.0`, `0.001`, `1e+16`, `1e-7`.
  static func decimal(_ value: Double) -> String {
    let written = value.description
    guard let mark = written.firstIndex(of: "e") else {
      return written
    }
    var exponent = written[written.index(after: mark)...]
    var sign = ""
    if let first = exponent.first, first == "+" || first == "-" {
      sign = String(first)
      exponent = exponent.dropFirst()
    }
    let digits = exponent.drop { $0 == "0" }
    return written[...mark] + sign + (digits.isEmpty ? "0" : digits)
  }
}
