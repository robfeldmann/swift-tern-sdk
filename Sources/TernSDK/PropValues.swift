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

/// A prop whose values are names: the props of this kind name a value the reference
/// lists with a static member, and any other name with a string literal, which the
/// terminal reads as its default.
public protocol NamedValue: ExpressibleByStringLiteral, Hashable, RawRepresentable,
  Sendable
where RawValue == String, StringLiteralType == String {
  /// The value named `rawValue`.
  init(rawValue: String)
}

extension NamedValue {
  /// The name, as the wire carries it.
  var json: JSONValue { .string(rawValue) }

  /// The value named `value`.
  public init(stringLiteral value: String) {
    self.init(rawValue: value)
  }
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

/// A kind's look (`variant`); each kind's page lists the looks it draws, and reads any
/// other as its default.
public struct Variant: NamedValue, PropValue {
  /// A `card` with no ring, fill or rounding.
  public static let bare = Self(rawValue: "bare")
  /// A `button` for what destroys.
  public static let danger = Self(rawValue: "danger")
  /// A kind's default look.
  public static let `default` = Self(rawValue: "default")
  /// A `button` for the view's main action.
  public static let primary = Self(rawValue: "primary")
  /// A `button` without chrome.
  public static let quiet = Self(rawValue: "quiet")
  /// `tabs` as a segmented control.
  public static let segmented = Self(rawValue: "segmented")
  /// `tabs` over an underline, their default.
  public static let underline = Self(rawValue: "underline")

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
/// tint of a `tool`, `agent` or `trace`; each kind's page lists the states it draws.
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

/// The name of an icon in Tern's set (`icon`).
public struct IconName: NamedValue, PropValue {
  /// The name.
  public let rawValue: String

  /// The icon named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A name a handler answers: the `act` of the `action` event the terminal sends when a
/// node's pointer action or menu row runs it. `copy` and `open` are the terminal's own.
public struct Act: NamedValue {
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

/// A row of a node's right-click menu (`actions.menu`) or its hold menu (`actions.hold`),
/// which runs an act.
public struct MenuItem: ExpressibleByStringLiteral, Hashable, Sendable {
  /// A line between groups of rows.
  public static let separator = Self(act: nil, label: nil, icon: nil)

  /// The act the row runs, or nil for a separator.
  let act: Act?
  /// Its label, or nil when it is labeled with its act.
  let label: String?
  /// The icon that leads it.
  let icon: IconName?

  /// The row, as the wire carries it.
  var json: JSONValue {
    guard let act else {
      return .string("-")
    }
    guard let label else {
      return .string(act.rawValue)
    }
    var row: [String: JSONValue] = ["id": .string(act.rawValue), "label": .string(label)]
    row["icon"] = icon?.json
    return .object(row)
  }

  /// A row labeled with its act, or the separator when written `"-"`, as the wire
  /// writes one.
  public init(stringLiteral value: String) {
    self.init(act: value == "-" ? nil : Act(rawValue: value), label: nil, icon: nil)
  }

  /// A row labeled `label` that runs `act`, led by `icon`.
  public init(_ act: Act, label: String, icon: IconName? = nil) {
    self.init(act: act, label: label, icon: icon)
  }

  /// The row running `act`, labeled `label` and led by `icon`.
  private init(act: Act?, label: String?, icon: IconName?) {
    self.act = act
    self.label = label
    self.icon = icon
  }
}

/// A tab of a `tabs` (`items`).
public struct Tab: Hashable, Sendable {
  /// The tab's id, which a `select` event names.
  let id: String
  /// Its label.
  let label: String

  /// The tab, as the wire carries it.
  var json: JSONValue {
    .object(["id": .string(id), "label": .string(label)])
  }

  /// A tab labeled `label`, whose id is `id`.
  public init(_ label: String, id: String) {
    self.id = id
    self.label = label
  }
}
