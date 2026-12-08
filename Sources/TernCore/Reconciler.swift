public import TernWire

/// The reconciler of one surface: given each view the program draws, the frame
/// operations that turn the last view it accepted into this one.
///
/// It is the surface's alone, as the frames are: one owner gives it views in order and
/// sends what it returns in the surface's frames, in that order.
public struct Reconciler: ~Copyable {
  /// The id of the surface whose frames the operations are for, the parent of the
  /// regions they add.
  public let surface: String
  /// The last view accepted, the one the next is reconciled against; empty before the
  /// first.
  public private(set) var document: ReconciledDocument

  /// The reconciler of the surface whose id is `surface`, which has drawn nothing yet.
  public init(surface: String) {
    self.surface = surface
    document = ReconciledDocument()
  }

  /// Reconciles `view` against the last view accepted: the operations, in order, that
  /// turn that one into this, which is then the last view. None when nothing changed.
  /// A view in which two siblings derive one id, or a node would be deeper than
  /// ``/TernWire/TSPProtocol/depthLimit`` levels (64, the surface being the first and a
  /// region's root the second), is refused whole: nothing is to be sent, and the last
  /// view stays. The refusal ends at the first node past the limit, with no recursion,
  /// however deep the view nests.
  public mutating func reconcile(_ view: SurfaceRegions) throws(ReconciliationError)
    -> [FrameOperation]
  {
    let next = try document.reconciling(view)
    defer { document = next }
    return document.operations(to: next, surface: surface)
  }

  /// Removes the regions a surface's close removes, `dock` and `layer`, from the last
  /// view, keeping `main`: after the surface closes with `keep`, the view that reopens it
  /// reconciles against what the terminal still holds.
  public mutating func removeTransientRegions() {
    document.removeTransientRegions()
  }
}

#if compiler(>=6.4)
  extension Reconciler: Equatable {}
#endif
