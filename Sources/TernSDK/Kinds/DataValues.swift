import TernWire

/// One pair of a `kv` (`items`): `{k, v}`.
public struct KVItem: Hashable, PropValue, Sendable {
  /// The key (`k`).
  let key: Spans
  /// The value (`v`).
  let value: Spans

  var json: JSONValue {
    .object(["k": key.json, "v": value.json])
  }

  /// A pair showing `key`, in the muted key color, and `value`.
  public init(_ key: some SpansConvertible, _ value: some SpansConvertible) {
    self.key = key.spans
    self.value = value.spans
  }
}

/// How a `kv` lays its pairs out (`layout`). Any other name reads as ``grid``.
public struct KVLayout: NamedValue, PropValue {
  /// A two-column grid of keys and values, the default.
  public static let grid = Self(rawValue: "grid")
  /// One wrapping line, `key value · key value`.
  public static let inline = Self(rawValue: "inline")

  /// The name.
  public let rawValue: String

  /// The layout named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// One tile of a `stats` (`items`): a label, a large value and a line under it.
public struct StatsItem: Hashable, PropValue, Sendable {
  /// What the number is (`label`).
  let label: Spans
  /// The number with its unit (`value`).
  let value: Spans
  /// The line under the value (`sub`).
  let sub: Spans?
  /// The tone of the value (`tone`).
  let tone: Tone?
  /// The tile's tooltip (`title`).
  let help: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["label": label.json, "value": value.json]
    fields["sub"] = sub?.json
    fields["tone"] = tone?.json
    fields["title"] = help.map(JSONValue.string)
    return .object(fields)
  }

  /// A tile labeled `label` showing `value`, with `sub` under it (the comparison or the
  /// window), the value in `tone`'s color for a number that needs attention, and `help`
  /// as its tooltip (`title`).
  public init(
    _ label: some SpansConvertible, value: some SpansConvertible,
    sub: (any SpansConvertible)? = nil, tone: Tone? = nil, help: String? = nil
  ) {
    self.label = label.spans
    self.value = value.spans
    self.sub = sub?.spans
    self.tone = tone
    self.help = help
  }
}

/// An `avatar`'s look (`variant`). Any other name reads as ``circle``.
public struct AvatarVariant: NamedValue, PropValue {
  /// White initials on a two-hue gradient, for people and providers; the default.
  public static let circle = Self(rawValue: "circle")
  /// A tinted squircle with mono initials, for bots, organizations and repositories.
  public static let square = Self(rawValue: "square")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// An `avatar`'s or `avatars`' size (`size`): 16, 20, 28 or 36 pixels square. Any other
/// name reads as ``md``.
public struct AvatarSize: NamedValue, PropValue {
  /// Large, 36 pixels.
  public static let lg = Self(rawValue: "lg")
  /// Medium, 28 pixels; the default.
  public static let md = Self(rawValue: "md")
  /// Small, 20 pixels.
  public static let sm = Self(rawValue: "sm")
  /// Extra small, 16 pixels.
  public static let xs = Self(rawValue: "xs")

  /// The name.
  public let rawValue: String

  /// The size named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// One avatar of an `avatars` (`items`): the props of an `avatar` but its `size`.
public struct AvatarsItem: Hashable, PropValue, Sendable {
  /// The name the mark stands for (`text`).
  let text: String?
  /// What picks its colors (`seed`).
  let seed: String?
  /// The icon or provider drawn instead of the initials (`icon`).
  let icon: IconName?
  /// The blob id of its picture (`blob`).
  let blob: String?
  /// Its look (`variant`).
  let variant: AvatarVariant?
  /// The tone of its status dot (`status`), which a stack does not draw.
  let status: Tone?
  /// Its tooltip and accessible name (`title`).
  let help: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = [:]
    fields["text"] = text.map(JSONValue.string)
    fields["seed"] = seed.map(JSONValue.string)
    fields["icon"] = icon?.json
    fields["blob"] = blob.map(JSONValue.string)
    fields["variant"] = variant?.json
    fields["status"] = status?.json
    fields["title"] = help.map(JSONValue.string)
    return .object(fields)
  }

  /// An avatar standing for `text`, whose colors `seed` picks (by default `text`), drawn
  /// as `icon` (an icon name, or `provider:<id>`) instead of the initials, or as the
  /// picture `blob` names, in `variant`, with `status` as its dot's tone and `help` as
  /// its tooltip and accessible name (`title`).
  public init(
    _ text: String? = nil, seed: String? = nil, icon: IconName? = nil,
    blob: String? = nil, variant: AvatarVariant? = nil, status: Tone? = nil,
    help: String? = nil
  ) {
    self.text = text
    self.seed = seed
    self.icon = icon
    self.blob = blob
    self.variant = variant
    self.status = status
    self.help = help
  }
}

/// A `media`-less image's built-in picture (`builtin`).
public struct BuiltinImage: NamedValue, PropValue {
  /// omp's animated gradient mark, the only one Tern ships.
  public static let omp = Self(rawValue: "omp")

  /// The name.
  public let rawValue: String

  /// The image named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `carousel`'s look (`variant`). Any other name reads as ``peek``.
public struct CarouselVariant: NamedValue, PropValue {
  /// Round arrow buttons over the slide's edges and page dots under it.
  public static let arrows = Self(rawValue: "arrows")
  /// The slide with the next one peeking in, a counter and a caption; the default.
  public static let peek = Self(rawValue: "peek")
  /// The slide with a row of thumbnails under it.
  public static let strip = Self(rawValue: "strip")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The height of a `carousel`'s slides (`h`).
public enum CarouselHeight: Hashable, PropValue, Sendable {
  /// This many character cells (`"40ch"`).
  case characters(Int)
  /// This many lines of text (`"10lines"`).
  case lines(Int)
  /// This many pixels.
  case pixels(Int)

  var json: JSONValue {
    switch self {
    case .characters(let count): .string(String(count) + "ch")
    case .lines(let count): .string(String(count) + "lines")
    case .pixels(let count): .integer(count)
    }
  }
}

/// An `attachment`'s look (`variant`). Any other name reads as ``chip``.
public struct AttachmentVariant: NamedValue, PropValue {
  /// A type tile, the name, a meta line and action icons; the default.
  public static let chip = Self(rawValue: "chip")
  /// A capsule with an icon, the name in mono and a ×, for a composer's tray.
  public static let pill = Self(rawValue: "pill")
  /// A thumbnail with the name under it and a corner ×, for image trays.
  public static let tile = Self(rawValue: "tile")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// An `attachment`'s upload state (`state`). Any other name reads as ``idle``.
public struct AttachmentState: NamedValue, PropValue {
  /// Uploaded: the settled look.
  public static let done = Self(rawValue: "done")
  /// Failed: the attachment is ringed red and its meta line is its `error`.
  public static let error = Self(rawValue: "error")
  /// At rest; the default.
  public static let idle = Self(rawValue: "idle")
  /// Busy after the upload, before it is usable.
  public static let processing = Self(rawValue: "processing")
  /// Busy uploading, drawing its progress.
  public static let uploading = Self(rawValue: "uploading")

  /// The name.
  public let rawValue: String

  /// The state named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// An item of a `tree` (`nodes`), with the items nested under it.
public struct TreeNode: Hashable, PropValue, Sendable {
  /// Whether an item shows its children, as it was asked.
  private enum Fold: Hashable, Sendable {
    case closed
    case open
  }

  /// The item's identity (`id`), which a `toggle` event names.
  let id: String
  /// The row's text (`label`).
  let label: Spans
  /// The icon before the label (`icon`).
  let icon: IconName?
  /// The items nested under it (`children`).
  let children: [Self]
  /// Whether `children` goes out even when it is empty.
  private let sendsChildren: Bool
  /// Whether its children show (`open`).
  private var fold: Fold?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id), "label": label.json]
    fields["icon"] = icon?.json
    switch fold {
    case .closed: fields["open"] = .bool(false)
    case .open: fields["open"] = .bool(true)
    case nil: break
    }
    if sendsChildren || !children.isEmpty {
      fields["children"] = .array(children.map(\.json))
    }
    return .object(fields)
  }

  /// An item labeled `label` whose id is `id`, drawn after `icon`, with no children.
  /// Ids are unique across the whole tree.
  public init(_ label: some SpansConvertible, id: String, icon: IconName? = nil) {
    self.id = id
    self.label = label.spans
    self.icon = icon
    children = []
    sendsChildren = false
  }

  /// An item labeled `label` whose id is `id`, drawn after `icon`, with the items
  /// `children` nested under it (`children`: a list, even an empty one). It is a parent
  /// when it has at least one.
  public init(
    _ label: some SpansConvertible, id: String, icon: IconName? = nil, children: [Self]
  ) {
    self.id = id
    self.label = label.spans
    self.icon = icon
    self.children = children
    sendsChildren = true
  }

  /// This item showing its children when `open` is true, and folded when it is false
  /// (`open`); by default a parent shows them folded.
  public func open(_ open: Bool = true) -> Self {
    var copy = self
    copy.fold = open ? .open : .closed
    return copy
  }
}

/// How a `table` picks and shows its sorted column (`variant`). Any other name reads as
/// ``check``.
public struct TableVariant: NamedValue, PropValue {
  /// Picked rows in the accent color with no checkboxes, the sorted column's header in
  /// a pill, for tables the keyboard drives.
  public static let bar = Self(rawValue: "bar")
  /// A column of checkboxes with a tri-state header box; the default.
  public static let check = Self(rawValue: "check")

  /// The name.
  public let rawValue: String

  /// The variant named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The direction a `table` is sorted in (`sort.dir`). Any other name reads as
/// ``ascending``.
public struct TableSortDirection: NamedValue, PropValue {
  /// Smallest first (`asc`), the arrow pointing up; the default.
  public static let ascending = Self(rawValue: "asc")
  /// Largest first (`desc`), the arrow pointing down.
  public static let descending = Self(rawValue: "desc")

  /// The name.
  public let rawValue: String

  /// The direction named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The column a `table` is sorted by and the direction (`sort`: `{col, dir}`), which a
/// `table` takes and a click on a sortable header asks for.
public struct TableSort: Hashable, PropValue, Sendable {
  /// The column's id (`col`).
  public let column: String
  /// The direction (`dir`).
  public let direction: TableSortDirection

  var json: JSONValue {
    .object(["col": .string(column), "dir": direction.json])
  }

  /// The sort by the column whose id is `column`, in `direction`.
  public init(_ column: String, _ direction: TableSortDirection = .ascending) {
    self.column = column
    self.direction = direction
  }
}

/// A column of a `table` (`cols`).
public struct TableColumn: Hashable, PropValue, Sendable {
  /// The key of this column's cell in each row (`id`).
  let id: String
  /// The header text (`head`).
  let head: Spans?
  /// The alignment of the header and the cells (`align`).
  let alignment: Alignment?
  /// Where a cell that doesn't fit is cut (`truncate`).
  let truncation: Truncation?
  /// How long the column stays when the table is narrow (`priority`).
  let priority: Int?
  /// Its share of the spare width (`grow`).
  let grow: Double?
  /// Whether its cells draw in the mono face (`mono`).
  let monospaced: Bool
  /// Whether its header sorts (`sortable`).
  let sortable: Bool

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id)]
    fields["head"] = head?.json
    fields["align"] = alignment?.json
    fields["truncate"] = truncation?.json
    fields["priority"] = priority.map(JSONValue.integer)
    fields["grow"] = grow.map(JSONValue.number)
    if monospaced {
      fields["mono"] = .bool(true)
    }
    if sortable {
      fields["sortable"] = .bool(true)
    }
    return .object(fields)
  }

  /// The column whose cells are keyed `id` in each row, headed `head` (the header row
  /// exists only when some column has one), with `alignment` (`"end"` for numbers) for
  /// the header and the cells, cut at `truncation` when a cell doesn't fit.
  ///
  /// When the table is too narrow, columns hide lowest `priority` first (by default 0);
  /// the spare width goes to the columns with a `grow` share above 0, in proportion;
  /// `monospaced` draws the cells in the mono face, for ids, hashes and sizes; and
  /// `sortable` makes its header send a `sort` action when clicked.
  public init(
    _ id: String, head: (any SpansConvertible)? = nil, alignment: Alignment? = nil,
    truncation: Truncation? = nil, priority: Int? = nil, grow: Double? = nil,
    monospaced: Bool = false, sortable: Bool = false
  ) {
    self.id = id
    self.head = head?.spans
    self.alignment = alignment
    self.truncation = truncation
    self.priority = priority
    self.grow = grow
    self.monospaced = monospaced
    self.sortable = sortable
  }
}

/// A small button of a `table`: a button cell, or an action of the selection bar
/// (`bar`). A click sends an `action` event with its act.
public struct TableButton: Hashable, PropValue, Sendable {
  /// The keys the button shows, in the form they were given.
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

  /// The label (`text`).
  var text: String?
  /// The act a click sends (`act`).
  var act: Act?
  /// The icon before the label (`icon`).
  var icon: IconName?
  /// The keycaps after the label (`keys`).
  private var keys: Keys?
  /// The look (`variant`).
  var variant: ButtonVariant?
  /// Whether it is dimmed and inert (`disabled`).
  var disabled = false
  /// The tooltip (`title`): read in the selection bar, not in a cell.
  var help: String?

  var json: JSONValue {
    wire(help: help)
  }

  /// This button as a cell's `button` prop, which has no tooltip.
  var cellJSON: JSONValue {
    wire(help: nil)
  }

  /// A button labeled `text` after `icon`, whose click sends an `action` event of `act`
  /// (`click` without one). A bar action may leave out `text`.
  public init(_ text: String? = nil, act: Act? = nil, icon: IconName? = nil) {
    self.text = text
    self.act = act
    self.icon = icon
  }

  /// This button showing `key` as a keycap after its label (`keys`, one string).
  /// Display only: the program handles the key.
  public func keyboardShortcut(_ key: String) -> Self {
    changing { $0.keys = .one(key) }
  }

  /// This button showing `keys` as keycaps after its label (`keys`, a list, even of one
  /// key). Display only: the program handles the keys.
  public func keyboardShortcut(_ keys: [String]) -> Self {
    changing { $0.keys = .several(keys) }
  }

  /// This button showing the keys `first`, `second` and `more` as keycaps after its
  /// label (`keys`, a list). Display only: the program handles the keys.
  public func keyboardShortcut(_ first: String, _ second: String, _ more: String...)
    -> Self
  {
    changing { $0.keys = .several([first, second] + more) }
  }

  /// This button's look (`variant`).
  public func variant(_ variant: ButtonVariant) -> Self {
    changing { $0.variant = variant }
  }

  /// This button dimmed and inert, sending nothing, when `disabled` is true
  /// (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    changing { $0.disabled = disabled }
  }

  /// This button with `text` as its tooltip (`title`). A button in a cell has none.
  public func help(_ text: String) -> Self {
    changing { $0.help = text }
  }

  private func wire(help: String?) -> JSONValue {
    var fields: [String: JSONValue] = [:]
    fields["text"] = text.map(JSONValue.string)
    fields["act"] = act?.json
    fields["icon"] = icon?.json
    fields["keys"] = keys?.json
    fields["variant"] = variant?.json
    if disabled {
      fields["disabled"] = .bool(true)
    }
    fields["title"] = help.map(JSONValue.string)
    return .object(fields)
  }

  private func changing(_ change: (inout Self) -> Void) -> Self {
    var copy = self
    change(&copy)
    return copy
  }
}

/// A cell of a `table` row: text, a badge, a button, a sparkline or a meter. A string or
/// spans is a plain text cell.
public struct TableCell: ExpressibleByStringLiteral, Hashable, PropValue, Sendable {
  /// The cell as the wire carries it.
  private let wire: JSONValue

  var json: JSONValue {
    wire
  }

  fileprivate init(wire: JSONValue) {
    self.wire = wire
  }

  /// A cell of the text `text`, which goes out as written: a string, or spans.
  public init(_ text: some SpansConvertible) {
    wire = text.spans.json
  }

  /// A cell of the plain text `value`.
  public init(stringLiteral value: String) {
    wire = .string(value)
  }

  /// Whether the two cells are the same wire value.
  public static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.wire == rhs.wire
  }

  private static func hash(_ value: JSONValue, into hasher: inout Hasher) {
    switch value {
    case .array(let items):
      hasher.combine(0)
      for item in items {
        hash(item, into: &hasher)
      }
    case .bool(let flag):
      hasher.combine(1)
      hasher.combine(flag)
    case .integer(let number):
      hasher.combine(2)
      hasher.combine(Double(number))
    case .null:
      hasher.combine(3)
    case .number(let number):
      hasher.combine(2)
      hasher.combine(number)
    case .object(let fields):
      hasher.combine(4)
      for key in fields.keys.sorted() {
        hasher.combine(key)
        fields[key].map { hash($0, into: &hasher) }
      }
    case .string(let text):
      hasher.combine(5)
      hasher.combine(text)
    }
  }

  /// Hashes the wire value, keys in order, so equal cells hash alike.
  public func hash(into hasher: inout Hasher) {
    Self.hash(wire, into: &hasher)
  }
}

/// A value a `table` cell reads from: a string, a substring, spans or a ``TableCell``.
/// A row's `cells:` takes any of them, so a literal, an interpolation, a `String` variable
/// and a `[TextSpan]` read as written; a badge, button, sparkline or meter is a
/// ``TableCell``, built with `.badge(…)`, `.button(…)`, `.spark(…)` or `.meter(…)`.
public protocol TableCellConvertible {
  /// The value as a table cell.
  var cell: TableCell { get }
}

extension TableCell: TableCellConvertible {
  /// The cell itself.
  public var cell: TableCell {
    self
  }
}

extension String: TableCellConvertible {
  /// The string as a plain text cell.
  public var cell: TableCell {
    TableCell(self)
  }
}

extension Substring: TableCellConvertible {
  /// The substring as a plain text cell.
  public var cell: TableCell {
    TableCell(self)
  }
}

extension TextSpan: TableCellConvertible {
  /// The span as a text cell.
  public var cell: TableCell {
    TableCell(self)
  }
}

extension Array: TableCellConvertible where Element == TextSpan {
  /// The spans as a text cell.
  public var cell: TableCell {
    TableCell(self)
  }
}

extension Spans: TableCellConvertible {
  /// The spans as a text cell.
  public var cell: TableCell {
    TableCell(self)
  }
}

extension TableCellConvertible where Self == TableCell {
  /// A cell of `text` after a status dot in `dot`'s color, or after `icon` in `tone`'s
  /// color (the icon's own color is the muted one without a tone), with `help` as its
  /// tooltip (`title`).
  public static func text(
    _ text: some SpansConvertible, dot: Tone? = nil, icon: IconName? = nil,
    tone: Tone? = nil, help: String? = nil
  ) -> TableCell {
    var fields: [String: JSONValue] = ["text": text.spans.json]
    fields["dot"] = dot?.json
    fields["icon"] = icon?.json
    fields["tone"] = tone?.json
    fields["title"] = help.map(JSONValue.string)
    return TableCell(wire: .object(fields))
  }

  /// A cell holding a badge reading `text` in `tone`, with `help` as its tooltip
  /// (`{badge: {text, tone?, title?}}`).
  public static func badge(_ text: String, tone: Tone? = nil, help: String? = nil)
    -> TableCell
  {
    var fields: [String: JSONValue] = ["text": .string(text)]
    fields["tone"] = tone?.json
    fields["title"] = help.map(JSONValue.string)
    return TableCell(wire: .object(["badge": .object(fields)]))
  }

  /// A cell holding the small button `button` (`{button: {…}}`); its click sends an
  /// `action` event of its act with the row as `item`, and does not select the row. Its
  /// tooltip is not read.
  public static func button(_ button: TableButton) -> TableCell {
    TableCell(wire: .object(["button": button.cellJSON]))
  }

  /// A cell holding a sparkline of `values`, oldest first, in `tone` (by default the
  /// accent), over the domain `min` to `max` (by default the values' range, so give both
  /// to make rows share a scale), with `help` as its tooltip (`{spark: {…}}`).
  public static func spark(
    _ values: [Double], tone: Tone? = nil, min: Double? = nil, max: Double? = nil,
    help: String? = nil
  ) -> TableCell {
    var fields: [String: JSONValue] = ["values": values.json]
    fields["tone"] = tone?.json
    fields["min"] = min.map(JSONValue.number)
    fields["max"] = max.map(JSONValue.number)
    fields["title"] = help.map(JSONValue.string)
    return TableCell(wire: .object(["spark": .object(fields)]))
  }

  /// A cell holding a thin meter (`{meter: {…}}`) filled to `value` (0 to 1; by default
  /// the sum of `parts`), or stacked from `parts`, tinted by `tone` and, at or above
  /// `thresholds`' levels, by them, with `help` as its tooltip. With neither `value` nor
  /// `parts` the bar is empty and marked unknown.
  public static func meter(
    _ value: Double? = nil, parts: [MeterPart] = [], tone: Tone? = nil,
    thresholds: Thresholds? = nil, help: String? = nil
  ) -> TableCell {
    var fields: [String: JSONValue] = [:]
    fields["value"] = value.map(JSONValue.number)
    if !parts.isEmpty {
      fields["parts"] = parts.json
    }
    fields["thresholds"] = thresholds?.json
    fields["tone"] = tone?.json
    fields["title"] = help.map(JSONValue.string)
    return TableCell(wire: .object(["meter": .object(fields)]))
  }
}

/// A row of a `table` (`rows`).
public struct TableRow: Hashable, PropValue, Sendable {
  /// The row's identity (`id`), which its events name as `item`.
  let id: String
  /// One cell per column id (`cells`).
  let cells: [String: TableCell]
  /// The row's tooltip (`title`).
  let help: String?
  /// The right-click actions (`menu`).
  let menu: [Act]
  /// Whether the row is dimmed and inert (`disabled`).
  var disabled = false
  /// Why it is, shown as its tooltip in place of `help` (`disabled`).
  var disabledReason: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id)]
    if !cells.isEmpty {
      fields["cells"] = .object(cells.mapValues(\.json))
    }
    fields["title"] = help.map(JSONValue.string)
    if !menu.isEmpty {
      fields["menu"] = .array(menu.map(\.json))
    }
    if let disabledReason {
      fields["disabled"] = .string(disabledReason)
    } else if disabled {
      fields["disabled"] = .bool(true)
    }
    return .object(fields)
  }

  /// A row whose id is `id` (unique in the table) holding `cells`, each keyed by the id
  /// of its column (a column with no cell is empty; a key that matches no column is
  /// ignored; a cell is a string, an interpolation, spans or a ``TableCell``). `help` is its tooltip (`title`), and `menu` its right-click actions, each
  /// sent as an `action` event with the row as `item`, which Copy row follows. A key
  /// given twice keeps its last cell.
  public init(
    _ id: String, cells: KeyValuePairs<String, any TableCellConvertible> = [:],
    help: String? = nil,
    menu: [Act] = []
  ) {
    self.id = id
    self.cells = Dictionary(cells.map { ($0.key, $0.value.cell) }) { _, last in last }
    self.help = help
    self.menu = menu
  }

  /// This row dimmed to the faintest color, sending no event and offering no menu, when
  /// `disabled` is true (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    var copy = self
    copy.disabled = disabled
    copy.disabledReason = nil
    return copy
  }

  /// This row disabled, with `reason` as its tooltip in place of its `help`
  /// (`disabled`).
  public func disabled(reason: String) -> Self {
    var copy = self
    copy.disabledReason = reason
    return copy
  }
}
