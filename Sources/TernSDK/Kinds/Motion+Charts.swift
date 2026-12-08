import TernWire

/// A level drawn as a bar, a ring or a block grid, or stacked parts that split a whole
/// (`meter`). Thresholds color it warn or bad; ticks point out a limit on the track.
/// It is named by its `value` as a percentage, or by its parts' sum. Without a value or
/// parts, the track is dashed and the meter unknown.
public struct Meter<Action>: Element {
  /// This meter, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A meter at `value` (`value`, 0-1, clamped), unknown when it is nil.
  public init(_ value: Double? = nil) {
    anyElement = AnyElement(kind: "meter")
    anyElement.set("value", value)
  }

  /// A meter of stacked `parts` (`parts`), left to right, clockwise on a ring. Each is
  /// clamped so they never sum past 1; a part that would overflow is cut and later parts
  /// get 0. The common `help(_:)` gives the tooltip, else it is the parts' summary. The
  /// `value` (`value`) is not drawn while there are parts; it is the level the
  /// ``thresholds(_:)`` read.
  public init(parts: [MeterPart], value: Double? = nil) {
    anyElement = AnyElement(kind: "meter")
    anyElement.set("parts", parts)
    anyElement.set("value", value)
  }

  /// This meter drawn as `style` (`style`): a ``MeterStyle/bar`` by default. Tern never
  /// picks it from the value.
  public func style(_ style: MeterStyle) -> Self {
    setting("style", style)
  }

  /// This meter at `size` (`size`): ``MeterSize/sm`` by default.
  public func size(_ size: MeterSize) -> Self {
    setting("size", size)
  }

  /// This block grid with exactly `count` cells in one row (`steps`, 1-20); for
  /// ``MeterStyle/blocks`` only.
  public func steps(_ count: Int) -> Self {
    setting("steps", count)
  }

  /// This meter drawn in the warn or bad color from `thresholds` (`thresholds`): at or
  /// above `bad` it reads bad, else at or above `warn` it warns. It needs a value, and
  /// wins over the node's `tone`.
  public func thresholds(_ thresholds: Thresholds) -> Self {
    setting("thresholds", thresholds)
  }

  /// This meter with ticks `marks` on its track (`marks`); out-of-range ones are ignored.
  public func marks(_ marks: [MeterMark]) -> Self {
    setting("marks", marks)
  }

  /// This meter with `label` after its shape (`label`), usually the value.
  public func label(_ label: some SpansConvertible) -> Self {
    setting("label", label.spans)
  }

  /// This meter with `total` after its label (`total`), usually the whole, dimmer.
  public func total(_ total: some SpansConvertible) -> Self {
    setting("total", total.spans)
  }
}

/// Series data drawn by Tern: a heatmap, a bar chart, a sparkline, a line or area, or a
/// donut (`chart`). It is a figure; with a `summary` its plain text names it and a
/// summary line appears under it. Tern rebuilds a heatmap when any prop changes, so keep
/// heatmaps small; the other kinds update in place and replay their arrival only when
/// they first appear or change shape. The program owns the data: send new series to
/// move it.
public struct Chart<Action>: Element {
  /// This chart, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A node of `kind`.
  private init(kind: String) {
    anyElement = AnyElement(kind: "chart")
    anyElement.set("kind", kind)
  }

  /// A heatmap, a calendar-style grid of cells in four shades of the chart's `token`
  /// (`cells`): each row of intensities 0-1, the widest row setting the column count. A
  /// nil or missing cell draws transparent. Label it with ``rows(_:)``, ``cols(_:)``
  /// and ``tips(_:)``.
  public init(heatmap cells: [[Double?]]) {
    self.init(kind: "heatmap")
    anyElement.set("cells", grid(cells) { $0.map(JSONValue.number) ?? .null })
  }

  /// A bar chart with one bar per entry, sharing the row's width (`series`).
  public init(bars: [ChartBar]) {
    self.init(kind: "bars")
    anyElement.set("series", bars)
  }

  /// A one-line row of thin bars, a trend beside a number (`series`).
  public init(spark: [ChartBar]) {
    self.init(kind: "spark")
    anyElement.set("series", spark)
  }

  /// A line of one series over time (`series`), over a soft area of its color, with its
  /// last value beside the plot; a gap breaks the line.
  public init(line points: [ChartValue]) {
    self.init(kind: "line")
    anyElement.set("series", points)
  }

  /// A one-series ``init(line:)-([ChartValue])`` of the numbers `values`, in order.
  public init(line values: some Sequence<Double>) {
    self.init(kind: "line")
    anyElement.set("series", values.map { ChartValue($0) })
  }

  /// A one-series ``init(line:)-([ChartValue])`` of the numbers `values`, a nil one a
  /// gap.
  public init(line values: some Sequence<Double?>) {
    self.init(kind: "line")
    anyElement.set("series", values.map { ChartValue($0) })
  }

  /// Several lines over the same time and value domain (`series`), with legend chips
  /// above and no last value.
  public init(lines series: [ChartSeries]) {
    self.init(kind: "line")
    anyElement.set("series", series)
  }

  /// Like a one-series ``init(line:)-([ChartValue])`` of points, with a fuller fill under
  /// the line.
  public init(area points: [ChartValue]) {
    self.init(kind: "area")
    anyElement.set("series", points)
  }

  /// A one-series ``init(area:)`` of the numbers `values`, in order.
  public init(area values: some Sequence<Double>) {
    self.init(kind: "area")
    anyElement.set("series", values.map { ChartValue($0) })
  }

  /// A one-series ``init(area:)`` of the numbers `values`, a nil one a gap.
  public init(area values: some Sequence<Double?>) {
    self.init(kind: "area")
    anyElement.set("series", values.map { ChartValue($0) })
  }

  /// Like ``init(lines:)`` of several series, with a fuller fill under every series.
  public init(areas series: [ChartSeries]) {
    self.init(kind: "area")
    anyElement.set("series", series)
  }

  /// A ring of segments over a faint track, the total in its middle, with a legend beside
  /// it (`series`): one segment per entry, clockwise from the top, sized by its share of
  /// the total.
  public init(donut segments: [ChartSegment]) {
    self.init(kind: "donut")
    anyElement.set("series", segments)
  }

  /// This chart at `size` (`size`): ``MeterSize/md`` by default. A spark is always one
  /// line.
  public func size(_ size: MeterSize) -> Self {
    setting("size", size)
  }

  /// This chart filled with `token` (`token`): its bars, its cells, the first series of a
  /// line or area, the first segment of a donut; the other series and segments take the
  /// chart's palette.
  public func token(_ token: SpanToken) -> Self {
    setting("token", token)
  }

  /// This chart with `summary` under it and as its accessible name (`summary`).
  public func summary(_ summary: some SpansConvertible) -> Self {
    setting("summary", summary.spans)
  }

  /// This chart with `unit` written after every value Tern prints (`unit`): a currency
  /// symbol leads the number, `%` and the like attach to it, other units follow a space.
  public func unit(_ unit: String) -> Self {
    setting("unit", unit)
  }

  /// This line or area showing, or hiding, its last value beside the plot (`last`).
  public func last(_ show: Bool) -> Self {
    setting("last", show)
  }

  /// This line or area with `text` beside its last point instead of the value (`last`).
  public func last(_ text: some SpansConvertible) -> Self {
    setting("last", text.spans)
  }

  /// This line or area with `labels` under its points (`labels`), the first at the plot's
  /// left edge and the last at its right; an empty label leaves a point unlabelled, and
  /// more than 8 are thinned evenly.
  public func labels(_ labels: [String]) -> Self {
    setting("labels", labels)
  }

  /// This bar, spark, line or area chart with the value domain `min` and `max` fixed
  /// (`min`, `max`), outside which values are clamped. A bound not given is left as it
  /// was; without them the domain runs from 0 to just above the largest value.
  public func domain(min: Double? = nil, max: Double? = nil) -> Self {
    modified { element in
      if let min {
        element.set("min", min)
      }
      if let max {
        element.set("max", max)
      }
    }
  }

  /// This chart with reference lines `marks` across it (`marks`), in value units.
  public func marks(_ marks: [ChartMark]) -> Self {
    setting("marks", marks)
  }

  /// This donut with `total` in its middle instead of the sum of its values (`total`).
  public func total(_ total: some SpansConvertible) -> Self {
    setting("total", total.spans)
  }

  /// This donut with `caption` under its total (`caption`).
  public func caption(_ caption: some SpansConvertible) -> Self {
    setting("caption", caption.spans)
  }

  /// This heatmap with a label per row (`rows`): `["Mon", "", "Wed"]`.
  public func rows(_ labels: [String]) -> Self {
    setting("rows", labels)
  }

  /// This heatmap with month labels above its columns (`cols`); entries missing either
  /// field are skipped.
  public func cols(_ cols: [ChartCol]) -> Self {
    setting("cols", cols)
  }

  /// This heatmap with a tooltip per cell (`tips`), indexed like its cells; nil is none.
  public func tips(_ tips: [[String?]]) -> Self {
    setting("tips", grid(tips) { $0.map(JSONValue.string) ?? .null })
  }
}

/// `rows` as a JSON array of arrays, each cell made by `cell`.
private func grid<Cell>(_ rows: [[Cell]], _ cell: (Cell) -> JSONValue) -> JSONValue {
  .array(rows.map { .array($0.map(cell)) })
}
