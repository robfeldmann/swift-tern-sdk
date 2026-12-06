import CustomDump
import TernCore
import TernScripts
import TernWire
import Testing

/// What the reconciler does that neither the ports' tests nor the vectors hold.
struct ReconcilerTests {
  /// `é` as one scalar, the precomposed letter.
  private static let composed = "\u{E9}"
  /// `é` as two scalars, the letter and its combining mark: equal to ``composed`` as a
  /// `String`, not as the bytes a frame carries.
  private static let decomposed = "e\u{301}"

  /// A view whose `main` is a `col` of `children`, which take no id of their own.
  private static func main(_ children: [Node]) -> SurfaceRegions {
    SurfaceRegions(main: Node(id: "", kind: "col", props: [:], children: children))
  }

  /// A child of `kind` with `props`.
  private static func node(_ kind: Kind, _ props: [String: JSONValue]) -> Node {
    Node(id: "", kind: kind, props: props, children: [])
  }

  @Test func `a text that differs only in its scalars is another document, replaced`()
    throws
  {
    let composed = try ReconciledDocument(
      Self.main([Self.node("text", ["text": .string(Self.composed)])]))
    let decomposed = try ReconciledDocument(
      Self.main([Self.node("text", ["text": .string(Self.decomposed)])]))
    #expect(composed.regions == decomposed.regions)
    #expect(composed != decomposed)
    #expect(
      ReconcilerVectors.bytes(
        ReconcilerVectors.json(composed.operations(to: decomposed, surface: "s1")))
        == ReconcilerVectors.bytes(
          ReconcilerVectors.json([
            .text(id: "main.0", mode: .replace, text: Self.decomposed)
          ])))
  }

  @Test func `a prop renamed to its other scalars is set, and the old name removed`()
    throws
  {
    var reconciler = Reconciler(surface: "s1")
    _ = try reconciler.reconcile(
      Self.main([Self.node("box", [Self.composed: 1])]))
    let operations = try reconciler.reconcile(
      Self.main([Self.node("box", [Self.decomposed: 1])]))
    // One `set` cannot hold both names, which a dictionary of `String` takes as one.
    let expected: [FrameOperation] = [
      .set(id: "main.0", props: [Self.decomposed: 1]),
      .set(id: "main.0", props: [Self.composed: .null]),
    ]
    #expect(
      ReconcilerVectors.bytes(ReconcilerVectors.json(operations))
        == ReconcilerVectors.bytes(ReconcilerVectors.json(expected)))
  }

  // The SDKs and omp's wire count `doc` as a text kind, as `Kind.isText` does, so its
  // `text` changes by the `text` operation; the reference's Documents page, fetched 21
  // November 2026, does not count it.
  @Test func `a doc whose text grows is appended, as the SDKs and the wire count doc`()
    throws
  {
    var reconciler = Reconciler(surface: "s1")
    _ = try reconciler.reconcile(Self.main([Self.node("doc", ["text": "# Plan"])]))
    let operations = try reconciler.reconcile(
      Self.main([Self.node("doc", ["text": "# Plan\n\nStep one"])]))
    expectNoDifference(
      operations, [.text(id: "main.0", mode: .append, text: "\n\nStep one")])
  }

  @Test func `two children keyed as the last view's second refuse the view`() throws {
    var reconciler = Reconciler(surface: "s1")
    _ = try reconciler.reconcile(
      Self.main([Self.node("text", ["key": "a"]), Self.node("text", ["key": "b"])]))
    let last = reconciler.document
    #expect(throws: ReconciliationError.duplicateID(parent: "main", key: "b")) {
      try reconciler.reconcile(
        Self.main([Self.node("text", ["key": "b"]), Self.node("text", ["key": "b"])]))
    }
    #expect(reconciler.document == last)
  }
}
