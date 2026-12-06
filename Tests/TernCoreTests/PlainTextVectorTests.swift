import Foundation
import TernCore
import TernScripts
import TernWire
import Testing

/// `plain` held to the Rust SDK's: the text of `Tests/Vectors/plain-text-rust.jsonl` for
/// the last document of each page of `elements-documents.jsonl` at 40, 80 and 120
/// columns, and for each case of `Oracles/plain-cases.json` at its widths. Every line is
/// compared scalar for scalar; the Rust program sorts a `json` node's keys, as `plain`
/// does, so the lines of such a view agree whole.
///
/// `plain` strips a string as the Go SDK does, where the Rust SDK strips only an `ansi`
/// text and the lines of `rows` (and leaves a BEL or a sequence that BEL ends in any other
/// string), so the two cases whose text the two strips write differently, `text-scalars`
/// (a BEL in a `text`) and `ansi-strip` (an APC sequence that BEL ends, of which Go removes
/// the introducer and leaves the payload), are held to the Rust text with that one change,
/// `strippedAsGo`; the six lines (the two cases at three widths) are counted, so a seventh
/// is noticed.
///
/// `unknown-kind-children` is the one case whose `follow` is `neither`: Rust writes the
/// child of a kind `plain` does not know twice, and `plain` once, so the case is held to
/// the text `plain` is meant to write, `unknownKindText`, and to no line of the vector.
/// The page `work` holds the same kind and is held to the Rust vector with that child's
/// line once.
struct PlainTextVectorTests {
  /// The widths of a page, and of a case that names none.
  private static let widths = [40, 80, 120]

  /// What `plain` writes for `unknown-kind-children`, a kind it does not know holding an
  /// `ansi` child: the child once.
  private static let unknownKindText = "acme  api-1  1/1\nafter\n"

  /// What the Go strip writes where the Rust SDK's text differs, by case name: the Rust
  /// text's fragment and the fragment `plain` writes for it.
  private static let strippedAsGo = [
    "text-scalars": (rust: "and\u{07}bell", go: "andbell"),
    "ansi-strip": (rust: "link xctl", go: "linkapc xctl"),
  ]

  /// The number of lines of the Rust vector held after `strippedAsGo`.
  private static let strippedLines = 6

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

  /// Holds `regions`' `plain` at `columns` to the Rust SDK's text, and counts it as held.
  private static func hold(
    _ regions: SurfaceRegions, name: String, columns: Int, expected: [String: String],
    held: inout Int, stripped: inout Int, follows: String = "rust"
  ) {
    let key = "\(name)@\(columns)"
    guard let vector = expected[key] else {
      Issue.record("\(key): the Rust vector has no such line")
      return
    }
    var want = vector
    if Array(follows.utf8) == Array("neither".utf8) {
      want = Self.unknownKindText
    } else if Array(name.utf8) == Array("page-work".utf8) {
      // The page holds a `block`, a kind `plain` does not know, with a child that Rust
      // writes twice: the vector's two lines are the one that `plain` writes.
      let twice = "acme  api-1  1/1\nacme  api-1  1/1\n"
      #expect(vector.contains(twice), "\(key): the Rust vector writes the child twice")
      want = vector.replacingOccurrences(of: twice, with: "acme  api-1  1/1\n")
    }
    if let change = Self.strippedAsGo[name] {
      #expect(want.contains(change.rust), "\(key): the Rust vector lacks \(change.rust)")
      want = want.replacingOccurrences(of: change.rust, with: change.go)
      stripped += 1
    }
    let got = plain(regions, columns: columns)
    let same = Array(got.utf8) == Array(want.utf8)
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
    var stripped = 0
    for line in try ReconcilerVectors.lines("elements-documents.jsonl") {
      let page = try ReconcilerVectors.string("page", of: line)
      let document = try ReconcilerVectors.field("document", of: line)
      let regions = SurfaceRegions(
        main: try Self.node(ReconcilerVectors.field("main", of: document)),
        dock: try Self.node(ReconcilerVectors.field("dock", of: document)),
        layer: try Self.node(ReconcilerVectors.field("layer", of: document)))
      for columns in Self.widths {
        Self.hold(
          regions, name: "page-\(page)", columns: columns, expected: expected,
          held: &held,
          stripped: &stripped
        )
      }
    }
    #expect(held == 27)
    #expect(stripped == 0)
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
    var stripped = 0
    for entry in cases {
      let name = try ReconcilerVectors.string("case", of: entry)
      let follows = try ReconcilerVectors.string("follow", of: entry)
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
          held: &held, stripped: &stripped, follows: follows)
      }
    }
    #expect(held == 213)
    #expect(stripped == Self.strippedLines)
  }
}
