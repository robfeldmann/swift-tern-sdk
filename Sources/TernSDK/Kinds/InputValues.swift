import TernWire

/// A `buttons` group's look (`variant`). Any other name reads as ``joined``.
public struct ButtonsVariant: NamedValue, PropValue {
  /// One hairline ring and outer corners around all the children, dividers between
  /// them: the default.
  public static let joined = Self(rawValue: "joined")
  /// An action and a menu part, read as one control: for two children.
  public static let split = Self(rawValue: "split")
  /// A soft well of bare icon buttons, a pane's tool strip.
  public static let toolbar = Self(rawValue: "toolbar")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `switch`'s look (`variant`). Any other name reads as ``default``.
public struct SwitchVariant: NamedValue, PropValue {
  /// A 26x15 pill with its label to the right, for dense lists.
  public static let compact = Self(rawValue: "compact")
  /// A 36x22 pill; with a label it fills its row as a settings row: the default.
  public static let `default` = Self(rawValue: "default")
  /// A segmented control of two words, off first (``Switch/labels(off:on:)``).
  public static let segment = Self(rawValue: "segment")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `slider`'s look (`variant`). Any other name reads as ``default``.
public struct SliderVariant: NamedValue, PropValue {
  /// An accent fill and thumb, the label over the track, the end values under it.
  public static let accent = Self(rawValue: "accent")
  /// One row: the label, a quiet track and the value at the right: the default.
  public static let `default` = Self(rawValue: "default")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// How a `slider`'s value reads (`format`). Any other name reads as ``number``.
public struct SliderFormat: NamedValue, PropValue {
  /// Milliseconds as `0`, `200 ms`, `1.2 s`, `1 min 30 s`.
  public static let duration = Self(rawValue: "duration")
  /// The value with the step's decimals, then the unit: the default.
  public static let number = Self(rawValue: "number")
  /// A fraction as a percentage: `0.9` reads `90%`.
  public static let percent = Self(rawValue: "percent")

  /// The name.
  public let rawValue: String

  /// The format named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The tick marks under a `slider`'s track (`ticks`).
public enum SliderTicks: Hashable, PropValue, Sendable {
  /// One at each of these values.
  case at([Double])
  /// The track divided into this many equal parts: `4` marks 0, 25, 50, 75 and 100%.
  case divisions(Int)
  /// One at every step, up to 100 (`true`).
  case everyStep
  /// None drawn (`false`).
  case hidden

  var json: JSONValue {
    switch self {
    case .at(let values): .array(values.map(JSONValue.number))
    case .divisions(let count): .integer(count)
    case .everyStep: .bool(true)
    case .hidden: .bool(false)
    }
  }
}

/// An option of a `select` (`options`): a value, and what the menu and the trigger show
/// for it. An option that is only a value goes out as the bare string, whose label is
/// that string, so a string literal is an option.
public struct SelectOption: ExpressibleByStringLiteral, Hashable, PropValue, Sendable {
  /// What `value`, `active` and the `change` event carry.
  let value: String
  /// What the option and, when current, the trigger show; the value when nil.
  var label: String?
  /// Muted mono text at the option's right.
  var detail: String?
  /// A leading icon; the current option's also leads the trigger.
  var icon: IconName?
  /// The section header drawn over the first option of each run with the same group.
  var group: String?
  /// Drawn faint and never picked.
  var isDisabled = false

  var json: JSONValue {
    guard label != nil || detail != nil || icon != nil || group != nil || isDisabled
    else {
      return .string(value)
    }
    var fields: [String: JSONValue] = ["value": .string(value)]
    fields["label"] = label.map(JSONValue.string)
    fields["detail"] = detail.map(JSONValue.string)
    fields["icon"] = icon?.json
    fields["group"] = group.map(JSONValue.string)
    if isDisabled {
      fields["disabled"] = .bool(true)
    }
    return .object(fields)
  }

  /// The option `value`, shown as `label` (`label`, else the value), with `detail` muted
  /// at its right, after `icon`, under the section `group`.
  public init(
    _ value: String, label: String? = nil, detail: String? = nil, icon: IconName? = nil,
    group: String? = nil
  ) {
    self.value = value
    self.label = label
    self.detail = detail
    self.icon = icon
    self.group = group
  }

  /// The option whose value and label are `value`.
  public init(stringLiteral value: String) {
    self.init(value)
  }

  /// This option drawn faint and never picked when `disabled` is true (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    var copy = self
    copy.isDisabled = disabled
    return copy
  }
}

/// A `select`'s look (`variant`). Any other name reads as ``field``.
public struct SelectVariant: NamedValue, PropValue {
  /// A framed trigger, for forms and settings: the default.
  public static let field = Self(rawValue: "field")
  /// A trigger without a ring, for panel heads and bars.
  public static let quiet = Self(rawValue: "quiet")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// An `otp`'s look (`variant`). Any other name reads as ``cells``.
public struct OtpVariant: NamedValue, PropValue {
  /// Separate tiles: the default.
  public static let cells = Self(rawValue: "cells")
  /// Each group one field split into cells by hairlines.
  public static let joined = Self(rawValue: "joined")
  /// No boxes: digits over rules.
  public static let underline = Self(rawValue: "underline")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// An `otp`'s verdict (`state`). Any other name reads as none.
public struct OtpState: NamedValue, PropValue {
  /// The cells ringed and the hint colored as an error, the code shaking once.
  public static let error = Self(rawValue: "error")
  /// The cells ringed as a success.
  public static let success = Self(rawValue: "success")

  /// The name.
  public let rawValue: String

  /// The state named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// What an `otp` draws in a cell that holds a character (`mask`).
public enum OtpMask: Hashable, PropValue, Sendable {
  /// The first character of this string, such as `"*"`.
  case character(String)
  /// A dot (`true`).
  case dot
  /// The character itself (`false`).
  case none

  var json: JSONValue {
    switch self {
    case .character(let character): .string(character)
    case .dot: .bool(true)
    case .none: .bool(false)
    }
  }
}

/// A `field`'s look (`variant`). Any other name reads as ``stacked``.
public struct FieldVariant: NamedValue, PropValue {
  /// A right-aligned label column, so the controls of one form line up.
  public static let grid = Self(rawValue: "grid")
  /// The label at the left over its hint, the control at the right: a settings row.
  public static let row = Self(rawValue: "row")
  /// The label over the control over the note: the default.
  public static let stacked = Self(rawValue: "stacked")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// An `input`'s or `editor`'s look (`variant`). Any other name reads as the default.
public struct EditorVariant: NamedValue, PropValue {
  /// Kit's framed field, the default with an addon or buttons.
  public static let field = Self(rawValue: "field")
  /// The tinted well, the default without.
  public static let well = Self(rawValue: "well")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A styled range of an `input`'s or `editor`'s text (`decor`, one entry): a UTF-16 range
/// drawn with span tokens and an effect. An empty range is ignored.
public struct EditorDecor: Hashable, PropValue, Sendable {
  /// The first UTF-16 offset.
  let from: Int
  /// The offset after the last.
  let to: Int
  /// The span tokens.
  let style: [SpanToken]
  /// The effect.
  let effect: SpanEffect?

  var json: JSONValue {
    var fields: [String: JSONValue] = [
      "from": .integer(from), "to": .integer(to),
      "s": .string(style.lazy.map(\.rawValue).joined(separator: " ")),
    ]
    fields["fx"] = effect?.json
    return .object(fields)
  }

  /// The UTF-16 range `from..<to` of the text drawn with the tokens `style`, as the
  /// span `s` is, and with `effect`. `.typo` marks a misspelling.
  public init(from: Int, to: Int, _ style: SpanToken..., effect: SpanEffect? = nil) {
    self.from = from
    self.to = to
    self.style = style
    self.effect = effect
  }
}

/// A button attached to an `input` or an `editor` (`buttons`, one entry): it sends the
/// `action` event of its act when clicked, which a handler of the field answers
/// (``Element/onAction(_:action:)-(_,Self.Action)``). The act `copy` copies the field's
/// text; `x=y` sends the act `x` with the value `y`.
public struct EditorButton: Hashable, PropValue, Sendable {
  /// The act a click sends.
  let act: Act
  /// The label; the button is icon-only without one.
  var text: String?
  /// A leading icon.
  var icon: IconName?
  /// The look.
  var variant: ButtonVariant?
  /// The keycaps after the label.
  var keys: [String] = []
  /// The tooltip, and the accessible name of an icon-only button.
  var title: String?
  /// Faded and inert.
  var isDisabled = false
  /// The reason for the tooltip of a disabled button.
  var reason: String?
  /// A spinner in the icon's place, inert.
  var isBusy = false

  var json: JSONValue {
    var fields: [String: JSONValue] = ["act": .string(act.rawValue)]
    fields["text"] = text.map(JSONValue.string)
    fields["icon"] = icon?.json
    fields["variant"] = variant?.json
    if !keys.isEmpty {
      fields["keys"] = .array(keys.map(JSONValue.string))
    }
    fields["title"] = title.map(JSONValue.string)
    if let reason {
      fields["disabled"] = .string(reason)
    } else if isDisabled {
      fields["disabled"] = .bool(true)
    }
    if isBusy {
      fields["busy"] = .bool(true)
    }
    return .object(fields)
  }

  /// A button that sends `act`, labeled `text` after `icon`.
  public init(_ act: Act, text: String? = nil, icon: IconName? = nil) {
    self.act = act
    self.text = text
    self.icon = icon
  }

  /// This button's look (`variant`): ``ButtonVariant/default`` is an attached segment,
  /// the others an inset small button.
  public func variant(_ variant: ButtonVariant) -> Self {
    var copy = self
    copy.variant = variant
    return copy
  }

  /// This button showing `key` as a keycap after its label (`keys`, a list of one: an
  /// inset button's `keys` is a list only), for an inset button: `"enter"`. Display only.
  public func keyboardShortcut(_ key: String) -> Self {
    keyboardShortcut([key])
  }

  /// This button showing `keys` as keycaps after its label (`keys`), for an inset
  /// button: `["enter"]`. Display only.
  public func keyboardShortcut(_ keys: [String]) -> Self {
    var copy = self
    copy.keys = keys
    return copy
  }

  /// This button showing the keys `first`, `second` and `more` as keycaps after its
  /// label (`keys`). Display only.
  public func keyboardShortcut(_ first: String, _ second: String, _ more: String...)
    -> Self
  {
    keyboardShortcut([first, second] + more)
  }

  /// This button's tooltip (`title`), also the accessible name of an icon-only button.
  public func help(_ title: String) -> Self {
    var copy = self
    copy.title = title
    return copy
  }

  /// This button faded and inert when `disabled` is true (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    var copy = self
    copy.isDisabled = disabled
    copy.reason = nil
    return copy
  }

  /// This button faded and inert, with `reason` as its tooltip (`disabled`).
  public func disabled(reason: String) -> Self {
    var copy = self
    copy.isDisabled = true
    copy.reason = reason
    return copy
  }

  /// This button with a spinner, inert, when `busy` is true (`busy`).
  public func busy(_ busy: Bool = true) -> Self {
    var copy = self
    copy.isBusy = busy
    return copy
  }
}

/// A `calendar`'s or `date`'s selection (`value`): a day, or a range's two ends. A day is
/// written `"YYYY-MM-DD"`.
public enum CalendarValue: Hashable, PropValue, Sendable {
  /// This day.
  case day(String)
  /// The days from the first to the second, in either order; with no second end the range
  /// waits for it (`[from, null]`).
  case range(String, String?)

  var json: JSONValue {
    switch self {
    case .day(let day): .string(day)
    case .range(let from, let to):
      .array([.string(from), to.map(JSONValue.string) ?? .null])
    }
  }

  /// The selection a `change` event's `value` carries: a day, or a range's two ends.
  init?(_ value: JSONValue?) {
    switch value {
    case .string(let day)?:
      self = .day(day)
    case .array(let ends)?:
      guard ends.count == 2, case .string(let from) = ends[0] else {
        return nil
      }
      if case .string(let to) = ends[1] {
        self = .range(from, to)
      } else {
        self = .range(from, nil)
      }
    default:
      return nil
    }
  }
}

/// A day a `calendar` or `date` marks with a dot (`marks`, one entry), in the accent or a
/// tone's color. A day is written `"YYYY-MM-DD"`, and a string literal is a mark in the
/// accent.
public struct CalendarMark: ExpressibleByStringLiteral, Hashable, PropValue, Sendable {
  /// The day.
  let date: String
  /// The dot's tone; the accent when nil.
  let tone: Tone?

  var json: JSONValue {
    guard let tone else {
      return .string(date)
    }
    return .object(["date": .string(date), "tone": tone.json])
  }

  /// A dot on `day`, in `tone`'s color.
  public init(_ day: String, tone: Tone? = nil) {
    date = day
    self.tone = tone
  }

  /// A dot in the accent on the day `value`.
  public init(stringLiteral value: String) {
    self.init(value)
  }
}

/// A preset of a `calendar`'s `week` variant (`presets`, one entry): a range the user can
/// pick from the column beside the strip. Choosing one sends a `select` event with its
/// id.
public struct CalendarPreset: Hashable, PropValue, Sendable {
  /// The preset's id.
  let id: String
  /// What the column shows; the id when nil.
  let label: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id)]
    fields["label"] = label.map(JSONValue.string)
    return .object(fields)
  }

  /// A preset whose id is `id`, shown as `label` (the id when nil).
  public init(_ id: String, label: String? = nil) {
    self.id = id
    self.label = label
  }
}

/// A `calendar`'s look (`variant`). Any other name reads as ``month``.
public struct CalendarVariant: NamedValue, PropValue {
  /// A month grid: the default.
  public static let month = Self(rawValue: "month")
  /// Presets beside a week strip.
  public static let week = Self(rawValue: "week")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The first column of a `calendar`'s or `date`'s month grid (`weekStart`).
public struct CalendarWeekStart: NamedValue, PropValue {
  /// Monday: the default.
  public static let mon = Self(rawValue: "mon")
  /// Sunday.
  public static let sun = Self(rawValue: "sun")

  /// The name.
  public let rawValue: String

  /// The day named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}
