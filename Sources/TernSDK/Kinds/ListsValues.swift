import TernWire

/// A tab of a `tabs` (`items`).
public struct TabsItem: Hashable, PropValue, Sendable {
  /// The tab's id, which a `select` event names.
  let id: String
  /// Its label.
  let label: Spans

  var json: JSONValue {
    .object(["id": .string(id), "label": label.json])
  }

  /// A tab labeled `label`, whose id is `id`.
  public init(_ label: some SpansConvertible, id: String) {
    self.id = id
    self.label = label.spans
  }
}

/// A `tabs`'s look (`variant`). Any other name reads as ``underline``.
public struct TabsVariant: NamedValue, PropValue {
  /// A segmented control.
  public static let segmented = Self(rawValue: "segmented")
  /// Tabs over an underline, the default.
  public static let underline = Self(rawValue: "underline")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A prop the reference types as a string or a number, in the form it was written.
enum TextOrNumber: Hashable, Sendable {
  case number(Int)
  case text(String)

  var json: JSONValue {
    switch self {
    case .number(let number): .integer(number)
    case .text(let text): .string(text)
    }
  }
}

/// A crumb's id (`id` of an `items` entry of a `breadcrumb`): a string, or a number,
/// which the `select` event sends back as it was written.
public enum BreadcrumbID: ExpressibleByIntegerLiteral, ExpressibleByStringLiteral,
  Hashable, PropValue, Sendable
{
  /// An id written as a number.
  case number(Int)
  /// An id written as a string.
  case string(String)

  var json: JSONValue {
    switch self {
    case .string(let id): .string(id)
    case .number(let id): .integer(id)
    }
  }

  /// The id `json` names, or nil when it is neither a string nor a whole number.
  init?(json: JSONValue) {
    switch json {
    case .string(let id): self = .string(id)
    case .integer(let id): self = .number(id)
    default: return nil
    }
  }

  /// The id written as the number `value`.
  public init(integerLiteral value: Int) {
    self = .number(value)
  }

  /// The id written as the string `value`.
  public init(stringLiteral value: String) {
    self = .string(value)
  }
}

/// A crumb of a `breadcrumb` (`items`).
public struct BreadcrumbItem: Hashable, PropValue, Sendable {
  /// The crumb's id, which a `select` event names.
  let id: BreadcrumbID
  /// Its label, else its id.
  let label: String?
  /// Its icon, drawn before the label in the `chevron` look.
  let icon: IconName?
  /// The link a ⌘-click opens.
  let href: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": id.json]
    fields["label"] = label.map(JSONValue.string)
    fields["icon"] = icon?.json
    fields["href"] = href.map(JSONValue.string)
    return .object(fields)
  }

  /// A crumb labeled `label` (the id when nil), whose id is `id`, drawn after `icon`,
  /// and opening `href` on a ⌘-click (`href`).
  public init(
    _ label: String?, id: BreadcrumbID, icon: IconName? = nil, href: String? = nil
  ) {
    self.id = id
    self.label = label
    self.icon = icon
    self.href = href
  }
}

/// A `breadcrumb`'s look (`variant`). Any other name reads as ``chevron``.
public struct BreadcrumbVariant: NamedValue, PropValue {
  /// Sans crumbs with an optional icon and chevrons between them, the default.
  public static let chevron = Self(rawValue: "chevron")
  /// A mono path: `/` between dim parents and a strong leaf, with no icons.
  public static let path = Self(rawValue: "path")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `pager`'s look (`variant`). Any other name reads as ``range``.
public struct PagerVariant: NamedValue, PropValue {
  /// A table's foot: the item range and two arrows, the default.
  public static let range = Self(rawValue: "range")
  /// Page pills a person jumps between.
  public static let pages = Self(rawValue: "pages")
  /// A row closing a list that grows on demand, which asks for the next page.
  public static let more = Self(rawValue: "more")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `nav`'s look (`variant`). Any other name reads as ``pills``.
public struct NavVariant: NamedValue, PropValue {
  /// Items in a small well, the active one raised, the default.
  public static let pills = Self(rawValue: "pills")
  /// Text links over a hairline, the active one underlined.
  public static let links = Self(rawValue: "links")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A section of a `nav` (`items`): a link, or a group whose sub-items open a menu.
public struct NavItem: Hashable, PropValue, Sendable {
  /// The item's id, which `active`, `open` and a `select` event name.
  let id: String
  /// Its label, else its id.
  let label: String?
  /// Its icon.
  var icon: IconName?
  /// Its count, written as a string or a number.
  var count: TextOrNumber?
  /// Its sub-items.
  var items: [NavSubitem] = []

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id)]
    fields["label"] = label.map(JSONValue.string)
    fields["icon"] = icon?.json
    fields["count"] = count?.json
    if !items.isEmpty {
      fields["items"] = items.json
    }
    return .object(fields)
  }

  /// An item labeled `label` (the id when nil), whose id is `id`.
  public init(_ label: String?, id: String) {
    self.id = id
    self.label = label
  }

  /// This item drawn after `icon` (`icon`).
  public func icon(_ icon: IconName) -> Self {
    var copy = self
    copy.icon = icon
    return copy
  }

  /// This item with the string `count` after its label, such as `"new"` (`count`).
  public func count(_ count: String) -> Self {
    var copy = self
    copy.count = .text(count)
    return copy
  }

  /// This item with the number `count` after its label (`count`).
  public func count(_ count: Int) -> Self {
    var copy = self
    copy.count = .number(count)
    return copy
  }

  /// This item as a group that opens a menu of `items` (`items`).
  public func items(_ items: [NavSubitem]) -> Self {
    var copy = self
    copy.items = items
    return copy
  }
}

/// An entry of the menu a `nav`'s group opens (`items` of a ``NavItem``).
public struct NavSubitem: Hashable, PropValue, Sendable {
  /// The entry's id, which `active` and a `select` event name.
  let id: String
  /// Its label, else its id.
  let label: String?
  /// Its description, written as a string or a number.
  var detail: TextOrNumber?
  /// Its icon.
  var icon: IconName?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id)]
    fields["label"] = label.map(JSONValue.string)
    fields["detail"] = detail?.json
    fields["icon"] = icon?.json
    return .object(fields)
  }

  /// An entry labeled `label` (the id when nil), whose id is `id`.
  public init(_ label: String?, id: String) {
    self.id = id
    self.label = label
  }

  /// This entry with the string `detail` as its description (`detail`).
  public func detail(_ detail: String) -> Self {
    var copy = self
    copy.detail = .text(detail)
    return copy
  }

  /// This entry with the number `detail` as its description (`detail`).
  public func detail(_ detail: Int) -> Self {
    var copy = self
    copy.detail = .number(detail)
    return copy
  }

  /// This entry drawn after `icon` (`icon`).
  public func icon(_ icon: IconName) -> Self {
    var copy = self
    copy.icon = icon
    return copy
  }
}

/// A `list`'s height cap (`max`): a number of lines, or a fraction of the window.
public enum ListMax: Hashable, PropValue, Sendable {
  /// This fraction of the window's height (`0.5` is half).
  case fraction(Double)
  /// This many lines of rows.
  case lines(Int)

  var json: JSONValue {
    switch self {
    case .fraction(let fraction): .number(fraction)
    case .lines(let count): .object(["lines": .integer(count)])
    }
  }
}

/// A `menu`'s look (`variant`). Any other name reads as ``default``.
public struct MenuVariant: NamedValue, PropValue {
  /// Roomy rows, the default.
  public static let `default` = Self(rawValue: "default")
  /// Compact rows.
  public static let dense = Self(rawValue: "dense")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The edge of its trigger a `menu`'s popover lines up with (`align`). Any other name
/// reads as ``start``.
public struct MenuAlign: NamedValue, PropValue {
  /// The trigger's left edge, the default.
  public static let start = Self(rawValue: "start")
  /// The trigger's right edge.
  public static let end = Self(rawValue: "end")

  /// The name.
  public let rawValue: String

  /// The edge named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `menubar` look (`variant`). Any other name reads as ``strip``.
public struct MenubarVariant: NamedValue, PropValue {
  /// A hairline strip across the width, the default; in the dock its menus open upward.
  public static let strip = Self(rawValue: "strip")
  /// A frosted capsule floating over an app, with an accent mark.
  public static let pill = Self(rawValue: "pill")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A menu of a `menubar` (`menus`).
public struct MenubarMenu: Hashable, PropValue, Sendable {
  /// The menu's id, which `open`, a `toggle` event and an `action` event's `item` name.
  let id: String
  /// Its title, else its id.
  let label: String?
  /// Its rows.
  let items: [MenuItem]

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id)]
    fields["label"] = label.map(JSONValue.string)
    fields["items"] = .array(items.map(\.json))
    return .object(fields)
  }

  /// A menu titled `label` (the id when nil), whose id is `id`, of `items`.
  public init(_ label: String?, id: String, items: [MenuItem]) {
    self.id = id
    self.label = label
    self.items = items
  }
}

/// A `picker` sheet's size (`size`). Any other name reads as ``lg``.
public struct PickerSize: NamedValue, PropValue {
  /// A palette-sized sheet, only as tall as its rows need.
  public static let md = Self(rawValue: "md")
  /// A sheet up to 1120 by 760 pixels, top-centered, the default.
  public static let lg = Self(rawValue: "lg")
  /// A sheet filling the surface, with no backdrop.
  public static let screen = Self(rawValue: "screen")

  /// The name.
  public let rawValue: String

  /// The size named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `picker`'s row template (`layout`). Any other name reads as ``rows``.
public struct PickerLayout: NamedValue, PropValue {
  /// One line a row, the default.
  public static let rows = Self(rawValue: "rows")
  /// A row with its detail on its own line.
  public static let cards = Self(rawValue: "cards")
  /// A node a row, drawn by its ``PickerItem/node(_:)``.
  public static let timeline = Self(rawValue: "timeline")
  /// Depth guides and a disclosure chevron.
  public static let tree = Self(rawValue: "tree")

  /// The name.
  public let rawValue: String

  /// The template named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// Where a `picker`'s preview pane sits (`preview`).
public struct PickerPreview: NamedValue, PropValue {
  /// Beside the list, the default (``none`` for an ``PickerSize/md`` sheet).
  public static let side = Self(rawValue: "side")
  /// Under the list.
  public static let below = Self(rawValue: "below")
  /// Hidden.
  public static let none = Self(rawValue: "none")

  /// The name.
  public let rawValue: String

  /// The place named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The part of a `picker` the program's keys drive (`focus`).
public struct PickerFocus: NamedValue, PropValue {
  /// The rows, with the search caret, the default.
  public static let list = Self(rawValue: "list")
  /// The scope column.
  public static let scopes = Self(rawValue: "scopes")
  /// The tab row.
  public static let tabs = Self(rawValue: "tabs")
  /// The strip's chips.
  public static let strip = Self(rawValue: "strip")
  /// The preview pane.
  public static let preview = Self(rawValue: "preview")

  /// The name.
  public let rawValue: String

  /// The part named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// What a `picker` shows (`state`).
public struct PickerState: NamedValue, PropValue {
  /// Its rows, the default.
  public static let ready = Self(rawValue: "ready")
  /// Skeleton rows.
  public static let loading = Self(rawValue: "loading")
  /// Its ``Picker/message(_:)`` in an alert card.
  public static let error = Self(rawValue: "error")

  /// The name.
  public let rawValue: String

  /// The state named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `picker` item's `node` in a ``PickerLayout/timeline``.
public struct PickerNode: NamedValue, PropValue {
  /// The assistant's turn, the default.
  public static let assistant = Self(rawValue: "assistant")
  /// A tool call, drawn with its icon.
  public static let tool = Self(rawValue: "tool")
  /// The user's turn.
  public static let user = Self(rawValue: "user")

  /// The name.
  public let rawValue: String

  /// The node style named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// How a `picker` column draws its facts (`format`). It styles the column and gives its
/// width; it does not format values.
public struct PickerFormat: NamedValue, PropValue {
  /// Text, growing to fit its values, the default.
  public static let text = Self(rawValue: "text")
  /// A compact number.
  public static let num = Self(rawValue: "num")
  /// A price, sent as text.
  public static let price = Self(rawValue: "price")
  /// A meter, for a number from 0 to 1.
  public static let bar = Self(rawValue: "bar")
  /// A time, sent as text.
  public static let time = Self(rawValue: "time")
  /// A timer, for the milliseconds so far.
  public static let elapsed = Self(rawValue: "elapsed")
  /// Dim text.
  public static let dim = Self(rawValue: "dim")

  /// The name.
  public let rawValue: String

  /// The format named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `[from, to)` range of UTF-16 offsets in a row's label that a search matched
/// (`hits`).
public struct PickerHit: Hashable, PropValue, Sendable {
  /// The first offset in the range.
  let from: Int
  /// The offset after the range.
  let to: Int

  var json: JSONValue {
    .array([.integer(from), .integer(to)])
  }

  /// The range from `from` up to, not including, `to`.
  public init(_ from: Int, _ to: Int) {
    self.from = from
    self.to = to
  }
}

/// An avatar (`mark` of a `picker` item or scope): the icon when Tern has it, else the
/// initials of the text on a gradient.
public struct PickerMark: Hashable, PropValue, Sendable {
  /// The initials' source.
  let text: String
  /// What the gradient is made from, else the text.
  let seed: String?
  /// The icon, such as `provider:anthropic`.
  let icon: IconName?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["text": .string(text)]
    fields["seed"] = seed.map(JSONValue.string)
    fields["icon"] = icon?.json
    return .object(fields)
  }

  /// An avatar of the initials of `text`, on a gradient made from `seed`, or `icon` where
  /// Tern has it.
  public init(_ text: String, seed: String? = nil, icon: IconName? = nil) {
    self.text = text
    self.seed = seed
    self.icon = icon
  }
}

/// A fact of a `picker` item (`facts`): a number, or spans.
public enum PickerFact: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral,
  ExpressibleByStringLiteral, Hashable, PropValue, Sendable
{
  /// A number: compact (`272k`), a meter from 0 to 1 in a ``PickerFormat/bar`` column,
  /// the milliseconds so far in an ``PickerFormat/elapsed`` one.
  case number(Double)
  /// Text.
  case text(Spans)

  var json: JSONValue {
    switch self {
    case .number(let number):
      Int(exactly: number).map(JSONValue.integer) ?? .number(number)
    case .text(let spans): spans.json
    }
  }

  /// The number `value`.
  public init(floatLiteral value: Double) {
    self = .number(value)
  }

  /// The number `value`.
  public init(integerLiteral value: Int) {
    self = .number(Double(value))
  }

  /// The text `value`.
  public init(stringLiteral value: String) {
    self = .text(Spans(value))
  }

  /// The fact `text`, a string or spans.
  public static func text(_ text: some SpansConvertible) -> Self {
    .text(text.spans)
  }
}

/// A role chip after a `picker` item's badges (`chips`).
public struct PickerChip: Hashable, PropValue, Sendable {
  /// The chip's text.
  let text: String
  /// Whether it is on.
  var on: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  /// Whether it is automatic.
  var auto: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  /// The color of its dot.
  var dot: SpanToken?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["text": .string(text)]
    fields["on"] = on.map(JSONValue.bool)
    fields["auto"] = auto.map(JSONValue.bool)
    fields["dot"] = dot?.json
    return .object(fields)
  }

  /// A chip reading `text`.
  public init(_ text: String) {
    self.text = text
  }

  /// This chip on (`on`).
  public func on(_ on: Bool = true) -> Self {
    var copy = self
    copy.on = on
    return copy
  }

  /// This chip marked as automatic (`auto`).
  public func auto(_ auto: Bool = true) -> Self {
    var copy = self
    copy.auto = auto
    return copy
  }

  /// This chip with a dot colored by the span token `dot` (`dot`).
  public func dot(_ dot: SpanToken) -> Self {
    var copy = self
    copy.dot = dot
    return copy
  }
}

/// How a row, scope or action is disabled (`disabled`): `true`, or a reason.
enum Disabling: Hashable, Sendable {
  case reason(String)
  case yes

  var json: JSONValue {
    switch self {
    case .yes: .bool(true)
    case .reason(let reason): .string(reason)
    }
  }
}

/// A row of a `picker`'s catalog (`items`).
public struct PickerItem: Hashable, PropValue, Sendable {
  /// The row's id, which `order`, `selected` and the events name.
  let id: String
  /// Its text.
  let label: Spans
  var detail: Spans?
  var icon: IconName?
  var role: String?
  var mark: PickerMark?
  var dot: Tone?
  var mono: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  var facts: [String: PickerFact] = [:]
  var badges: [Chip] = []
  var chips: [PickerChip] = []
  var tone: Tone?
  var disabled: Disabling?
  var hits: [PickerHit] = []
  var node: PickerNode?
  var depth: Int?
  var open: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  var help: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id), "label": label.json]
    fields["detail"] = detail?.json
    fields["icon"] = icon?.json
    fields["role"] = role.map(JSONValue.string)
    fields["mark"] = mark?.json
    fields["dot"] = dot?.json
    fields["mono"] = mono.map(JSONValue.bool)
    if !facts.isEmpty {
      fields["facts"] = .object(facts.mapValues(\.json))
    }
    if !badges.isEmpty {
      fields["badges"] = badges.json
    }
    if !chips.isEmpty {
      fields["chips"] = chips.json
    }
    fields["tone"] = tone?.json
    fields["disabled"] = disabled?.json
    if !hits.isEmpty {
      fields["hits"] = hits.json
    }
    fields["node"] = node?.json
    fields["depth"] = depth.map(JSONValue.integer)
    fields["open"] = open.map(JSONValue.bool)
    fields["title"] = help.map(JSONValue.string)
    return .object(fields)
  }

  /// A row reading `label`, whose id is `id`. With ``mono(_:)`` and a plain label holding
  /// `/`, the label splits into a dim directory and a name.
  public init(_ label: some SpansConvertible, id: String) {
    self.id = id
    self.label = label.spans
  }

  /// This row with `detail` after its label, on its own line in the
  /// ``PickerLayout/cards`` layout (`detail`).
  public func detail(_ detail: some SpansConvertible) -> Self {
    var copy = self
    copy.detail = detail.spans
    return copy
  }

  /// This row led by `icon` (`icon`).
  public func icon(_ icon: IconName) -> Self {
    var copy = self
    copy.icon = icon
    return copy
  }

  /// This row led by the icon of the role `role`, when it has no icon (`role`).
  public func role(_ role: String) -> Self {
    var copy = self
    copy.role = role
    return copy
  }

  /// This row led by the avatar `mark`, which wins over its icon (`mark`).
  public func mark(_ mark: PickerMark) -> Self {
    var copy = self
    copy.mark = mark
    return copy
  }

  /// This row with a status dot in `tone` (`dot`): its lead when it has no mark or icon.
  public func dot(_ tone: Tone) -> Self {
    var copy = self
    copy.dot = tone
    return copy
  }

  /// This row's label in a monospace font (`mono`).
  public func mono(_ mono: Bool = true) -> Self {
    var copy = self
    copy.mono = mono
    return copy
  }

  /// This row's values for the picker's columns, by column id (`facts`).
  public func facts(_ facts: [String: PickerFact]) -> Self {
    var copy = self
    copy.facts = facts
    return copy
  }

  /// This row with `badges` after its label, up to three and then a `+N` (`badges`).
  public func badges(_ badges: [Chip]) -> Self {
    var copy = self
    copy.badges = badges
    return copy
  }

  /// This row with role `chips` after its badges (`chips`).
  public func chips(_ chips: [PickerChip]) -> Self {
    var copy = self
    copy.chips = chips
    return copy
  }

  /// This row tinted `tone` (`tone`).
  public func tone(_ tone: Tone) -> Self {
    var copy = self
    copy.tone = tone
    return copy
  }

  /// This row dimmed: it selects but never activates (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    var copy = self
    copy.disabled = disabled ? .yes : nil
    return copy
  }

  /// This row dimmed, with `reason` as its tooltip (`disabled`).
  public func disabled(reason: String) -> Self {
    var copy = self
    copy.disabled = .reason(reason)
    return copy
  }

  /// The ranges of this row's label a search matched, drawn bold (`hits`).
  public func hits(_ hits: [PickerHit]) -> Self {
    var copy = self
    copy.hits = hits
    return copy
  }

  /// This row's node style in a ``PickerLayout/timeline`` (`node`).
  public func node(_ node: PickerNode) -> Self {
    var copy = self
    copy.node = node
    return copy
  }

  /// This row's indent in a ``PickerLayout/tree`` (`depth`).
  public func depth(_ depth: Int) -> Self {
    var copy = self
    copy.depth = depth
    return copy
  }

  /// This row as a folder of a ``PickerLayout/tree``, open or not (`open`); a row without
  /// it is a leaf.
  public func open(_ open: Bool = true) -> Self {
    var copy = self
    copy.open = open
    return copy
  }

  /// This row with `text` as its tooltip (`title`).
  public func help(_ text: String) -> Self {
    var copy = self
    copy.help = text
    return copy
  }
}

/// An entry of a `picker`'s `order`: a row's id, or a group header.
public enum PickerOrder: ExpressibleByStringLiteral, Hashable, PropValue, Sendable {
  /// A header with an id, a label and an optional count of its rows.
  case group(String, label: String, count: Int? = nil)
  /// The row whose id is this one.
  case item(String)

  var json: JSONValue {
    switch self {
    case .group(let id, let label, let count):
      var fields: [String: JSONValue] = ["group": .string(id), "label": .string(label)]
      fields["count"] = count.map(JSONValue.integer)
      return .object(fields)
    case .item(let id):
      return .string(id)
    }
  }

  /// The row whose id is `value`.
  public init(stringLiteral value: String) {
    self = .item(value)
  }
}

/// A fact column of a `picker` (`columns`), at most eight.
public struct PickerColumn: Hashable, PropValue, Sendable {
  /// The `facts` key it shows.
  let id: String
  let head: String?
  let format: PickerFormat?
  let priority: Int?
  let min: Int?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id)]
    fields["head"] = head.map(JSONValue.string)
    fields["format"] = format?.json
    fields["priority"] = priority.map(JSONValue.integer)
    fields["min"] = min.map(JSONValue.integer)
    return .object(fields)
  }

  /// The column of the facts keyed `id`, headed `head`, drawn as `format`, hidden before
  /// the columns of a higher `priority` (100 by default) when the list is narrow, at
  /// least `min` characters wide.
  public init(
    id: String, head: String? = nil, format: PickerFormat? = nil, priority: Int? = nil,
    min: Int? = nil
  ) {
    self.id = id
    self.head = head
    self.format = format
    self.priority = priority
    self.min = min
  }
}

/// A button of a `picker`'s action bar (`actions`). Clicking it sends an `action` event
/// whose act is its id.
public struct PickerAction: Hashable, PropValue, Sendable {
  /// Keys in the form they were given: a string as a string, a list as a list.
  enum Keys: Hashable, Sendable {
    case one(String)
    case several([String])

    var json: JSONValue {
      switch self {
      case .one(let key): .string(key)
      case .several(let keys): .array(keys.map(JSONValue.string))
      }
    }
  }

  /// The action's id, which is the act its click sends.
  let id: String
  let label: String?
  var keys: Keys?
  var primary: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  var end: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  var danger: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  var on: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  var disabled: Disabling?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id)]
    fields["label"] = label.map(JSONValue.string)
    fields["keys"] = keys?.json
    fields["primary"] = primary.map(JSONValue.bool)
    fields["end"] = end.map(JSONValue.bool)
    fields["danger"] = danger.map(JSONValue.bool)
    fields["on"] = on.map(JSONValue.bool)
    fields["disabled"] = disabled?.json
    return .object(fields)
  }

  /// A button labeled `label` (the id when nil), whose id is `id`.
  public init(_ label: String?, id: String) {
    self.id = id
    self.label = label
  }

  /// This action naming `key` in its tooltip (`keys`, one string): `"esc"`. An action
  /// with `esc` or `escape` is what the backdrop sends. Display only.
  public func keyboardShortcut(_ key: String) -> Self {
    var copy = self
    copy.keys = .one(key)
    return copy
  }

  /// This action naming `keys` in its tooltip (`keys`, a list, even of one key):
  /// `["esc"]`.
  public func keyboardShortcut(_ keys: [String]) -> Self {
    var copy = self
    copy.keys = .several(keys)
    return copy
  }

  /// This action naming the keys `first`, `second` and `more` in its tooltip (`keys`, a
  /// list): `"cmd", "enter"`.
  public func keyboardShortcut(_ first: String, _ second: String, _ more: String...)
    -> Self
  {
    var copy = self
    copy.keys = .several([first, second] + more)
    return copy
  }

  /// This action as the primary one, last in the corner (`primary`).
  public func primary(_ primary: Bool = true) -> Self {
    var copy = self
    copy.primary = primary
    return copy
  }

  /// This action on the right of the bar (`end`).
  public func end(_ end: Bool = true) -> Self {
    var copy = self
    copy.end = end
    return copy
  }

  /// This action drawn for what destroys (`danger`).
  public func danger(_ danger: Bool = true) -> Self {
    var copy = self
    copy.danger = danger
    return copy
  }

  /// This action drawn as a pressed toggle (`on`).
  public func on(_ on: Bool = true) -> Self {
    var copy = self
    copy.on = on
    return copy
  }

  /// This action dimmed, its clicks sending nothing (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    var copy = self
    copy.disabled = disabled ? .yes : nil
    return copy
  }

  /// This action dimmed, with `reason` as its tooltip (`disabled`).
  public func disabled(reason: String) -> Self {
    var copy = self
    copy.disabled = .reason(reason)
    return copy
  }
}

/// An entry of a `picker`'s scope column (`scopes`). Clicking it sends an `action` event
/// with the act `scope` and the scope's id as its `value`, even when it is disabled.
public struct PickerScope: Hashable, PropValue, Sendable {
  /// The scope's id.
  let id: String
  let label: Spans
  var group: String?
  var mark: PickerMark?
  var icon: IconName?
  var dot: Tone?
  var count: Int?
  var disabled: Disabling?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id), "label": label.json]
    fields["group"] = group.map(JSONValue.string)
    fields["mark"] = mark?.json
    fields["icon"] = icon?.json
    fields["dot"] = dot?.json
    fields["count"] = count.map(JSONValue.integer)
    fields["disabled"] = disabled?.json
    return .object(fields)
  }

  /// A scope labeled `label`, whose id is `id`.
  public init(_ label: some SpansConvertible, id: String) {
    self.id = id
    self.label = label.spans
  }

  /// This scope under the header `group`, shared with the scopes beside it (`group`).
  public func group(_ group: String) -> Self {
    var copy = self
    copy.group = group
    return copy
  }

  /// This scope led by the avatar `mark`, which wins over its icon (`mark`).
  public func mark(_ mark: PickerMark) -> Self {
    var copy = self
    copy.mark = mark
    return copy
  }

  /// This scope led by `icon` (`icon`).
  public func icon(_ icon: IconName) -> Self {
    var copy = self
    copy.icon = icon
    return copy
  }

  /// This scope with a dot in `tone` (`dot`).
  public func dot(_ tone: Tone) -> Self {
    var copy = self
    copy.dot = tone
    return copy
  }

  /// This scope with `count` after its label (`count`).
  public func count(_ count: Int) -> Self {
    var copy = self
    copy.count = count
    return copy
  }

  /// This scope locked (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    var copy = self
    copy.disabled = disabled ? .yes : nil
    return copy
  }

  /// This scope locked, with `reason` as its tooltip (`disabled`).
  public func disabled(reason: String) -> Self {
    var copy = self
    copy.disabled = .reason(reason)
    return copy
  }
}

/// A tab over a `picker`'s rows (`tabs`). Clicking it sends an `action` event with the
/// act `tab` and the tab's id as its `value`.
public struct PickerTab: Hashable, PropValue, Sendable {
  /// The tab's id.
  let id: String
  let label: Spans
  let count: Int?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id), "label": label.json]
    fields["count"] = count.map(JSONValue.integer)
    return .object(fields)
  }

  /// A tab labeled `label`, whose id is `id`, with `count` after the label.
  public init(_ label: some SpansConvertible, id: String, count: Int? = nil) {
    self.id = id
    self.label = label.spans
    self.count = count
  }
}

/// A switch chip of a `picker`'s strip (`items` of a ``PickerStrip``). Clicking it sends
/// an `action` event with the act `strip` and the chip's id as its `value`.
public struct PickerStripItem: Hashable, PropValue, Sendable {
  /// The chip's id.
  let id: String
  let label: Spans
  var on: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  var dot: Tone?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id), "label": label.json]
    fields["on"] = on.map(JSONValue.bool)
    fields["dot"] = dot?.json
    return .object(fields)
  }

  /// A chip labeled `label`, whose id is `id`.
  public init(_ label: some SpansConvertible, id: String) {
    self.id = id
    self.label = label.spans
  }

  /// This chip checked (`on`).
  public func on(_ on: Bool = true) -> Self {
    var copy = self
    copy.on = on
    return copy
  }

  /// This chip with a dot in `tone` (`dot`).
  public func dot(_ tone: Tone) -> Self {
    var copy = self
    copy.dot = tone
    return copy
  }
}

/// A row of switch chips above a `picker`'s action bar (`strip`).
public struct PickerStrip: Hashable, PropValue, Sendable {
  /// What the chips are called.
  let label: String?
  /// The chips.
  let items: [PickerStripItem]
  /// The id of the chip outlined.
  let selection: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["items": items.json]
    fields["label"] = label.map(JSONValue.string)
    fields["selected"] = selection.map(JSONValue.string)
    return .object(fields)
  }

  /// A strip called `label` of `items`, the chip whose id is `selection` outlined.
  public init(label: String? = nil, items: [PickerStripItem], selection: String? = nil) {
    self.label = label
    self.items = items
    self.selection = selection
  }
}

/// A confirm strip over a `picker`'s selected row (`confirm`): a question, a danger
/// button and `Keep`.
public struct PickerConfirm: Hashable, PropValue, Sendable {
  /// The question.
  let text: String
  /// The act the danger button sends, else `confirm`.
  let act: Act?
  /// The danger button's label, else `Delete`.
  let label: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["text": .string(text)]
    fields["act"] = act.map { JSONValue.string($0.rawValue) }
    fields["label"] = label.map(JSONValue.string)
    return .object(fields)
  }

  /// A strip asking `text`, whose danger button reads `label` and sends `act`.
  public init(_ text: String, act: Act? = nil, label: String? = nil) {
    self.text = text
    self.act = act
    self.label = label
  }
}
