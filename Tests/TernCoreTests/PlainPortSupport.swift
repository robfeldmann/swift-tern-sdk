import TernCore
import TernScripts
import TernWire
import Testing

/// What the ports' tests of `plain` read of a view: the nodes as the wire writes them
/// (`{"main": …}` of `{k, p, c}` nodes without ids), and the text `plain` writes at a
/// width.
enum PlainPort {
  /// A view in JSON, the width it is written at, and the lines of its text.
  struct Case: Sendable, CustomTestStringConvertible {
    /// The case's name.
    var name: String
    /// The width `plain` is given.
    var columns: Int
    /// The view as JSON.
    var view: String
    /// The lines of the text, each ended by a newline.
    var lines: [String]

    var testDescription: String { name }

    init(_ name: String, columns: Int, view: String, lines: [String]) {
      self.name = name
      self.columns = columns
      self.view = view
      self.lines = lines
    }

    /// Holds `plain` of the view to its lines.
    func expect() throws {
      try PlainPort.expect(view: view, columns: columns, lines: lines)
    }
  }

  /// The text `plain` writes for the view `view` at `columns`.
  static func text(_ view: String, columns: Int) throws -> String {
    var reconciler = Reconciler(surface: "s1")
    _ = try reconciler.reconcile(
      ReconcilerVectors.view(JSONValue(parsing: Array(view.utf8))))
    return plain(reconciler.document.regions, columns: columns)
  }

  /// Holds `plain` of `view` at `columns` to `lines`, each ended by a newline, scalar for
  /// scalar.
  static func expect(
    view: String, columns: Int, lines: [String],
    sourceLocation: SourceLocation = #_sourceLocation
  ) throws {
    let want = lines.map { $0 + "\n" }.joined()
    let got = try text(view, columns: columns)
    #expect(
      Array(got.unicodeScalars) == Array(want.unicodeScalars),
      "plain wrote \(got.debugDescription), not \(want.debugDescription)",
      sourceLocation: sourceLocation)
  }
}
