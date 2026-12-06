import CustomDump
import TernCore
import TernScripts
import TernWire
import Testing

/// The SDKs' own tests of their reconcilers, ported: what each test holds of a
/// reconciler, with the wire's nodes for the SDK's builders. What a test holds of
/// slots' API, of handlers and of routing an event is the core of a view's, which builds
/// on this reconciler and holds the rest.
struct ReconcilerPortTests {
  /// A node of `kind` with `props` and `children`, without an id, as a view gives it.
  private static func node(
    _ kind: Kind, _ props: [String: JSONValue] = [:], _ children: [Node] = []
  ) -> Node {
    Node(id: "", kind: kind, props: props, children: children)
  }

  /// A `text` node of `text`, keyed `key` if given.
  private static func text(_ text: String, key: JSONValue? = nil) -> Node {
    var props: [String: JSONValue] = ["text": .string(text)]
    props["key"] = key
    return node("text", props)
  }

  /// A view whose `main` is a `col` of `children`, as the SDKs make a view of a list.
  private static func main(_ children: [Node]) -> SurfaceRegions {
    SurfaceRegions(main: node("col", [:], children))
  }

  /// Entry `index` of a long list, keyed `e<index>`: its text and a label.
  private static func entry(_ index: Int, _ text: String) -> Node {
    node("col", ["key": .string("e\(index)")], [Self.text(text), Self.text("tap")])
  }

  /// The children of `main` in `document`.
  private static func entries(of document: ReconciledDocument) -> [Node] {
    document.regions.main?.children ?? []
  }

  @Test
  func `two siblings that derive one id refuse the view, naming the parent and the key`()
  {
    let cases: [(JSONValue, JSONValue, String)] = [
      ("a", "a", "a"), (7, "7", "7"), ("a.b", "a.b", "a.b"),
    ]
    for (first, second, key) in cases {
      let col = Self.node(
        "col", [:], [Self.text("x", key: first), Self.text("y", key: second)])
      #expect(throws: ReconciliationError.duplicateID(parent: "main", key: key)) {
        try ReconciledDocument(SurfaceRegions(main: col))
      }
      #expect(throws: ReconciliationError.duplicateID(parent: "main.0", key: key)) {
        try ReconciledDocument(Self.main([col]))
      }
    }
    #expect(throws: ReconciliationError.duplicateID(parent: "main", key: "x")) {
      try ReconciledDocument(
        Self.main([Self.text("a", key: "x"), Self.text("b", key: "x")]))
    }
  }

  @Test func `an integer key derives its id in decimal`() throws {
    let document = try ReconciledDocument(
      Self.main([
        Self.text("a", key: -42), Self.text("b", key: .integer(.max)),
        Self.text("c", key: .integer(.min)),
      ]))
    #expect(
      Self.entries(of: document).map(\.id) == [
        "main.-42", "main.9223372036854775807", "main.-9223372036854775808",
      ])
  }

  @Test func `a refused view leaves the last view, which the next reconciles against`()
    throws
  {
    var reconciler = Reconciler(surface: "s1")
    _ = try reconciler.reconcile(Self.main([Self.entry(1, "one")]))
    let first = reconciler.document
    #expect(throws: ReconciliationError.duplicateID(parent: "main", key: "e2")) {
      try reconciler.reconcile(Self.main([Self.entry(2, "two"), Self.entry(2, "again")]))
    }
    #expect(reconciler.document == first)
    #expect(try reconciler.reconcile(Self.main([Self.entry(1, "one")])).isEmpty)
  }

  @Test func `a view with two siblings of one id is refused whole and sends nothing`() {
    let views = [
      Self.main([
        Self.node("md", ["key": "a", "text": "x"]),
        Self.node("md", ["key": "a", "text": "y"]),
      ]),
      Self.main([
        Self.node("col", [:], [Self.text("a", key: "x"), Self.text("b", key: "x")])
      ]),
    ]
    for view in views {
      var reconciler = Reconciler(surface: "s1")
      #expect(throws: ReconciliationError.self) { try reconciler.reconcile(view) }
      #expect(reconciler.document == ReconciledDocument())
    }
  }

  @Test func `a view that changes one entry of many keeps the others as built`() throws {
    var entries = (0..<500).map { Self.entry($0, "entry \($0)") }
    var reconciler = Reconciler(surface: "s1")
    _ = try reconciler.reconcile(Self.main(entries))
    let first = reconciler.document
    let before = entries
    entries[250] = Self.entry(250, "entry 250, edited")
    let operations = try reconciler.reconcile(Self.main(entries))
    let second = reconciler.document
    expectNoDifference(
      operations, [.text(id: "main.e250.0", mode: .append, text: ", edited")])
    // Every entry but the one edited is the node the first view built, unbuilt again.
    let pairs = zip(Self.entries(of: first), Self.entries(of: second))
    let rebuilt = pairs.enumerated().compactMap { index, pair in
      pair.0.children.span.isIdentical(to: pair.1.children.span) ? nil : index
    }
    #expect(rebuilt == [250])
    // The same documents and operations as views reconciled afresh.
    let fresh = try ReconciledDocument(Self.main(entries))
    #expect(second == fresh)
    #expect(
      operations
        == (try ReconciledDocument(Self.main(before))).operations(
          to: fresh, surface: "s1"))

    // A dropped entry is deleted.
    let fewer = Array(entries[..<499])
    #expect(try reconciler.reconcile(Self.main(fewer)) == [.delete(id: "main.e499")])

    // The same root again is kept whole, and gives nothing.
    let root = Self.node("col", [:], fewer)
    _ = try reconciler.reconcile(SurfaceRegions(main: root))
    let fourth = reconciler.document
    #expect(try reconciler.reconcile(SurfaceRegions(main: root)).isEmpty)
    let fourthChildren = try #require(fourth.regions.main).children
    let fifthChildren = try #require(reconciler.document.regions.main).children
    let shared = fourthChildren.span.isIdentical(to: fifthChildren.span)
    #expect(shared)
  }

  @Test func `reordered and inserted children give what views reconciled afresh give`()
    throws
  {
    let entries = (0..<6).map { Self.entry($0, "entry \($0)") }
    var reconciler = Reconciler(surface: "s1")
    _ = try reconciler.reconcile(Self.main(entries))
    let next = [
      entries[3], entries[0], entries[1], Self.entry(9, "new"),
      Self.entry(4, "entry 4, edited"), entries[5],
    ]
    let operations = try reconciler.reconcile(Self.main(next))
    let fresh = try ReconciledDocument(Self.main(next))
    #expect(reconciler.document == fresh)
    expectNoDifference(
      operations,
      try ReconciledDocument(Self.main(entries)).operations(to: fresh, surface: "s1"))
    #expect(
      Self.entries(of: reconciler.document).map(\.id) == [
        "main.e3", "main.e0", "main.e1", "main.e9", "main.e4", "main.e5",
      ])
  }

  @Test
  func `removing the transient regions keeps main, which a view of it leaves alone`()
    throws
  {
    var document = try ReconciledDocument(
      SurfaceRegions(
        main: Self.node("col", [:], [Self.text("kept")]),
        dock: Self.node("col", [:], [Self.text("draft")]),
        layer: Self.node("col", [:], [Self.text("dialog")])))
    let main = document.regions.main
    document.removeTransientRegions()
    expectNoDifference(document.regions, SurfaceRegions(main: main))
    let next = try ReconciledDocument(Self.main([Self.text("kept")]))
    #expect(document.operations(to: next, surface: "s1").isEmpty)
  }

  @Test func `a view already arranged comes through with its ids`() throws {
    let card = Self.node(
      "card",
      ["key": "panel", "head": "main.panel.head", "end": "main.panel.end"],
      [
        Self.text("body"), Self.text("Jobs", key: "head"),
        Self.node("button", ["key": "end", "text": "Reload"]),
      ])
    let document = try ReconciledDocument(Self.main([card]))
    let built = try #require(Self.entries(of: document).first)
    #expect(built.props["head"] == "main.panel.head")
    #expect(built.props["end"] == "main.panel.end")
    #expect(
      built.children.map(\.id) == ["main.panel.0", "main.panel.head", "main.panel.end"])
    #expect(built.children[2].props["text"] == "Reload")
  }

  @Test func `a string prop with no child to name stays as the view gave it`() throws {
    let document = try ReconciledDocument(
      Self.main([Self.node("card", ["head": "Plain"])]))
    let built = try #require(Self.entries(of: document).first)
    #expect(built.props["head"] == "Plain")
    #expect(built.children.isEmpty)
  }

  @Test func `a node's actions reach the document as the view gave them`() throws {
    let actions: JSONValue = ["click": "open=one=two", "dblclick": "open=other"]
    let document = try ReconciledDocument(
      Self.main([Self.node("text", ["text": "open", "actions": actions])]))
    let built = try #require(Self.entries(of: document).first)
    #expect(built.id == "main.0")
    #expect(built.props["actions"] == actions)
  }

  @Test func `a text that grows is appended, and a child that is new is added`() throws {
    var reconciler = Reconciler(surface: "s1")
    _ = try reconciler.reconcile(
      Self.main([Self.node("md", ["text": "Checking", "key": "m"])]))
    let operations = try reconciler.reconcile(
      Self.main([
        Self.node("md", ["text": "Checking the build", "key": "m"]), Self.node("rule"),
      ]))
    #expect(
      ReconcilerVectors.text(ReconcilerVectors.json(operations))
        == #"[["add","main.1","main",null,{"id":"main.1","k":"rule"}],"#
        + #"["text","main.m","append"," the build"]]"#)
  }

  @Test func `a nested prop that changes is set whole`() throws {
    var spans: JSONValue = [["t": "a"]]
    var reconciler = Reconciler(surface: "s1")
    _ = try reconciler.reconcile(Self.main([Self.node("text", ["spans": spans])]))
    spans = [["t": "b"]]
    let operations = try reconciler.reconcile(
      Self.main([Self.node("text", ["spans": spans])]))
    expectNoDifference(operations, [.set(id: "main.0", props: ["spans": [["t": "b"]]])])
  }
}
