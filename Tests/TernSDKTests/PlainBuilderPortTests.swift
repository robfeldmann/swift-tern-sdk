import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// What the ports' tests assert of a builder's node and of the text `plain` writes for it,
/// in one test: the props the SDK's builders write, and `plain` of the element.
///
/// `plain` follows the Rust SDK, so each test holds Rust's text where a port writes
/// another: a table's meter cell has a bar of ten cells, and none when it holds `parts`
/// and no `value`, as `docs/guides/oracles.md` says under `plain`.
struct PlainBuilderPortTests {
  /// A meter cell, the wire it goes out as, and the text `plain` writes for it.
  struct MeterCellCase: Sendable {
    var cell: TableCell
    var wire: JSONValue
    var text: String
  }

  /// The table of one column `m` and one row whose cells are `cells`.
  private static func meterTable(
    _ cells: [TableCell], id: (Int) -> String = { "\($0)" }
  ) -> Table<SampleAction> {
    Table(
      columns: [TableColumn("m")],
      rows: cells.enumerated().map { index, cell in
        TableRow(id(index), cells: ["m": cell])
      })
  }

  /// Follows the TypeScript test of a `json`: it carries its value and its open levels, and
  /// `plain` prints it pretty.
  @Test
  func `a json carries its value and open levels and plain prints it pretty`() {
    let json = JSON<SampleAction>(["a": 1], open: 1)
    expectNoDifference(
      Port.json(json), ["k": "json", "p": ["value": ["a": 1], "open": 1]])
    expectNoDifference(plain(json, columns: 80), "{\n  \"a\": 1\n}\n")
  }

  /// Follows the TypeScript test of a table's meter cells: the wrapper `meter` goes out on
  /// the wire, and `plain` writes a bar for the value and, where TypeScript writes a bar
  /// of the parts (`[######--] 75%`, 8 cells), nothing for a meter of parts alone, as Rust
  /// does.
  @Test
  func `a table's meter cell goes out in its wrapper and plain writes its bar`() {
    let value = Table<SampleAction>(
      columns: [TableColumn("usage")],
      rows: [TableRow("a", cells: ["usage": .meter(0.5, help: "Half")])])
    expectNoDifference(
      Port.props(value)["rows"],
      [["id": "a", "cells": ["usage": ["meter": ["value": 0.5, "title": "Half"]]]]])
    expectNoDifference(plain(value, columns: 80), "[#####-----] 50%\n")

    let parts = Table<SampleAction>(
      columns: [TableColumn("usage")],
      rows: [
        TableRow("a", cells: ["usage": .meter(parts: [MeterPart(0.25), MeterPart(0.5)])])
      ])
    expectNoDifference(plain(parts, columns: 80), "\n")
  }

  /// Follows the TypeScript test of cited spans: a text with the `note` look and a span of
  /// a source with a title go out as written, and `plain` numbers the markers by the
  /// order of first appearance and by the numbers the sources are given.
  @Test
  func `cited spans go out as written and plain writes numbered markers`() {
    let pnpm = Citation("https://pnpm.io/cli/install", title: "pnpm install")
    let note = Text<SampleAction>(
      TextSpan("The lockfile drifted").cite(pnpm), " after the bump."
    ).cite(.note)
    expectNoDifference(
      Port.json(note),
      [
        "k": "text",
        "p": [
          "cite": "note",
          "spans": [
            [
              "t": "The lockfile drifted",
              "cite": ["href": "https://pnpm.io/cli/install", "title": "pnpm install"],
            ],
            " after the bump.",
          ],
        ],
      ])
    expectNoDifference(
      plain(note, columns: 80), "The lockfile drifted[1] after the bump.\n")

    let numbered = Text<SampleAction>(
      TextSpan("A").cite(Citation("h1"), Citation("h2", number: 1)), " and ",
      TextSpan("B").cite(Citation("h1")))
    expectNoDifference(plain(numbered, columns: 80), "A[2][1] and B[2]\n")
  }

  /// Follows the Go test of the meter cells in the `ui` package: a cell with neither a
  /// value nor parts, a value of 0 and two parts go out in the wrapper `meter` as they are
  /// given, and `plain` writes the cell of a row `r` as a bar, or as nothing for the cells
  /// with no value, where Go writes a bar of dashes and one of the two parts.
  @Test(arguments: [
    MeterCellCase(cell: .meter(), wire: ["meter": [:]], text: "\n"),
    MeterCellCase(
      cell: .meter(0), wire: ["meter": ["value": 0.0]], text: "[----------] 0%\n"),
    MeterCellCase(
      cell: .meter(parts: [MeterPart(0.25), MeterPart(0.5)]),
      wire: ["meter": ["parts": [["value": 0.25], ["value": 0.5]]]], text: "\n"),
  ])
  func
    `a table's meter cell without a value or with parts keeps its wire and plain writes it`(
      _ meterCase: MeterCellCase
    )
  {
    let table = Self.meterTable([meterCase.cell]) { _ in "r" }
    expectNoDifference(
      Port.props(table)["rows"], [["id": "r", "cells": ["m": meterCase.wire]]])
    expectNoDifference(plain(table, columns: 80), meterCase.text)
  }

  /// Follows the Python test of the typed meter cells: a cell of a value goes out as
  /// `{"meter": {"value": 0.5}}`, and `plain` writes `[#####-----] 50%` for it; for a cell
  /// of two parts, which Python writes as the same bar, `plain` writes an empty line, as
  /// Rust does.
  @Test
  func `typed meter cells go out as written and plain writes the bar of a value`() {
    let table = Self.meterTable([
      .meter(0.5), .meter(parts: [MeterPart(0.2), MeterPart(0.3)]),
    ])
    expectNoDifference(
      Port.props(table)["rows"],
      [
        ["id": "0", "cells": ["m": ["meter": ["value": 0.5]]]],
        [
          "id": "1",
          "cells": ["m": ["meter": ["parts": [["value": 0.2], ["value": 0.3]]]]],
        ],
      ])
    expectNoDifference(plain(table, columns: 80), "[#####-----] 50%\n\n")
  }
}
