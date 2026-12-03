import CustomDump
import TernWire
import Testing

/// The `chart` kind's `scatter` as omp's `tsp.ts` (19.4.1) has it: its props and its
/// points, each read into the value that models it and written back to equal JSON, and
/// the `select` event a click on a point sends.
@Suite(.timeLimit(.minutes(1)))
struct ScatterShapesTests {
  /// A scatter chart with every prop the reference names, and one of its own.
  private static let body = """
    {"id":"main.frontier","k":"chart","p":{"kind":"scatter","frontier":"up-left",
      "xLog":true,"xUnit":"$","yUnit":"%","xLabel":"$/M","yLabel":"Int",
      "selected":"fast","size":"lg","role":"omp.frontier",
      "points":[
        {"id":"fast","x":0.25,"y":71.5,"size":120,"label":"Fast","group":"Lab",
         "tag":"fastest","tone":"success","title":"Fast · $0.25/M","hint":1},
        {"x":12,"y":88}]}}
    """

  private static func node(_ body: String) throws -> Node {
    try Node(json: JSONValue(parsing: Array(body.utf8)))
  }

  @Test
  func `a scatter chart's props read as its points, frontier, axes and selection`()
    throws
  {
    let json = try JSONValue(parsing: Array(Self.body.utf8))
    let node = try Node(json: json)

    #expect(node.json == json)
    expectNoDifference(
      node.scatterProps,
      ScatterChartProps(
        points: [
          ChartPoint(
            x: 0.25, y: 71.5, id: "fast", size: 120, label: "Fast", group: "Lab",
            tag: "fastest", tone: "success", title: "Fast · $0.25/M",
            otherFields: ["hint": 1]),
          ChartPoint(x: 12, y: 88),
        ], frontier: .upLeft, xLog: true, xUnit: "$", yUnit: "%", xLabel: "$/M",
        yLabel: "Int", selected: "fast",
        otherFields: ["kind": "scatter", "size": "lg", "role": "omp.frontier"]))
    #expect(
      try node.scatterProps.map { try ScatterChartProps(json: $0.json) }
        == node.scatterProps)
    #expect(node.scatterProps?.json == .object(node.props))
  }

  @Test
  func `the four corners of the frontier read by their names`() throws {
    let corners = try ["up-left", "up-right", "down-left", "down-right"].map { name in
      try Self.node(
        #"{"id":"a","k":"chart","p":{"kind":"scatter","frontier":"\#(name)"}}"#
      )
      .scatterProps?.frontier
    }

    #expect(corners == [.upLeft, .upRight, .downLeft, .downRight])
  }

  @Test
  func `points alone are a chart with no frontier, no log axis and no units`() throws {
    let node = try Self.node(
      #"{"id":"a","k":"chart","p":{"kind":"scatter","points":[{"x":1,"y":2}]}}"#)

    expectNoDifference(
      node.scatterProps,
      ScatterChartProps(
        points: [ChartPoint(x: 1, y: 2)], otherFields: ["kind": "scatter"]))
    #expect(node.scatterProps?.frontier == nil)
    #expect(node.scatterProps?.xLog == nil)
  }

  @Test
  func `a chart of another kind or a node of another kind has no scatter props`()
    throws
  {
    #expect(
      try Self.node(#"{"id":"a","k":"chart","p":{"kind":"bars","series":[1]}}"#)
        .scatterProps == nil)
    #expect(
      try Self.node(#"{"id":"a","k":"chart","p":{"series":[1]}}"#).scatterProps == nil)
    #expect(
      Node(id: "a", kind: .col, props: ["kind": "scatter"]).scatterProps == nil)
  }

  @Test
  func `a value of another type or an unknown frontier is kept, never fatal`() throws {
    let body = """
      {"id":"a","k":"chart","p":{"kind":"scatter","frontier":"left","xLog":"yes",
        "xUnit":3,"yLabel":false,"selected":7,"points":"none"}}
      """
    let node = try Self.node(body)
    let props = try #require(node.scatterProps)

    #expect(props.frontier == nil)
    #expect(props.xLog == nil)
    #expect(props.xUnit == nil)
    #expect(props.yLabel == nil)
    #expect(props.selected == nil)
    #expect(props.points.isEmpty)
    #expect(props.json == .object(node.props))
  }

  @Test
  func `an element of the points that is no point is left out`() throws {
    let node = try Self.node(
      """
      {"id":"a","k":"chart","p":{"kind":"scatter",
        "points":[3,{"x":1},{"x":"1","y":2},{"y":2},{"x":4,"y":5,"id":"d"}]}}
      """)

    expectNoDifference(
      node.scatterProps?.points, [ChartPoint(x: 4, y: 5, id: "d")])
  }

  @Test
  func `a point's field of another type is kept, never fatal`() throws {
    let node = try Self.node(
      """
      {"id":"a","k":"chart","p":{"kind":"scatter",
        "points":[{"x":1,"y":2,"id":7,"size":"big","label":null,"tone":true}]}}
      """)
    let point = try #require(node.scatterProps?.points.first)

    #expect(point.id == nil)
    #expect(point.size == nil)
    #expect(point.tone == nil)
    #expect(
      point.json == ["x": 1, "y": 2, "id": 7, "size": "big", "label": nil, "tone": true])
  }

  @Test
  func `an empty point list and a number with a fraction of zero write back whole`()
    throws
  {
    let node = try Self.node(
      """
      {"id":"a","k":"chart","p":{"kind":"scatter","points":[{"x":2.0,"y":0,"size":0}]}}
      """
    )
    let point = try #require(node.scatterProps?.points.first)

    #expect(point.x == 2)
    #expect(point.size == 0)
    #expect(point.json == ["x": 2, "y": 0, "size": 0])
    #expect(
      try Self.node(#"{"id":"a","k":"chart","p":{"kind":"scatter","points":[]}}"#)
        .scatterProps?.json == ["kind": "scatter", "points": []])
  }

  @Test
  func `a click on a point is a select event with the point's id as its item`() throws {
    let body = #"{"ev":"select","sf":"s1","id":"main.frontier","item":"fast"}"#
    let message = try TerminalMessage(verb: "e", body: Array(body.utf8))

    #expect(
      try JSONValue(parsing: message.encodedBody())
        == JSONValue(parsing: Array(body.utf8)))
    guard case .event(.select(let event)) = message else {
      Issue.record("an `e` message with `ev` `select` is a select event")
      return
    }
    #expect(event.id == "main.frontier")
    #expect(event.item == "fast")
  }
}
