import CustomDump
import TernSDK
import TernWire
import Testing

@testable import ask

/// The ids of `node` and its descendants, in the order the outline lists them.
func ids(of node: Node) -> [String] {
  [node.id] + node.children.flatMap { ids(of: $0) }
}

/// The nodes of `node` and its descendants, in the order the outline lists them.
func nodes(of node: Node) -> [Node] {
  [node] + node.children.flatMap { nodes(of: $0) }
}

/// The `ask` example's form and its answer line, with no Tern and no terminal.
@Suite struct AskExampleTests {
  /// What the form submits, and the line the example prints for it: the three sizes, and
  /// the values that name none.
  static let submitted: [[String: JSONValue]] = [
    ["size": .string("s")],
    ["size": .string("m")],
    ["size": .string("l")],
    [:],
    ["size": .array([.string("s"), .string("l")])],
    ["size": .string("xl")],
  ]

  /// The line for each of `submitted`, in the same order.
  static let lines: [String] = [
    "Picked Small (s).",
    "Picked Medium (m).",
    "Picked Large (l).",
    "No size picked.",
    "No size picked.",
    "No size picked.",
  ]

  /// The form's ids, as the TypeScript example's outline snapshot lists them.
  @Test func `the form has the ids of the TypeScript outline`() throws {
    let main = try #require(askPage().render().regions.main)
    expectNoDifference(
      ids(of: main),
      [
        "main", "main.ask", "main.ask.q", "main.ask.sizes",
        "main.ask.sizes.s", "main.ask.sizes.s.r", "main.ask.sizes.s.t",
        "main.ask.sizes.m", "main.ask.sizes.m.r", "main.ask.sizes.m.t",
        "main.ask.sizes.l", "main.ask.sizes.l.r", "main.ask.sizes.l.t",
        "main.ask.go",
      ])
  }

  /// The example reads only the values a submit carries: its three radios send nothing
  /// of their own, and each submitted value gives its line or `No size picked.`.
  @Test(arguments: zip(Self.submitted, Self.lines))
  func `the ask example reads only the submitted values`(
    values: [String: JSONValue], line: String
  ) throws {
    let rendering = askPage().render()
    let radios = nodes(of: try #require(rendering.regions.main))
      .filter { $0.props["type"] == .string("radio") }
    #expect(radios.count == 3)
    for radio in radios {
      #expect(!rendering.handlers.ids.contains(radio.id))
    }
    expectNoDifference(answerLine(values), line)
  }
}
