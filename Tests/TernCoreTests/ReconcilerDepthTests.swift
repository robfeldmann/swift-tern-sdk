import Foundation
import TernCore
import TernWire
import Testing

/// What the reconciler does with a view nested to a surface's limit, and past it:
/// ``TSPProtocol/depthLimit`` levels, the surface the first, so a region's tree may be 63
/// levels deep.
struct ReconcilerDepthTests {
  /// The levels a region's tree may hold: the limit less the surface.
  private static let allowed = TSPProtocol.depthLimit - 1

  @Test(arguments: DeepViews.regions)
  func `a region nested to the limit reconciles`(region: String) throws {
    var reconciler = Reconciler(surface: "s1")
    let operations = try reconciler.reconcile(
      DeepViews.view(region, DeepViews.chain(levels: Self.allowed)))

    #expect(operations.count == 1)
    #expect(DeepViews.root(region, of: reconciler.document.regions) != nil)
  }

  @Test(arguments: DeepViews.regions)
  func `a region nested one level deeper is refused, naming the node`(region: String) {
    var reconciler = Reconciler(surface: "s1")
    let deeper = DeepViews.view(region, DeepViews.chain(levels: Self.allowed + 1))

    // The node at level 65 is the only child of the one at level 64.
    #expect(
      throws: ReconciliationError.tooDeep(
        limit: TSPProtocol.depthLimit,
        parent: DeepViews.id(region, level: TSPProtocol.depthLimit), key: "0")
    ) {
      try reconciler.reconcile(deeper)
    }
    #expect(reconciler.document == ReconciledDocument())
  }

  @Test
  func `of the nodes past the limit the first written is named`() {
    // Under `main`, in order: a branch just within the limit, one a level too deep, and
    // one deeper still. Each branch's root is at level 3.
    let root = Node(
      id: "", kind: "col", props: [:],
      children: [
        DeepViews.chain(levels: Self.allowed - 1),
        DeepViews.chain(levels: Self.allowed),
        DeepViews.chain(levels: Self.allowed + 5),
      ])
    var reconciler = Reconciler(surface: "s1")

    #expect(
      throws: ReconciliationError.tooDeep(
        limit: TSPProtocol.depthLimit,
        parent: "main.1" + String(repeating: ".0", count: TSPProtocol.depthLimit - 3),
        key: "0")
    ) {
      try reconciler.reconcile(SurfaceRegions(main: root))
    }
  }

  @Test
  func `a refused view leaves the last one, which the next view reconciles against`()
    throws
  {
    func view(_ text: String) -> SurfaceRegions {
      SurfaceRegions(
        main: Node(
          id: "", kind: "col", props: [:],
          children: [
            Node(id: "", kind: "text", props: ["text": .string(text)], children: [])
          ]))
    }
    var reconciler = Reconciler(surface: "s1")
    _ = try reconciler.reconcile(view("a"))
    let last = reconciler.document

    #expect(throws: ReconciliationError.self) {
      try reconciler.reconcile(
        DeepViews.view("main", DeepViews.chain(levels: Self.allowed + 1)))
    }
    #expect(reconciler.document == last)

    var fresh = Reconciler(surface: "s1")
    _ = try fresh.reconcile(view("a"))
    let next = try reconciler.reconcile(view("ab"))
    #expect(next == (try fresh.reconcile(view("ab"))))
    #expect(next.count == 1, "a text edit, not the whole region added again")
  }

  // An exit test starts a process of its own, which iOS does not allow.
  #if !os(iOS)
    @Test
    func `a view nested 100,000 deep is refused on a stack of 512 KiB`() async {
      // A stack too small ends the process, on every platform, so the work runs in a
      // process of its own: an overflow fails this test, and the run goes on.
      await #expect(processExitsWith: .success) {
        let passed = await DeepViews.onThread(stackKiB: 512) {
          var view = DeepViews.view("main", DeepViews.chain(levels: 100_000))
          var reconciler = Reconciler(surface: "s1")
          var thrown: ReconciliationError?
          do throws(ReconciliationError) {
            _ = try reconciler.reconcile(view)
          } catch {
            thrown = error
          }
          let named = ReconciliationError.tooDeep(
            limit: TSPProtocol.depthLimit,
            parent: DeepViews.id("main", level: TSPProtocol.depthLimit), key: "0")
          let kept = reconciler.document == ReconciledDocument()
          DeepViews.dismantle(&view)
          return thrown == named && kept
        }
        if !passed {
          exit(EXIT_FAILURE)
        }
      }
    }
  #endif
}
