import CustomDump
import TernWire
import Testing

/// A pane's cell size is a pair of numbers, as the Rust and TypeScript SDKs read it: a
/// whole number or one with a fraction. A `w` or `h` that is absent or not a number is
/// not a cell size this package reads.
@Suite(.timeLimit(.minutes(1)))
struct CellSizeTests {
  private static func json(_ text: String) throws -> JSONValue {
    try JSONValue(parsing: Array(text.utf8))
  }

  @Test
  func `a cell with a fraction is read, and written back with the fraction`() throws {
    let json = try Self.json(#"{"w":7.5,"h":15}"#)
    let cell = try CellSize(json: json)

    #expect(cell == CellSize(width: 7.5, height: 15))
    expectNoDifference(cell.json, json)
    #expect(cell.json.encoded() == json.encoded())
  }

  @Test
  func `a cell written with a fraction of zero is read as a whole number`() throws {
    let cell = try CellSize(json: Self.json(#"{"w":8.0,"h":16.0}"#))

    #expect(cell.width == 8 && cell.height == 16)
    expectNoDifference(cell.json, try Self.json(#"{"w":8,"h":16}"#))
  }

  @Test
  func `a cell that keeps its other fields writes them back`() throws {
    let json = try Self.json(#"{"w":7.5,"h":15,"scale":2}"#)
    let cell = try CellSize(json: json)

    #expect(cell == CellSize(width: 7.5, height: 15, otherFields: ["scale": 2]))
    expectNoDifference(cell.json, json)
  }

  @Test(arguments: [
    #"{"w":"8","h":16}"#, #"{"w":8,"h":"16"}"#, #"{"w":null,"h":16}"#, #"{"w":8}"#,
    #"{"h":16}"#, "{}", "[]", "8",
  ])
  func `a w or h that is absent or not a number is not a cell size`(_ text: String) throws
  {
    let json = try Self.json(text)

    #expect(throws: WireError.self) { try CellSize(json: json) }
  }
}
