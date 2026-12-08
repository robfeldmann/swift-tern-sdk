public import TernWire

/// A surface's three regions, `main`, `dock` and `layer`, each the root of a tree of the
/// wire's nodes, or nil for a region the view leaves out.
///
/// Given to the reconciler, the regions are a view, and a node's ``/TernWire/Node/id`` is
/// not read: the reconciler derives every id from the node's place. A region's root takes
/// the region's name, `main`, and a child takes its parent's id, a dot, and its key: its
/// `key` prop when that is a string, the string as it is; when it is a number, the number
/// in decimal, a float as the Rust SDK writes it (`1.0`, `0.00001`, `1e+16`); otherwise
/// the child's index among its siblings. A ``ReconciledDocument`` holds the regions with
/// those ids, at every level.
///
/// Two sets of regions are equal as their nodes are to `TernWire`, whose strings compare
/// by canonical equivalence; a ``ReconciledDocument`` compares its regions scalar for
/// scalar, as the frame operations do.
public struct SurfaceRegions: Equatable, Sendable {
  /// The `main` region: the flowing document, which scrolls with the pane and stays when
  /// the surface closes with `keep`.
  public var main: Node?
  /// The `dock` region: sticky at the pane's bottom while the surface is live, removed
  /// on close.
  public var dock: Node?
  /// The `layer` region: overlays floating above everything, removed on close.
  public var layer: Node?

  /// The regions given; a region not given is absent.
  public init(main: Node? = nil, dock: Node? = nil, layer: Node? = nil) {
    self.main = main
    self.dock = dock
    self.layer = layer
  }
}

extension SurfaceRegions {
  /// The id the reconciler derives for a child of the node whose id is `parent`: the
  /// parent's id, a dot, and the child's key, which is `key`, the child's `key` prop, a
  /// string as it is and a number in decimal, or else `index`, its place among its
  /// siblings. A region's root takes the region's name, `main`, `dock` or `layer`.
  public static func childID(parent: String, key: JSONValue?, index: Int) -> String {
    parent + "." + IdentityDerivation.key(key, at: index)
  }
}

extension SurfaceRegions {
  /// The regions' names, in the order a frame adds them, which is also their order in
  /// ``subscript(region:)``.
  static let names = ["main", "dock", "layer"]

  /// The region at `region` of ``names``.
  subscript(region: Int) -> Node? {
    get {
      switch region {
      case 0: main
      case 1: dock
      default: layer
      }
    }
    set {
      switch region {
      case 0: main = newValue
      case 1: dock = newValue
      default: layer = newValue
      }
    }
  }
}
