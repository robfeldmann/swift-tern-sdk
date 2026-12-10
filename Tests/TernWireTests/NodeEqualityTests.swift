import TernComputeBound
import TernWire
import Testing

struct NodeEqualityTests {
  /// A node with a value in each stored property, and a chain of children below it.
  private static func node(
    id: String = "root", kind: Kind = .col, prop: JSONValue = 1,
    other: JSONValue = true, leafKind: Kind = .text
  ) -> Node {
    let leaf = Node(id: "leaf", kind: leafKind)
    let middle = Node(id: "middle", kind: .col, children: [leaf])
    let below = Node(
      id: "below", kind: .col, children: [Node(id: "one", kind: .text), middle])
    return Node(
      id: id, kind: kind, props: ["p": prop], children: [below],
      otherFields: ["o": other])
  }

  /// A chain `levels` deep, each node with a sibling leaf after the one below, whose
  /// bottom node is a leaf of `leafKind`. The node made in loop pass `level` (0 is the
  /// bottom one, `levels - 1` the root) has a sibling leaf of kind `ansi`, not `text`,
  /// when `changed` is `level`.
  private static func chain(
    levels: Int, changed: Int? = nil, leafKind: Kind = .text
  ) -> Node {
    var node = Node(id: "bottom", kind: leafKind)
    for level in 0..<levels {
      node = Node(
        id: "n\(level)", kind: .col,
        children: [
          node, Node(id: "side\(level)", kind: level == changed ? .ansi : .text),
        ])
    }
    return node
  }

  @Test
  func `every stored property is one of the five that are compared`() {
    // A property added to `Node` fails here until `==` compares it and this lists it.
    let labels = Mirror(reflecting: Self.node()).children.compactMap(\.label)

    #expect(labels == ["id", "kind", "props", "children", "otherFields"])
  }

  @Test
  func `nodes alike in every property and in their subtrees are equal`() {
    let tree = Self.node()
    let leaf = Node(id: "a", kind: .text)

    #expect(tree == Self.node())
    #expect(leaf == Node(id: "a", kind: .text))
  }

  @Test
  func `nodes that differ in one property or deep inside are not equal`() {
    let unlike = [
      Self.node(id: "other"),
      Self.node(kind: .ansi),
      Self.node(prop: 2),
      Self.node(other: false),
      // Deep inside: the leaf's kind, three levels below the root.
      Self.node(leafKind: .ansi),
    ]
    for node in unlike {
      #expect(node != Self.node())
      #expect(Self.node() != node)
    }

    var fewer = Self.node()
    fewer.children[0].children.removeLast()
    var more = Self.node()
    more.children.append(Node(id: "extra", kind: .text))
    var deeper = Self.node()
    deeper.children[0].children[1].children[0].children = [Node(id: "x", kind: .text)]
    for node in [fewer, more, deeper] {
      #expect(node != Self.node())
      #expect(Self.node() != node)
    }
  }

  @Test
  func `nodes nested deeper than the recursion reach differ wherever a leaf differs`() {
    // The levels past the recursion's reach compare on a stack; this holds that the stack
    // reaches every leaf of a chain as deep as a body may nest: the bottom one, and the
    // sibling leaf at the root, at the hand-off between recursion and stack (the node
    // made in pass 111 is 16 levels below the root), in the middle and near the bottom,
    // each reached only after the walk has gone down the chain and come back up.
    let levels = JSONValue.nestingLimit / 2
    let tree = Self.chain(levels: levels)

    #expect(tree == Self.chain(levels: levels))
    #expect(tree != Self.chain(levels: levels, leafKind: .ansi))
    #expect(Self.chain(levels: levels, leafKind: .ansi) != tree)
    for changed in [0, 1, 64, 110, 111, 112, levels - 1] {
      #expect(tree != Self.chain(levels: levels, changed: changed))
      #expect(Self.chain(levels: levels, changed: changed) != tree)
    }
  }

  @Test(.computeBound, .timeLimit(.minutes(1)))
  func
    `children that share storage are equal without a walk, and the first difference ends one`()
  {
    // Two trees of 111,111 nodes, `original` and `apart`, a tree built separately whose
    // first leaf is replaced, so no array of children but a leaf's own is shared between
    // them, and `copy`, which shares everything with `original`. Walking a whole tree
    // takes milliseconds in a release build and far longer in a debug one; a comparison
    // that does not skip arrays that share storage walks `original` against `copy`, and
    // one that does not stop at the first difference, in order, walks `original` against
    // `apart` to its last leaf. Either makes these comparisons last for minutes, so the
    // loop ends at a deadline of its own, which fails the count rather than hanging the
    // run; the time limit holds the whole test as well.
    func tree(_ id: String, depth: Int) -> Node {
      guard depth > 0 else {
        return Node(id: id, kind: .text)
      }
      return Node(
        id: id, kind: .col,
        children: (0..<10).map { tree("\(id).\($0)", depth: depth - 1) })
    }
    let original = tree("n", depth: 5)
    let copy = original
    var apart = tree("n", depth: 5)
    apart.children[0].children[0].children[0].children[0].children[0] =
      Node(id: "other", kind: .text)

    let rounds = 100_000
    let deadline = ContinuousClock.now + .seconds(30)
    var comparisons = 0
    while comparisons < rounds, ContinuousClock.now < deadline {
      #expect(original == copy)
      #expect(original != apart)
      comparisons += 1
    }

    #expect(comparisons == rounds, "only \(comparisons) of \(rounds) rounds ran in time")
  }
}
