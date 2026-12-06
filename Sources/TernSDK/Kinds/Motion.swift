import TernWire

/// An inline activity indicator, optionally followed by a label (`spinner`). It sizes to
/// its content and never shrinks. The indicator is in the node's `tone`, or the accent;
/// without an accessibility label (`accessibilityLabel(_:)`) it is named by its label's
/// text, or `"Working"`.
public struct Spinner<Action>: Element {
  /// This spinner, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A spinner drawn as `style` (``SpinnerStyle/braille`` without one), followed by
  /// `label`.
  public init(_ label: (any SpansConvertible)? = nil, style: SpinnerStyle? = nil) {
    anyElement = AnyElement(kind: "spinner")
    anyElement.set("style", style)
    anyElement.set("label", label?.spans)
  }
}

/// A label with one band of light sweeping across it, left to right, for a "working"
/// message (`shimmer`). The text keeps its whitespace, and the node's accessible name is
/// the plain text.
public struct Shimmer<Action>: Element {
  /// This shimmer, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The text `text`: plain text as `text`, spans as `spans`.
  public init(_ text: some SpansConvertible) {
    anyElement = AnyElement(kind: "shimmer")
    let text = text.spans
    if let plain = text.plain {
      anyElement.set("text", plain)
    } else {
      anyElement.set("spans", text.runs)
    }
  }

  /// This shimmer sweeping as `mode` (`mode`): ``ShimmerMode/classic`` by default.
  public func mode(_ mode: ShimmerMode) -> Self {
    setting("mode", mode)
  }

  /// This shimmer with the three colors of its sweep (`palette`).
  public func palette(_ palette: ShimmerPalette) -> Self {
    setting("palette", palette)
  }
}

/// The shape of content that has not arrived yet: soft placeholder blocks where text, an
/// avatar, table rows or stat tiles will be (`skeleton`). Every width is drawn from the
/// node's id, so the same node keeps the same ragged edge. The common `frame` sizes a
/// ``SkeletonShape/block``; a greatest width keeps any shape narrower than its column.
/// Its accessible name is `"Loading"` unless `accessibilityLabel(_:)` gives one.
public struct Skeleton<Action>: Element {
  /// This skeleton, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A skeleton standing for `shape` (``SkeletonShape/text`` without one), drawn as
  /// `variant` (``SkeletonVariant/shimmer`` without one).
  public init(_ shape: SkeletonShape? = nil, variant: SkeletonVariant? = nil) {
    anyElement = AnyElement(kind: "skeleton")
    anyElement.set("shape", shape)
    anyElement.set("variant", variant)
  }

  /// This skeleton with `count` lines (`lines`, 1-24, 3 by default), for a
  /// ``SkeletonShape/text``.
  public func lines(_ count: Int) -> Self {
    setting("lines", count)
  }

  /// This skeleton with `count` rows (`rows`, 1-50, 4 by default), for a
  /// ``SkeletonShape/rows``.
  public func rows(_ count: Int) -> Self {
    setting("rows", count)
  }

  /// This skeleton with `count` stat tiles (`tiles`, 1-8, 3 by default), for a
  /// ``SkeletonShape/card``.
  public func tiles(_ count: Int) -> Self {
    setting("tiles", count)
  }
}

/// A live timer that counts up from an age, or down to zero (`elapsed`), in tabular
/// figures. Each `age` that arrives, in a new node or in a change that includes it,
/// re-anchors the count, even when the number is unchanged; a change of other props
/// leaves the count running. Send the age from your own clock, as a fixed value in a
/// recording.
public struct Elapsed<Action>: Element {
  /// This timer, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A timer that has run `age` milliseconds when it arrives (`age`, 0 by default) and
  /// keeps ticking: a negative age counts down, ending `-age` milliseconds after it
  /// arrives. A `stopped` duration in milliseconds freezes the display there instead
  /// (`stopped`), for the final time of a finished job.
  public init(age: Int? = nil, stopped: Int? = nil) {
    anyElement = AnyElement(kind: "elapsed")
    anyElement.set("age", age)
    anyElement.set("stopped", stopped)
  }

  /// This timer reading as `format` (`format`): ``ElapsedFormat/short`` by default.
  public func format(_ format: ElapsedFormat) -> Self {
    setting("format", format)
  }
}

/// A number that eases to each new value instead of jumping, for throughput such as
/// tokens per second (`rate`). The first value shows at once; a new one eases in over
/// 420 ms. The node needs a stable id to ease: a node with a new id starts over.
public struct Rate<Action>: Element {
  /// This rate, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The target value `value` (`value`, 0 by default), followed by a space and `unit`
  /// (`unit`) when there is one.
  public init(_ value: Double? = nil, unit: String? = nil) {
    anyElement = AnyElement(kind: "rate")
    anyElement.set("value", value)
    anyElement.set("unit", unit)
  }
}

/// The thinking-effort glyph of omp's composer chip: a ring that fills clockwise one
/// sixth per level, in that level's color, and at ``EffortLevel/max`` catches fire
/// (`effort`). Its accessible name is `"Thinking effort"` unless
/// `accessibilityLabel(_:)` gives one.
public struct Effort<Action>: Element {
  /// This glyph, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The rung `level` (`level`); any level the glyph doesn't know, or none, is
  /// unresolved and draws a dashed empty ring.
  public init(_ level: EffortLevel? = nil) {
    anyElement = AnyElement(kind: "effort")
    anyElement.set("level", level)
  }
}

/// A horizontal bar with an optional label after it (`progress`). With a value the fill
/// shows that fraction and moves to a new value over 0.3 s; without one the bar is
/// indeterminate, a short fill sliding across the track. The node's `tone` colors the
/// fill, the accent by default.
public struct ProgressView<Action>: Element {
  /// This bar, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A bar `value` of the way full (`value`, clamped to 0-1 and rounded to a whole
  /// percent), indeterminate when it is nil, with `label` after it in tabular figures.
  public init(_ value: Double? = nil, label: (any SpansConvertible)? = nil) {
    anyElement = AnyElement(kind: "progress")
    anyElement.set("value", value)
    anyElement.set("label", label?.spans)
  }
}
