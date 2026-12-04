import Foundation
import TernCore
import TernWire

/// Views nested to a chosen depth, built and taken apart without recursion, for the tests
/// of ``TSPProtocol/depthLimit``.
enum DeepViews {
  /// The regions' names, as a frame adds them.
  static let regions = ["main", "dock", "layer"]

  /// A chain of `levels` nodes, each the only child of the one above, the root first.
  /// Built from the bottom, in a loop, so no level recurses.
  static func chain(levels: Int) -> Node {
    var node = Node(id: "", kind: "col", props: [:], children: [])
    for _ in 1..<max(levels, 1) {
      node = Node(id: "", kind: "col", props: [:], children: [node])
    }
    return node
  }

  /// A view whose `region` is `root`, the other regions absent.
  static func view(_ region: String, _ root: Node) -> SurfaceRegions {
    switch region {
    case "main": SurfaceRegions(main: root)
    case "dock": SurfaceRegions(dock: root)
    default: SurfaceRegions(layer: root)
    }
  }

  /// The root of `region` in `view`.
  static func root(_ region: String, of view: SurfaceRegions) -> Node? {
    switch region {
    case "main": view.main
    case "dock": view.dock
    default: view.layer
    }
  }

  /// The id a region's node at `level` derives in ``chain(levels:)``: the region's name
  /// and a `.0` for each level below the region's root, which is level 2.
  static func id(_ region: String, level: Int) -> String {
    region + String(repeating: ".0", count: level - 2)
  }

  /// Takes `node` apart level by level, so releasing it does not recurse as releasing a
  /// node's children would. Nothing else may hold the node's arrays.
  static func dismantle(_ node: inout Node) {
    while !node.children.isEmpty {
      let below = node.children.removeLast()
      node = below
    }
  }

  /// Takes apart the regions of `view`, as ``dismantle(_:)`` does.
  static func dismantle(_ view: inout SurfaceRegions) {
    for region in [\SurfaceRegions.main, \.dock, \.layer] {
      if var root = view[keyPath: region] {
        view[keyPath: region] = nil
        dismantle(&root)
      }
    }
  }

  /// Runs `work` on a thread with a stack of `stackKiB` KiB, and gives what it gives.
  static func onThread(
    stackKiB: Int, _ work: @escaping @Sendable () -> Bool
  ) async -> Bool {
    await withCheckedContinuation { continuation in
      let thread = Thread {
        continuation.resume(returning: work())
      }
      thread.stackSize = stackKiB * 1_024
      thread.start()
    }
  }
}
