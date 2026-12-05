// An optional Boolean prop is absent, `true` or `false` on the wire, and absent means the
// program says nothing about it.
// swiftlint:disable discouraged_optional_boolean

/// The props of a `chart` node of `kind` `scatter`: dots on two axes, with an optional
/// Pareto frontier, a log x axis, units and axis names, and a ringed point.
///
/// A prop of another type than omp's `tsp.ts` (19.4.1) gives it, or a `frontier` it does
/// not name, is not an error: it stays in ``otherFields`` as it arrived and reads
/// as absent, as the terminal ignores a value it does not understand. A `points`
/// element that is not a point (an object with a numeric `x` and `y`) is left out. A
/// number is written as an integer when it is one. The props of the other chart kinds
/// (`series`, `size`, …) and the common ones (`kind`, `role`, …) are kept in
/// ``otherFields``.
public struct ScatterChartProps: JSONRepresentable {
  /// The dots (`points`).
  public var points: [ChartPoint]
  /// The corner better points lie toward (`frontier`); absent draws no line.
  public var frontier: ChartFrontier?
  /// Whether the x axis is logarithmic (`xLog`), base 10.
  public var xLog: Bool?
  /// The x axis's unit (`xUnit`), printed as `unit` prints values.
  public var xUnit: String?
  /// The y axis's unit (`yUnit`).
  public var yUnit: String?
  /// The x axis's name (`xLabel`).
  public var xLabel: String?
  /// The y axis's name (`yLabel`).
  public var yLabel: String?
  /// The id of the point drawn ringed (`selected`).
  public var selected: String?
  /// The props other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The props as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("points", collection: points.map { $0.json })
    writer.set("frontier", frontier?.rawValue)
    writer.set("xLog", xLog)
    writer.set("xUnit", xUnit)
    writer.set("yUnit", yUnit)
    writer.set("xLabel", xLabel)
    writer.set("yLabel", yLabel)
    writer.set("selected", selected)
    return writer.json
  }

  /// The props of a scatter chart of `points`.
  public init(
    points: [ChartPoint] = [], frontier: ChartFrontier? = nil, xLog: Bool? = nil,
    xUnit: String? = nil, yUnit: String? = nil, xLabel: String? = nil,
    yLabel: String? = nil, selected: String? = nil, otherFields: [String: JSONValue] = [:]
  ) {
    self.points = points
    self.frontier = frontier
    self.xLog = xLog
    self.xUnit = xUnit
    self.yUnit = yUnit
    self.xLabel = xLabel
    self.yLabel = yLabel
    self.selected = selected
    self.otherFields = otherFields
  }

  /// Reads a scatter chart's props.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "p")
    points =
      reader.tolerant("points") { value in
        guard case .array(let elements) = value, !elements.isEmpty else {
          return nil
        }
        return elements.compactMap { try? ChartPoint(json: $0) }
      } ?? []
    frontier = reader.tolerant("frontier") { value in
      JSONValue.readString(value).flatMap(ChartFrontier.init(rawValue:))
    }
    xLog = reader.tolerant("xLog", JSONValue.readBool)
    xUnit = reader.tolerant("xUnit", JSONValue.readString)
    yUnit = reader.tolerant("yUnit", JSONValue.readString)
    xLabel = reader.tolerant("xLabel", JSONValue.readString)
    yLabel = reader.tolerant("yLabel", JSONValue.readString)
    selected = reader.tolerant("selected", JSONValue.readString)
    otherFields = reader.others
  }
}

/// The corners a scatter chart's better points lie toward (`frontier`).
public enum ChartFrontier: String, Sendable {
  /// Lower x and lower y are better.
  case downLeft = "down-left"
  /// Higher x and lower y are better.
  case downRight = "down-right"
  /// Lower x and higher y are better.
  case upLeft = "up-left"
  /// Higher x and higher y are better.
  case upRight = "up-right"
}

/// One dot of a scatter chart.
public struct ChartPoint: JSONRepresentable {
  /// The point's id (`id`): a click on a point that has one sends `select` with it.
  public var id: String?
  /// The x value (`x`); a point under a log axis with `x ≤ 0` is not drawn.
  public var x: Double
  /// The y value (`y`).
  public var y: Double
  /// The dot's size (`size`), at least 0: its area grows with `size` over the largest
  /// in the chart; absent draws the smallest dot.
  public var size: Double?
  /// The text drawn beside a frontier, tagged or selected dot, and the tooltip's head
  /// (`label`).
  public var label: String?
  /// The group the dot belongs to (`group`): dots of one group share a color.
  public var group: String?
  /// A short word drawn above the label (`tag`).
  public var tag: String?
  /// The tag's tone (`tone`), a name such as `success`; kept as it arrived.
  public var tone: String?
  /// The tooltip (`title`), replacing the generated `label · x · y`.
  public var title: String?
  /// The point's fields other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The point as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("id", id)
    writer.set("x", x)
    writer.set("y", y)
    writer.set("size", size)
    writer.set("label", label)
    writer.set("group", group)
    writer.set("tag", tag)
    writer.set("tone", tone)
    writer.set("title", title)
    return writer.json
  }

  /// A point at `x`, `y`.
  public init(
    x: Double, y: Double, id: String? = nil, size: Double? = nil, label: String? = nil,
    group: String? = nil, tag: String? = nil, tone: String? = nil, title: String? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.id = id
    self.x = x
    self.y = y
    self.size = size
    self.label = label
    self.group = group
    self.tag = tag
    self.tone = tone
    self.title = title
    self.otherFields = otherFields
  }

  /// Reads a point; one without a numeric `x` and `y` is an error.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "point")
    guard let x = reader.tolerant("x", JSONValue.readNumber),
      let y = reader.tolerant("y", JSONValue.readNumber)
    else {
      throw WireError.malformed(field: "point", expected: "a numeric x and y")
    }
    self.x = x
    self.y = y
    id = reader.tolerant("id", JSONValue.readString)
    size = reader.tolerant("size", JSONValue.readNumber)
    label = reader.tolerant("label", JSONValue.readString)
    group = reader.tolerant("group", JSONValue.readString)
    tag = reader.tolerant("tag", JSONValue.readString)
    tone = reader.tolerant("tone", JSONValue.readString)
    title = reader.tolerant("title", JSONValue.readString)
    otherFields = reader.others
  }
}

extension Node {
  /// The props of a `chart` node of `kind` `scatter`, or nil for a node of another kind
  /// or another chart.
  public var scatterProps: ScatterChartProps? {
    kind == .chart && props["kind"] == "scatter"
      ? try? ScatterChartProps(json: .object(props)) : nil
  }
}

// swiftlint:enable discouraged_optional_boolean
