public import TernWire

/// A value a prop takes, as the wire carries it.
protocol PropValue {
  /// The value as the wire carries it.
  var json: JSONValue { get }
}

extension Bool: PropValue {
  var json: JSONValue { .bool(self) }
}

extension Double: PropValue {
  var json: JSONValue { .number(self) }
}

extension Int: PropValue {
  var json: JSONValue { .integer(self) }
}

extension JSONValue: PropValue {
  var json: JSONValue { self }
}

extension String: PropValue {
  var json: JSONValue { .string(self) }
}

extension Array: PropValue where Self.Element: PropValue {
  var json: JSONValue { .array(map { $0.json }) }
}

/// A prop whose values are names. A name the reference lists is a static member; any
/// other name is `init(rawValue:)`, which the terminal reads as its default when it does
/// not know the name.
public protocol NamedValue: Hashable, RawRepresentable, Sendable
where RawValue == String {
  /// The value named `rawValue`.
  init(rawValue: String)
}

extension NamedValue {
  /// The name, as the wire carries it.
  var json: JSONValue { .string(rawValue) }
}

/// Where a `row`'s or `col`'s children line up across it (`align`).
public struct Alignment: NamedValue, PropValue {
  /// Along their baselines.
  public static let baseline = Self(rawValue: "baseline")
  /// Centered.
  public static let center = Self(rawValue: "center")
  /// At the end.
  public static let end = Self(rawValue: "end")
  /// At the start.
  public static let start = Self(rawValue: "start")
  /// Stretched across it.
  public static let stretch = Self(rawValue: "stretch")

  /// The name.
  public let rawValue: String

  /// The alignment named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The space between a `row`'s or `col`'s children (`gap`).
public struct Spacing: NamedValue, PropValue {
  /// Large.
  public static let lg = Self(rawValue: "lg")
  /// Medium.
  public static let md = Self(rawValue: "md")
  /// None.
  public static let none = Self(rawValue: "none")
  /// Small, what the reference's builders give.
  public static let sm = Self(rawValue: "sm")
  /// Extra small.
  public static let xs = Self(rawValue: "xs")

  /// The name.
  public let rawValue: String

  /// The spacing named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// How a `row` or `col` spreads its children along it (`justify`).
public struct Justification: NamedValue, PropValue {
  /// The free space between the children.
  public static let between = Self(rawValue: "between")
  /// The children at the end.
  public static let end = Self(rawValue: "end")

  /// The name.
  public let rawValue: String

  /// The justification named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The semantic color of a node's chrome (`tone`).
public struct Tone: NamedValue, PropValue {
  /// The accent.
  public static let accent = Self(rawValue: "accent")
  /// An error.
  public static let error = Self(rawValue: "error")
  /// Information.
  public static let info = Self(rawValue: "info")
  /// Muted.
  public static let muted = Self(rawValue: "muted")
  /// No meaning.
  public static let neutral = Self(rawValue: "neutral")
  /// Waiting.
  public static let pending = Self(rawValue: "pending")
  /// A success.
  public static let success = Self(rawValue: "success")
  /// The user's own.
  public static let user = Self(rawValue: "user")
  /// A warning.
  public static let warning = Self(rawValue: "warning")

  /// The name.
  public let rawValue: String

  /// The tone named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A transient selection drawn over a node (`mark`).
public struct Mark: NamedValue, PropValue {
  /// Dimmed, as a node being dragged.
  public static let drop = Self(rawValue: "drop")
  /// An accent bar at the node's left.
  public static let pick = Self(rawValue: "pick")

  /// The name.
  public let rawValue: String

  /// The mark named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A button's look (`variant`): a `button`'s, a `menu` trigger's, a `table`'s button
/// cells' and bar actions'. Any other name reads as the default.
public struct ButtonVariant: NamedValue, PropValue {
  /// For what destroys.
  public static let danger = Self(rawValue: "danger")
  /// The default look.
  public static let `default` = Self(rawValue: "default")
  /// For the view's main action.
  public static let primary = Self(rawValue: "primary")
  /// Without chrome.
  public static let quiet = Self(rawValue: "quiet")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A control's size (`size`).
public struct ControlSize: NamedValue, PropValue {
  /// The default.
  public static let md = Self(rawValue: "md")
  /// Small.
  public static let sm = Self(rawValue: "sm")

  /// The name.
  public let rawValue: String

  /// The size named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The state of a piece of work (`status`), drawn as a `card`'s chip and as the glyph and
/// tint of a `tool` or a `trace`; each kind's page lists the states it draws. An
/// `agent`'s states are its own.
public struct WorkStatus: NamedValue, PropValue {
  /// Waiting for the person's approval: a `tool` draws its approval panel; a `card`
  /// shows no chip.
  public static let ask = Self(rawValue: "ask")
  /// Cancelled.
  public static let cancelled = Self(rawValue: "cancelled")
  /// Done.
  public static let done = Self(rawValue: "done")
  /// Failed.
  public static let error = Self(rawValue: "error")
  /// Waiting to start.
  public static let pending = Self(rawValue: "pending")
  /// Running.
  public static let running = Self(rawValue: "running")

  /// The name.
  public let rawValue: String

  /// The state named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The name of an icon in Tern's set (`icon`). The protocol's reference lists the 208
/// icons Tern ships and also open families a program picks from (`app-*` for programs
/// Tern knows, `mi-*` for Material Icon Theme's file and folder glyphs, `provider-*` for
/// model providers' logos). This type lists no names, so every name is written as a
/// string literal; a name Tern does not know draws an empty box.
public struct IconName: ExpressibleByStringLiteral, NamedValue, PropValue {
  /// The name.
  public let rawValue: String

  /// The icon named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }

  /// The icon named `value`, as Tern's set spells it (`icon`).
  public init(stringLiteral value: String) {
    self.init(rawValue: value)
  }
}

/// A name a handler answers: the `act` of the `action` event the terminal sends when a
/// node's pointer action or menu row runs it. `copy` and `open` are the terminal's own.
/// A program names its own acts, so an act is also written with a string literal.
public struct Act: ExpressibleByStringLiteral, NamedValue {
  /// Copies the node's text, or its `href`; the terminal runs it.
  public static let copy = Self(rawValue: "copy")
  /// Opens the node's `href`; the terminal runs it.
  public static let open = Self(rawValue: "open")

  /// The name.
  public let rawValue: String

  /// The act named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }

  /// The act named `value`.
  public init(stringLiteral value: String) {
    self.init(rawValue: value)
  }
}

/// A flex basis (`basis`).
public enum Basis: Hashable, PropValue, Sendable {
  /// The node's own size, without shrinking.
  case content
  /// This fraction of the parent (`0.5` is half).
  case fraction(Double)

  var json: JSONValue {
    switch self {
    case .content: .string("content")
    case .fraction(let fraction): .number(fraction)
    }
  }
}

/// A size bound (`min.w`, `max.h`): never in pixels, so a view scales with the font.
public enum Extent: Hashable, PropValue, Sendable {
  /// This many character cells (`"44ch"`).
  case characters(Int)
  /// This fraction of the parent (`0.5` is half).
  case fraction(Double)
  /// This many lines of text (`"3lines"`).
  case lines(Int)

  var json: JSONValue {
    switch self {
    case .characters(let count): .string(String(count) + "ch")
    case .fraction(let fraction): .number(fraction)
    case .lines(let count): .string(String(count) + "lines")
    }
  }
}

/// A row of a menu: a `menu`'s, a `menubar`'s, a node's right-click menu (`actions.menu`)
/// or its hold menu (`actions.hold`). A row runs an act; the separator and a header run
/// none.
public struct MenuItem: ExpressibleByStringLiteral, Hashable, Sendable {
  /// What the entry is.
  private enum Entry: Hashable, Sendable {
    /// A row running an act, written as its name.
    case act(Act)
    /// A section's title.
    case header(String)
    /// A row with its fields: `id` and the others given.
    case row(Act, Row)
    /// A line between groups of rows.
    case separator
  }

  /// A row's fields other than its act.
  private struct Row: Hashable, Sendable {
    var checked: Bool?  // swiftlint:disable:this discouraged_optional_boolean
    var danger = false
    var detail: String?
    var disabled = false
    var disabledReason: String?
    var icon: IconName?
    var items: [MenuItem] = []
    var keys: Keys?
    var label: String?
    var radio: String?
  }

  /// A row's keys, in the form it was given them: a string as a string, a list as a list.
  private enum Keys: Hashable, Sendable {
    case one(String)
    case several([String])

    var json: JSONValue {
      switch self {
      case .one(let key): .string(key)
      case .several(let keys): .array(keys.map(JSONValue.string))
      }
    }
  }

  /// A line between groups of rows (`"-"`).
  public static let separator = Self(entry: .separator)

  /// The entry.
  private let entry: Entry

  /// The act the row runs, or nil for the separator and a header.
  var act: Act? {
    switch entry {
    case .act(let act), .row(let act, _): act
    case .header, .separator: nil
    }
  }

  /// The entry, as the wire carries it.
  var json: JSONValue {
    switch entry {
    case .act(let act): return .string(act.rawValue)
    case .header(let title): return .object(["header": .string(title)])
    case .separator: return .string("-")
    case .row(let act, let row):
      var fields: [String: JSONValue] = ["id": .string(act.rawValue)]
      fields["label"] = row.label.map(JSONValue.string)
      fields["icon"] = row.icon?.json
      fields["keys"] = row.keys?.json
      fields["detail"] = row.detail.map(JSONValue.string)
      fields["checked"] = row.checked.map(JSONValue.bool)
      fields["radio"] = row.radio.map(JSONValue.string)
      if let reason = row.disabledReason {
        fields["disabled"] = .string(reason)
      } else if row.disabled {
        fields["disabled"] = .bool(true)
      }
      if row.danger {
        fields["danger"] = .bool(true)
      }
      if !row.items.isEmpty {
        fields["items"] = .array(row.items.map(\.json))
      }
      return .object(fields)
    }
  }

  /// A row labeled with its act, written as its name, or the separator when written
  /// `"-"`, as the wire writes them.
  public init(stringLiteral value: String) {
    entry = value == "-" ? .separator : .act(Act(rawValue: value))
  }

  /// A row that runs `act`, labeled `label` (by default from the act: `open-file` reads
  /// "Open file") and led by `icon`.
  public init(_ act: Act, label: String? = nil, icon: IconName? = nil) {
    entry = .row(act, Row(icon: icon, label: label))
  }

  private init(entry: Entry) {
    self.entry = entry
  }

  /// A section's title, `title`, which runs nothing (`header`).
  public static func header(_ title: String) -> Self {
    Self(entry: .header(title))
  }

  /// This row with `change` made to its fields; the separator and a header have none,
  /// and a row written as its name gains them.
  private func changing(_ change: (inout Row) -> Void) -> Self {
    var row: Row
    let act: Act
    switch entry {
    case .act(let named):
      act = named
      row = Row()
    case .row(let named, let fields):
      act = named
      row = fields
    case .header, .separator:
      return self
    }
    change(&row)
    return Self(entry: .row(act, row))
  }

  /// This row showing `key` at its right, display only (`keys`, one string): `"enter"`.
  public func keyboardShortcut(_ key: String) -> Self {
    changing { $0.keys = .one(key) }
  }

  /// This row showing `keys` at its right, display only (`keys`, a list, even of one
  /// key): `["D"]`.
  public func keyboardShortcut(_ keys: [String]) -> Self {
    changing { $0.keys = .several(keys) }
  }

  /// This row showing the keys `first`, `second` and `more` at its right, display only
  /// (`keys`, a list): `"cmd", "shift", "C"` reads ⌘⇧C.
  public func keyboardShortcut(_ first: String, _ second: String, _ more: String...)
    -> Self
  {
    changing { $0.keys = .several([first, second] + more) }
  }

  /// This row with `detail` as a second line under its label (`detail`); a right-click
  /// menu shows it as the tooltip.
  public func detail(_ detail: String) -> Self {
    changing { $0.detail = detail }
  }

  /// This row as a check row, checked while `checked` (`checked`): choosing it sends the
  /// new state as the `action` event's `checked`.
  public func checked(_ checked: Bool = true) -> Self {
    changing { $0.checked = checked }
  }

  /// This row as a radio row of the group `group` (`radio`): choosing it turns the
  /// group's others off.
  public func radio(_ group: String) -> Self {
    changing { $0.radio = group }
  }

  /// This row dimmed and not choosable when `disabled` is true (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    changing {
      $0.disabled = disabled
      $0.disabledReason = nil
    }
  }

  /// This row dimmed and not choosable, with `reason` as its tooltip (`disabled`).
  public func disabled(reason: String) -> Self {
    changing { $0.disabledReason = reason }
  }

  /// This row drawn in the error color, for what destroys (`danger`).
  public func danger(_ danger: Bool = true) -> Self {
    changing { $0.danger = danger }
  }

  /// This row opening `items` beside it as a submenu (`items`); the row itself then
  /// sends nothing.
  public func submenu(_ items: [Self]) -> Self {
    changing { $0.items = items }
  }
}

/// Where a text that doesn't fit is cut (`truncate`): a `text`'s, a `table` column's.
/// Any other name reads as ``end``.
public struct Truncation: NamedValue, PropValue {
  /// The end, keeping the start (`abcd…`).
  public static let end = Self(rawValue: "end")
  /// The middle, keeping both ends (`ab…yz`).
  public static let middle = Self(rawValue: "middle")
  /// The start, keeping the end (`…wxyz`).
  public static let start = Self(rawValue: "start")

  /// The name.
  public let rawValue: String

  /// The cut named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A small labeled chip (`{text, tone?, title?}`): a `tool`'s and an `agent`'s `badges`,
/// a `picker` item's.
public struct Chip: Hashable, PropValue, Sendable {
  /// The chip's text.
  let text: String
  /// Its tone.
  let tone: Tone?
  /// Its tooltip.
  let help: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["text": .string(text)]
    fields["tone"] = tone?.json
    fields["title"] = help.map(JSONValue.string)
    return .object(fields)
  }

  /// A chip reading `text` in `tone`, with `help` as its tooltip (`title`).
  public init(_ text: String, tone: Tone? = nil, help: String? = nil) {
    self.text = text
    self.tone = tone
    self.help = help
  }
}

/// An icon button that runs an act (`{act, icon?, title?}`): an `attachment`'s and a
/// `message`'s `actions`, a list rather than the common `actions` table. A click sends an
/// `action` event with the act, which a handler of the act (`onAction`) answers.
public struct IconAct: Hashable, PropValue, Sendable {
  /// The act a click runs.
  let act: Act
  /// Its icon.
  let icon: IconName?
  /// Its tooltip and accessible name.
  let help: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["act": act.json]
    fields["icon"] = icon?.json
    fields["title"] = help.map(JSONValue.string)
    return .object(fields)
  }

  /// A button running `act`, drawn as `icon` (by default the act's own), with `help` as
  /// its tooltip and accessible name (`title`; by default the act, capitalized).
  public init(_ act: Act, icon: IconName? = nil, help: String? = nil) {
    self.act = act
    self.icon = icon
    self.help = help
  }
}

/// One stacked part of a meter (`parts`): a `meter`'s, a `table` meter cell's.
public struct MeterPart: Hashable, PropValue, Sendable {
  /// The part's value.
  let value: Double
  /// The theme or span token it is filled with.
  let token: SpanToken?
  /// Its name in the tooltip.
  let label: String?
  /// Whether it is striped.
  let hatch: Bool

  var json: JSONValue {
    var fields: [String: JSONValue] = ["value": .number(value)]
    fields["token"] = token?.json
    fields["label"] = label.map(JSONValue.string)
    if hatch {
      fields["hatch"] = .bool(true)
    }
    return .object(fields)
  }

  /// A part of `value` filled with `token`, named `label` in the tooltip, striped when
  /// `hatch` is true.
  public init(
    _ value: Double, token: SpanToken? = nil, label: String? = nil, hatch: Bool = false
  ) {
    self.value = value
    self.token = token
    self.label = label
    self.hatch = hatch
  }
}

/// A meter's warning and danger levels (`thresholds`): a `meter`'s, a `table` meter
/// cell's. At or above `bad` the fill reads bad, else at or above `warn` it warns.
public struct Thresholds: Hashable, PropValue, Sendable {
  /// The warning level.
  let warn: Double?
  /// The danger level.
  let bad: Double?

  var json: JSONValue {
    var fields: [String: JSONValue] = [:]
    fields["warn"] = warn.map(JSONValue.number)
    fields["bad"] = bad.map(JSONValue.number)
    return .object(fields)
  }

  /// Levels warning at `warn` and bad at `bad`.
  public init(warn: Double? = nil, bad: Double? = nil) {
    self.warn = warn
    self.bad = bad
  }
}
