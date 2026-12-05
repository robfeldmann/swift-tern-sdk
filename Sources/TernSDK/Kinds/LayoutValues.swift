import TernWire

/// A `card`'s look (`variant`). Any other name reads as the default.
public struct CardVariant: NamedValue, PropValue {
  /// No ring, fill or rounding: the head a plain row, the body indented.
  public static let bare = Self(rawValue: "bare")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `split`'s direction (`dir`).
public struct SplitDir: NamedValue, PropValue {
  /// Panes stacked, handles moving up and down.
  public static let col = Self(rawValue: "col")

  /// Panes side by side, handles moving left and right.
  public static let row = Self(rawValue: "row")

  /// The name.
  public let rawValue: String

  /// The direction named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `split`'s look (`variant`). Any other name reads as ``hairline``.
public struct SplitVariant: NamedValue, PropValue {
  /// Every pane its own card, 6px apart, a dotted grip in the gap.
  public static let gutter = Self(rawValue: "gutter")

  /// One framed box with a 1px divider between the panes.
  public static let hairline = Self(rawValue: "hairline")

  /// Every pane its own card, 8px apart, the gap itself the handle.
  public static let tiles = Self(rawValue: "tiles")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `scroll`'s look (`variant`). Any other name reads as ``bar``.
public struct ScrollVariant: NamedValue, PropValue {
  /// A 6px overlay thumb off the right edge while the view scrolls.
  public static let bar = Self(rawValue: "bar")

  /// The edges fade where content continues, with a chip counting what is left.
  public static let fade = Self(rawValue: "fade")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// What a `scroll` keeps in view while its content grows (`stick`).
public struct ScrollStick: NamedValue, PropValue {
  /// Its end, until the user scrolls up.
  public static let end = Self(rawValue: "end")

  /// The name.
  public let rawValue: String

  /// The edge named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// When a `scroll`'s thumb shows (`bar`). Any other name reads as ``auto``.
public struct ScrollBar: NamedValue, PropValue {
  /// While scrolling and as the pointer comes in.
  public static let auto = Self(rawValue: "auto")

  /// Whenever there is something to scroll.
  public static let always = Self(rawValue: "always")

  /// The name.
  public let rawValue: String

  /// The rule named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// An `empty`'s look (`variant`). Any other name reads as ``center``.
public struct EmptyVariant: NamedValue, PropValue {
  /// An icon in a soft round well, the title, the line and the actions under it,
  /// centered.
  public static let center = Self(rawValue: "center")

  /// A dashed drop zone, the actions with keycap hints.
  public static let drop = Self(rawValue: "drop")

  /// One row: icon, title, muted text, the actions at the end.
  public static let inline = Self(rawValue: "inline")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `rule`'s look (`variant`). Any other name reads as ``line``.
public struct RuleVariant: NamedValue, PropValue {
  /// The hairline divider, with an optional icon and time, label centered.
  public static let line = Self(rawValue: "line")

  /// A left-aligned muted row: icon, label, time at the right; framed with an `end`
  /// child.
  public static let note = Self(rawValue: "note")

  /// A pill on a transcript rail, the `end` child beside it.
  public static let pin = Self(rawValue: "pin")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The lines a collapsed `card` shows (`preview`).
public struct CardPreview: Equatable, PropValue, Sendable {
  /// The terminal's own count, 10 lines (`"auto"`).
  public static let auto = Self(json: "auto")

  /// The value as the wire carries it.
  let json: JSONValue

  /// The first `count` lines (`{lines: count}`).
  public static func lines(_ count: Int) -> Self {
    Self(json: ["lines": .integer(count)])
  }
}
