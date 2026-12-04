public import TernWire

/// A view the reconciler accepted: its regions with an id derived for every node, and
/// the view as given, so the next view reconciles against it.
///
/// Two documents give the frame operations that turn one into the other
/// (``operations(to:surface:)``), as the Rust SDK's reconciler gives them. A view is
/// accepted when no two siblings in it derive one id; a view refused leaves the document
/// it was reconciled against as it was.
///
/// The next view keeps, unbuilt, every node it shares with this one at the same id: one
/// whose children are the same array, unchanged since this view gave it, with the same
/// kind and props. Such a node diffs at no cost, so a view that changes one text in a
/// large tree costs the path to that text, when the tree's unchanged nodes are the
/// nodes this view gave.
public struct ReconciledDocument: Equatable, Sendable {
  /// The regions, each node with its derived id: what a frame of
  /// ``operations(to:surface:)`` from an empty document adds.
  public private(set) var regions: SurfaceRegions
  /// The regions as the view gave them, whose nodes the next view may share.
  private(set) var sources: SurfaceRegions

  /// The empty document, the one before a surface's first frame: no region.
  public init() {
    regions = SurfaceRegions()
    sources = SurfaceRegions()
  }

  /// The document of `view`, whose nodes' ids are derived from their places; a view
  /// in which two siblings derive one id is refused.
  public init(_ view: SurfaceRegions) throws(ReconciliationError) {
    self = try Self().reconciling(view)
  }

  /// Two documents are equal when their regions hold the same nodes, whatever views gave
  /// them: the same ids, kinds and props, scalar for scalar, as the frame operations
  /// compare them, so none turn one into the other. A precomposed letter is not the
  /// letter followed by its combining mark, as it is to ``SurfaceRegions``' equality.
  /// Nodes kept from the last view compare at no cost.
  public static func == (lhs: Self, rhs: Self) -> Bool {
    SurfaceRegions.names.indices.allSatisfy { region in
      switch (lhs.regions[region], rhs.regions[region]) {
      case (nil, nil): true
      case (let left?, let right?): left.isIdentical(to: right)
      default: false
      }
    }
  }

  /// The document of `view`, reconciled against this one: the nodes `view` shares with
  /// this document's view at the same id are kept as built, and the rest built. A view
  /// in which two siblings derive one id is refused, and this document stays as it is.
  public func reconciling(_ view: SurfaceRegions) throws(ReconciliationError) -> Self {
    var next = Self()
    next.regions = try IdentityDerivation.regions(view, last: self)
    next.sources = view
    return next
  }

  /// The operations, in order, that turn this document into `next` on the surface whose
  /// id is `surface`: a frame's `ops`. None when the two are one.
  public func operations(to next: Self, surface: String) -> [FrameOperation] {
    OperationDiff.operations(from: regions, to: next.regions, surface: surface)
  }

  /// Removes `dock` and `layer`, the regions a surface's close removes, keeping `main`:
  /// what a surface closed with `keep` holds, against which the view that reopens it
  /// reconciles.
  public mutating func removeTransientRegions() {
    for region in 1..<SurfaceRegions.names.count {
      regions[region] = nil
      sources[region] = nil
    }
  }
}
