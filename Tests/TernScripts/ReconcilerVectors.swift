import Foundation
package import TernCore
package import TernWire

/// The reconciler's vector files in `Tests/Vectors/`, read as every vector is: split on
/// the byte `\n` alone, since a line may hold a raw U+2028, U+2029 or U+0085.
package enum ReconcilerVectors {
  /// A vector that is not of the shape its file's section in `docs/guides/oracles.md`
  /// gives.
  package struct Malformed: Error, CustomStringConvertible {
    package var description: String

    /// A malformation that `description` says.
    package init(description: String) {
      self.description = description
    }
  }

  /// The lines of the vector file `name`, each parsed. A file that is absent or empty
  /// fails.
  package static func lines(_ name: String) throws -> [JSONValue] {
    let file = URL(filePath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appending(path: "Vectors/\(name)")
    let data = try Data(contentsOf: file)
    let lines = try data.split(separator: UInt8(ascii: "\n")).map { row in
      try JSONValue(parsing: Array(row))
    }
    guard !lines.isEmpty else {
      throw Malformed(description: "\(name) holds no line")
    }
    return lines
  }

  /// The field `name` of `line`, which must have it.
  package static func field(_ name: String, of line: JSONValue) throws -> JSONValue {
    guard case .object(let fields) = line, let value = fields[name] else {
      throw Malformed(description: "no `\(name)` in \(text(line))")
    }
    return value
  }

  /// The string field `name` of `line`.
  package static func string(_ name: String, of line: JSONValue) throws -> String {
    guard case .string(let value) = try field(name, of: line) else {
      throw Malformed(description: "`\(name)` is not a string")
    }
    return value
  }

  /// A view as a case's `input` or a pair's regions writes it, as the reconciler is
  /// given it: null, or an object of regions, each null or a node. A node's `id`, if it
  /// has one, is not kept: the reconciler derives every id.
  package static func view(_ json: JSONValue) throws -> SurfaceRegions {
    switch json {
    case .null:
      return SurfaceRegions()
    case .object(let regions):
      return SurfaceRegions(
        main: try regions["main"].flatMap(node), dock: try regions["dock"].flatMap(node),
        layer: try regions["layer"].flatMap(node))
    default:
      throw Malformed(description: "a view that is neither null nor an object")
    }
  }

  /// The node `json` writes, without an id; null is no node. Empty or null `p` and `c`
  /// are none, and so is a `c` that is an empty object, as a Luau table writes it.
  private static func node(_ json: JSONValue) throws -> Node? {
    guard case .object(let fields) = json else {
      guard json == .null else {
        throw Malformed(description: "a node that is not an object")
      }
      return nil
    }
    guard case .string(let kind) = fields["k"] else {
      throw Malformed(description: "a node without a string `k`")
    }
    var props: [String: JSONValue] = [:]
    switch fields["p"] {
    case nil, .null?:
      break
    case .object(let given)?:
      props = given
    default:
      throw Malformed(description: "`p` that is not an object")
    }
    var children: [Node] = []
    switch fields["c"] {
    case nil, .null?:
      break
    case .object(let given)? where given.isEmpty:
      break
    case .array(let given)?:
      children = try given.map { child in
        guard let child = try node(child) else {
          throw Malformed(description: "a null child")
        }
        return child
      }
    default:
      throw Malformed(description: "`c` that is not an array")
    }
    return Node(id: "", kind: Kind(rawValue: kind), props: props, children: children)
  }

  /// Whether a view as a case writes it after the SDK built it is a refusal.
  package static func isRefusal(_ json: JSONValue) -> Bool {
    guard case .object(let fields) = json else {
      return false
    }
    return fields["refused"] != nil
  }

  /// A document's regions as a vector writes them: `{"main", "dock", "layer"}`, null
  /// for a region absent, every node with its id.
  package static func json(_ document: ReconciledDocument) -> JSONValue {
    let regions = document.regions
    return [
      "dock": regions.dock?.json ?? .null, "layer": regions.layer?.json ?? .null,
      "main": regions.main?.json ?? .null,
    ]
  }

  /// The operations as a vector writes them.
  package static func json(_ operations: [FrameOperation]) -> JSONValue {
    .array(operations.map(\.json))
  }

  /// The bytes of `json`, keys sorted: two values with the same bytes are the same,
  /// scalar for scalar, as `JSONValue`'s `==`, which compares strings by canonical
  /// equivalence, would not say.
  package static func bytes(_ json: JSONValue) -> [UInt8] {
    json.encoded()
  }

  /// `json` as text, to show in a failure.
  package static func text(_ json: JSONValue) -> String {
    String(validating: json.encoded(), as: UTF8.self) ?? "\(json)"
  }
}
