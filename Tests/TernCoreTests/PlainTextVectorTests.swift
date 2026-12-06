import Foundation
import TernCore
import TernWire
import Testing

/// `plain` held to the Rust SDK's: the text of `Tests/Vectors/plain-text-rust.jsonl` for
/// the last document of each page of `elements-documents.jsonl` at 40, 80 and 120
/// columns, and for each case of `Oracles/plain-cases.json` at its widths.
///
/// A line of the vector is compared scalar for scalar, but where the view holds a `json`
/// node: the Rust SDK writes an object's keys in the order it was built, which a Swift
/// object does not keep, so `plain` writes them in UTF-8 order and such a view's lines
/// are compared as a sorted list of lines, each without a comma that ends it.
///
/// `unknown-kind-children` is the one case whose `follow` is neither port; `plain` writes
/// a node of a kind it does not know as Rust does, its children twice, and is held to
/// Rust's line.
struct PlainTextVectorTests {
  /// The widths of a page, and of a case that names none.
  private static let widths = [40, 80, 120]

  /// The Rust vector's text, by case or page name and width.
  private static func expectedTexts() throws -> [String: String] {
    var texts: [String: String] = [:]
    for line in try ReconcilerVectors.lines("plain-text-rust.jsonl") {
      let name = try ReconcilerVectors.string("name", of: line)
      guard case .integer(let columns) = try ReconcilerVectors.field("cols", of: line)
      else {
        throw ReconcilerVectors.Malformed(
          description: "`cols` of \(name) is not an integer")
      }
      let key = "\(name)@\(columns)"
      guard texts[key] == nil else {
        throw ReconcilerVectors.Malformed(description: "\(key) twice")
      }
      texts[key] = try ReconcilerVectors.string("text", of: line)
    }
    return texts
  }

  /// Whether a node, or one under it, is of kind `json`.
  private static func holdsJSON(_ node: Node?) -> Bool {
    guard let node else {
      return false
    }
    return node.kind.rawValue == "json" || node.children.contains { holdsJSON($0) }
  }

  /// The lines of `text` without the comma that may end each, sorted: the lines of a
  /// text whose objects' keys may come in another order, a comma following whichever
  /// member comes last.
  private static func sortedLines(_ text: String) -> [[UInt8]] {
    text.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
      .map { line in
        Array(line.last == UInt8(ascii: ",") ? line.dropLast() : line[...])
      }
      .sorted { $0.lexicographicallyPrecedes($1) }
  }

  /// Holds `regions`' `plain` at `columns` to the Rust SDK's text, and counts it as held.
  private static func hold(
    _ regions: SurfaceRegions, name: String, columns: Int, expected: [String: String],
    held: inout Int
  ) {
    let key = "\(name)@\(columns)"
    guard let want = expected[key] else {
      Issue.record("\(key): the Rust vector has no such line")
      return
    }
    let got = plain(regions, columns: columns)
    let json = [regions.main, regions.dock, regions.layer].contains { holdsJSON($0) }
    let same =
      json
      ? sortedLines(got) == sortedLines(want) : Array(got.utf8) == Array(want.utf8)
    #expect(
      same, "\(key): plain wrote \(got.debugDescription), Rust \(want.debugDescription)")
    held += 1
  }

  /// The node a page's document writes, with its ids, or nil for a region it lacks.
  private static func node(_ json: JSONValue) throws -> Node? {
    json == .null ? nil : try Node(json: json)
  }

  @Test
  func `plain of each page's document equals the Rust SDK's at 40, 80 and 120 columns`()
    throws
  {
    let expected = try Self.expectedTexts()
    var held = 0
    for line in try ReconcilerVectors.lines("elements-documents.jsonl") {
      let page = try ReconcilerVectors.string("page", of: line)
      let document = try ReconcilerVectors.field("document", of: line)
      let regions = SurfaceRegions(
        main: try Self.node(ReconcilerVectors.field("main", of: document)),
        dock: try Self.node(ReconcilerVectors.field("dock", of: document)),
        layer: try Self.node(ReconcilerVectors.field("layer", of: document)))
      for columns in Self.widths {
        Self.hold(
          regions, name: "page-\(page)", columns: columns, expected: expected, held: &held
        )
      }
    }
    #expect(held == 27)
  }

  @Test
  func `plain of each case's view equals the Rust SDK's at its widths`() throws {
    let expected = try Self.expectedTexts()
    let file = URL(filePath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appending(path: "Oracles/plain-cases.json")
    guard
      case .array(let cases) = try JSONValue(parsing: Array(Data(contentsOf: file)))
    else {
      throw ReconcilerVectors.Malformed(description: "plain-cases.json is not an array")
    }
    var held = 0
    for entry in cases {
      let name = try ReconcilerVectors.string("case", of: entry)
      var columnsList = Self.widths
      if case .object(let fields) = entry, case .array(let given)? = fields["cols"] {
        columnsList = given.compactMap { value in
          if case .integer(let columns) = value { columns } else { nil }
        }
      }
      var reconciler = Reconciler(surface: "s1")
      _ = try reconciler.reconcile(
        ReconcilerVectors.view(ReconcilerVectors.field("view", of: entry)))
      for columns in columnsList {
        Self.hold(
          reconciler.document.regions, name: name, columns: columns, expected: expected,
          held: &held)
      }
    }
    #expect(held == 210)
  }
}
