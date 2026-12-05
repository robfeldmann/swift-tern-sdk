import TernWire

/// A `spinner`'s indicator (`style`). Any other name draws ``braille``.
public struct SpinnerStyle: NamedValue, PropValue {
  /// A ten-frame braille glyph, the default.
  public static let braille = Self(rawValue: "braille")
  /// Three dots pulsing one after another.
  public static let dots = Self(rawValue: "dots")
  /// A dot circling a faint ring.
  public static let orbit = Self(rawValue: "orbit")
  /// omp's thinking glyph.
  public static let starburst = Self(rawValue: "starburst")

  /// The name.
  public let rawValue: String

  /// The style named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// How a `shimmer`'s band moves (`mode`). Any other name sweeps as ``classic``.
public struct ShimmerMode: NamedValue, PropValue {
  /// Sweeps left to right and restarts, the default.
  public static let classic = Self(rawValue: "classic")
  /// Bounces back and forth.
  public static let kitt = Self(rawValue: "kitt")

  /// The name.
  public let rawValue: String

  /// The mode named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The three colors of a `shimmer`'s sweep (`palette`), each a span token that names a
/// color (`.muted`, `.accent`, a theme token such as `"toolDiffAdded"`). A color left out,
/// unknown or naming no color (`.strong`) is the theme's text color.
public struct ShimmerPalette: Hashable, PropValue, Sendable {
  /// The color at the band's edges and outside it.
  let low: SpanToken?
  /// The color between the edge and the middle.
  let mid: SpanToken?
  /// The color at the band's middle.
  let high: SpanToken?

  var json: JSONValue {
    var fields: [String: JSONValue] = [:]
    fields["low"] = low?.json
    fields["mid"] = mid?.json
    fields["high"] = high?.json
    return .object(fields)
  }

  /// A sweep from `low` through `mid` to `high`.
  public init(low: SpanToken? = nil, mid: SpanToken? = nil, high: SpanToken? = nil) {
    self.low = low
    self.mid = mid
    self.high = high
  }
}

/// A `skeleton`'s look (`variant`). Any other name reads as ``shimmer``.
public struct SkeletonVariant: NamedValue, PropValue {
  /// Soft blocks with a band of light sweeping across them, the default.
  public static let shimmer = Self(rawValue: "shimmer")
  /// The blocks breathing slowly.
  public static let pulse = Self(rawValue: "pulse")
  /// Dashed outlines with no fill and no motion.
  public static let wire = Self(rawValue: "wire")

  /// The name.
  public let rawValue: String

  /// The variant named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// What a `skeleton` stands for (`shape`). Any other name reads as ``text``.
public struct SkeletonShape: NamedValue, PropValue {
  /// A disc beside a name line and a shorter line.
  public static let avatar = Self(rawValue: "avatar")
  /// One rounded rect filling the node.
  public static let block = Self(rawValue: "block")
  /// Stat tiles side by side.
  public static let card = Self(rawValue: "card")
  /// Table-like rows.
  public static let rows = Self(rawValue: "rows")
  /// Ragged lines of text, the default.
  public static let text = Self(rawValue: "text")

  /// The name.
  public let rawValue: String

  /// The shape named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// How an `elapsed` reads (`format`). Any other name reads as ``short``.
public struct ElapsedFormat: NamedValue, PropValue {
  /// `0:12`, `4:05` and `1:02:03`.
  public static let clock = Self(rawValue: "clock")
  /// `12.3s`, `4m 05s` and `1h 02m`, the default.
  public static let short = Self(rawValue: "short")

  /// The name.
  public let rawValue: String

  /// The format named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The rung an `effort` shows (`level`). Any other name is unresolved: the glyph draws a
/// dashed empty ring.
public struct EffortLevel: NamedValue, PropValue {
  /// No arc, 0/6.
  public static let off = Self(rawValue: "off")
  /// 1/6, muted.
  public static let minimal = Self(rawValue: "minimal")
  /// 2/6, in the info color.
  public static let low = Self(rawValue: "low")
  /// 3/6, in the accent color.
  public static let medium = Self(rawValue: "medium")
  /// 4/6, in the warning color.
  public static let high = Self(rawValue: "high")
  /// 5/6, in the error color.
  public static let xhigh = Self(rawValue: "xhigh")
  /// 6/6, a full ring on fire.
  public static let max = Self(rawValue: "max")
  /// Not resolved yet: a dashed empty ring.
  public static let auto = Self(rawValue: "auto")

  /// The name.
  public let rawValue: String

  /// The level named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `meter`'s shape (`style`). Any other name draws a ``bar``.
public struct MeterStyle: NamedValue, PropValue {
  /// A rounded track that grows along its width, the default.
  public static let bar = Self(rawValue: "bar")
  /// A grid of squares, 10 columns wide.
  public static let blocks = Self(rawValue: "blocks")
  /// A ring filling clockwise from 12 o'clock.
  public static let ring = Self(rawValue: "ring")

  /// The name.
  public let rawValue: String

  /// The style named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `meter`'s size (`size`). Any other name reads as ``sm``.
public struct MeterSize: NamedValue, PropValue {
  /// The small size, the default.
  public static let sm = Self(rawValue: "sm")
  /// The medium size.
  public static let md = Self(rawValue: "md")
  /// The large size.
  public static let lg = Self(rawValue: "lg")

  /// The name.
  public let rawValue: String

  /// The size named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A tick on a `meter`'s track (`marks`): a limit or a point of interest.
public struct MeterMark: Hashable, PropValue, Sendable {
  /// Where on the track, 0-1.
  let at: Double
  /// The tick's color.
  let tone: Tone?
  /// Its tooltip (bar ticks only).
  let title: String?
  /// The icon it draws, which breaks the track around it (bar only).
  let icon: IconName?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["at": .number(at)]
    fields["tone"] = tone?.json
    fields["title"] = title.map(JSONValue.string)
    fields["icon"] = icon?.json
    return .object(fields)
  }

  /// A tick at `at` (0-1, clamped), in `tone`, with the tooltip `title`, drawing `icon`
  /// on a bar. Block grids ignore marks.
  public init(
    at: Double, tone: Tone? = nil, title: String? = nil, icon: IconName? = nil
  ) {
    self.at = at
    self.tone = tone
    self.title = title
    self.icon = icon
  }
}

/// A `chart`'s size (`size`). Any other name draws ``md``.
public struct ChartSize: NamedValue, PropValue {
  /// The small size.
  public static let sm = Self(rawValue: "sm")
  /// The medium size, the default.
  public static let md = Self(rawValue: "md")
  /// The large size.
  public static let lg = Self(rawValue: "lg")

  /// The name.
  public let rawValue: String

  /// The size named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A horizontal reference line on a `bars`, `spark`, `line` or `area` chart (`marks`).
public struct ChartMark: Hashable, PropValue, Sendable {
  /// Where, in the chart's value units, clamped to the domain's edge.
  let value: Double
  /// The line's color, the muted foreground without one.
  let tone: Tone?
  /// Its tooltip.
  let title: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["value": .number(value)]
    fields["tone"] = tone?.json
    fields["title"] = title.map(JSONValue.string)
    return .object(fields)
  }

  /// A line at `value`, colored by `tone`, with the tooltip `title`.
  public init(_ value: Double, tone: Tone? = nil, title: String? = nil) {
    self.value = value
    self.tone = tone
    self.title = title
  }
}

/// A month label above a `heatmap`'s columns (`cols`).
public struct ChartCol: Hashable, PropValue, Sendable {
  /// The 0-based column it sits above.
  let at: Int
  /// The label.
  let label: String

  var json: JSONValue {
    .object(["at": .integer(at), "label": .string(label)])
  }

  /// The label `label` above column `at`.
  public init(at: Int, label: String) {
    self.at = at
    self.label = label
  }
}

/// A bar of a `bars` or `spark` chart (`series`).
public struct ChartBar: Hashable, PropValue, Sendable {
  /// The bar's value; a zero, negative or missing one draws a 1 px stub.
  let value: Double
  /// Its x label.
  let label: String?
  /// Its tooltip, else the label.
  let title: String?
  /// Fills this bar instead of the chart's token.
  let tone: Tone?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["value": .number(value)]
    fields["label"] = label.map(JSONValue.string)
    fields["title"] = title.map(JSONValue.string)
    fields["tone"] = tone?.json
    return .object(fields)
  }

  /// A bar of `value`, labeled `label`, with the tooltip `title`, filled in `tone`.
  public init(
    _ value: Double, label: String? = nil, title: String? = nil, tone: Tone? = nil
  ) {
    self.value = value
    self.label = label
    self.title = title
    self.tone = tone
  }
}

/// One point of a `line` or `area` chart (`series`), or of one series' `values`. A point
/// written as a number alone, `182` or `nil` for a gap, goes out as that number or `null`;
/// one with a label or a title goes out as an object.
public struct ChartPoint: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral,
  ExpressibleByNilLiteral, Hashable, PropValue, Sendable
{
  /// The point's value; none is a gap, where the line breaks.
  let value: Double?
  /// Its x label, when the chart has no `labels`.
  let label: String?
  /// Its tooltip.
  let title: String?

  var json: JSONValue {
    let number = value.map(JSONValue.number) ?? .null
    if label == nil, title == nil {
      return number
    }
    var fields: [String: JSONValue] = ["value": number]
    fields["label"] = label.map(JSONValue.string)
    fields["title"] = title.map(JSONValue.string)
    return .object(fields)
  }

  /// A point of `value`, a gap when it is nil, labeled `label`, with the tooltip `title`.
  public init(_ value: Double?, label: String? = nil, title: String? = nil) {
    self.value = value
    self.label = label
    self.title = title
  }

  /// A point of the number `value`.
  public init(floatLiteral value: Double) {
    self.init(value)
  }

  /// A point of the number `value`.
  public init(integerLiteral value: Int) {
    self.init(Double(value))
  }

  /// A gap.
  public init(nilLiteral: ()) {
    self.init(nil)
  }
}

/// One of several series of a `line` or `area` chart (`series`).
public struct ChartSeries: Hashable, PropValue, Sendable {
  /// Its legend chip and its part of the tooltip.
  let label: String
  /// Its color.
  let token: SpanToken?
  /// Its points, sharing x positions by index with the other series'.
  let values: [ChartPoint]

  var json: JSONValue {
    var fields: [String: JSONValue] = [
      "label": .string(label), "values": values.json,
    ]
    fields["token"] = token?.json
    return .object(fields)
  }

  /// A series named `label`, drawn in `token`, of `values`.
  public init(_ label: String, token: SpanToken? = nil, values: [ChartPoint]) {
    self.label = label
    self.token = token
    self.values = values
  }
}

/// A segment of a `donut` chart (`series`).
public struct ChartSegment: Hashable, PropValue, Sendable {
  /// Its size; a zero, negative or missing one draws no segment but keeps its legend row.
  let value: Double
  /// Its legend row.
  let label: String?
  /// Its color.
  let token: SpanToken?
  /// The tooltip it shares with its legend row.
  let title: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["value": .number(value)]
    fields["label"] = label.map(JSONValue.string)
    fields["token"] = token?.json
    fields["title"] = title.map(JSONValue.string)
    return .object(fields)
  }

  /// A segment of `value`, named `label`, drawn in `token`, with the tooltip `title`.
  public init(
    _ value: Double, label: String? = nil, token: SpanToken? = nil, title: String? = nil
  ) {
    self.value = value
    self.label = label
    self.token = token
    self.title = title
  }
}
