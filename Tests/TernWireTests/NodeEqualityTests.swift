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
  /// bottom node is a leaf of `leafKind`.
  private static func chain(levels: Int, leafKind: Kind = .text) -> Node {
    var node = Node(id: "bottom", kind: leafKind)
    for level in 0..<levels {
      node = Node(
        id: "n\(level)", kind: .col,
        children: [node, Node(id: "side\(level)", kind: .text)])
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
  func `nodes nested deeper than the recursion reach compare in every position`() {
    // Far past the levels that compare by recursion, where a stack takes over: equal
    // trees built apart, a difference in the bottom leaf, and one in a sibling leaf
    // that the walk reaches only on its way back up.
    let levels = JSONValue.nestingLimit / 2
    let tree = Self.chain(levels: levels)
    var sibling = Self.chain(levels: levels)
    sibling.children[0].children[0].children[1].kind = .ansi

    #expect(tree == Self.chain(levels: levels))
    #expect(tree != Self.chain(levels: levels, leafKind: .ansi))
    #expect(Self.chain(levels: levels, leafKind: .ansi) != tree)
    #expect(tree != sibling)
    #expect(sibling != tree)
  }

  @Test(.timeLimit(.minutes(1)))
  func
    `children that share storage are equal without a walk, and the first difference ends one`()
  {
    // 111,111 nodes. A walk of the whole tree, which a comparison that skips nothing
    // makes each time, takes milliseconds in a release build, so these comparisons, as
    // many as they are, take minutes then; skipping children that share storage and
    // stopping at the first difference takes milliseconds. The limit fails the test if
    // either is lost.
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
    var firstLeafReplaced = original
    firstLeafReplaced.children[0].children[0].children[0].children[0].children[0] =
      Node(id: "other", kind: .text)

    var comparisons = 0
    for _ in 0..<100_000 {
      if original == copy && original != firstLeafReplaced {
        comparisons += 1
      }
    }

    #expect(comparisons == 100_000)
  }
}
