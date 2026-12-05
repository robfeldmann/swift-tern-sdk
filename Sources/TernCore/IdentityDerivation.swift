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
/// accepted, at the same id, keeps the node built for it then. A node deeper than
/// ``TSPProtocol/depthLimit`` levels, the surface being the first, is refused.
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
  /// view may nest builds within a thread's stack; the walk ends at the first node
  /// deeper than ``TSPProtocol/depthLimit``, so no view is built deeper.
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
      // The surface is level 1 and the region's root level 2, so a frame at `top` is at
      // level `top + 2`, and its child at `top + 3`. A node shared with the last view is
      // at the level it had when that view was accepted, so only a node built is checked.
      guard top + 3 <= TSPProtocol.depthLimit else {
        throw .tooDeep(limit: TSPProtocol.depthLimit, parent: stack[top].id, key: key)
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
    key(node.props["key"], at: index)
  }

  /// The key of the child at `index` whose `key` prop is `prop`: a string as it is and a
  /// number in decimal, or else the index.
  static func key(_ prop: JSONValue?, at index: Int) -> String {
    switch prop {
    case .string(let key): key
    case .integer(let key): String(key)
    case .number(let key): decimal(key)
    default: String(index)
    }
  }

  /// `value` as the Rust SDK writes a float key: the shortest digits that read back as
  /// it, in plain decimal when its magnitude is at least `1e-5` and below `1e16`, with `.0`
  /// when it is whole (`100.0`, `0.00001`, `9500000000000000.0`), and otherwise with an
  /// exponent that carries its sign (`1e+16`, `1.5e-10`); zero is `0.0` or `-0.0`.
  static func decimal(_ value: Double) -> String {
    guard value.isFinite else {
      return value.description
    }
    let sign = value.sign == .minus ? "-" : ""
    guard value != 0 else {
      return sign + "0.0"
    }
    // Swift writes the shortest digits that read back as the value, as Rust does, but
    // moves to an exponent at other magnitudes: take the digits and place them again.
    let written = value.magnitude.description
    let mantissa = written.prefix { $0 != "e" }
    // The exponent, `e-05` or `e+16` when there is one: its sign, then its digits.
    let exponentText = written[mantissa.endIndex...].dropFirst()
    let magnitude = exponentText.reduce(0) { total, character in
      character.wholeNumberValue.map { total * 10 + $0 } ?? total
    }
    let exponent = exponentText.first == "-" ? -magnitude : magnitude
    let whole = mantissa.prefix { $0 != "." }
    let all = mantissa.filter { $0 != "." }
    let leading = all.prefix { $0 == "0" }.count
    let digits = String(all.dropFirst(leading).reversed().drop { $0 == "0" }.reversed())
    // The value is `0.<digits>` times ten to `point`.
    let point = whole.count + exponent - leading
    let length = digits.count
    if point >= length && point <= 16 {
      return sign + digits + String(repeating: "0", count: point - length) + ".0"
    }
    if point > 0 && point <= 16 {
      return sign + digits.prefix(point) + "." + digits.dropFirst(point)
    }
    if point > -5 && point <= 0 {
      return sign + "0." + String(repeating: "0", count: -point) + digits
    }
    let fraction = length > 1 ? "." + digits.dropFirst() : ""
    let power = point - 1
    return sign + digits.prefix(1) + fraction + "e" + (power < 0 ? "-" : "+")
      + String(power.magnitude)
  }
}
