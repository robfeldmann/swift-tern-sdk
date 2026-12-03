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
}
