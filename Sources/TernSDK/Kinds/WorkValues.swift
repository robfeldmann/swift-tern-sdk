import TernWire

/// The fields of an object a prop holds, set only where the value has one: a field is
/// never written as JSON `null`, which the terminal would read as a value.
struct WorkFields {
  /// The fields set so far.
  var storage: [String: JSONValue] = [:]

  /// The object.
  var json: JSONValue { .object(storage) }

  /// Sets `name` to `value` when there is one.
  mutating func set(_ name: String, _ value: (some PropValue)?) {
    if let json = value?.json {
      storage[name] = json
    }
  }
}

/// A `keys` field in the form it was given: a string as the string, a list as a list.
enum WorkKeys: Hashable, Sendable {
  case one(String)
  case several([String])

  /// The keys, as the wire carries them.
  var json: JSONValue {
    switch self {
    case .one(let key): .string(key)
    case .several(let keys): .array(keys.map(JSONValue.string))
    }
  }
}

// MARK: - checklist

/// A `checklist`'s presentation (`mode`). Any other name reads as ``full``.
public struct ChecklistMode: NamedValue, PropValue {
  /// The whole list, in phases, the default.
  public static let full = Self(rawValue: "full")
  /// A pill with the open items in a popover, which sends `activate` when clicked.
  public static let hud = Self(rawValue: "hud")
  /// A "still open" reminder with the open items under a disclosure.
  public static let reminder = Self(rawValue: "reminder")

  /// The name.
  public let rawValue: String

  /// The mode named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `checklist` item's state (`items[].status`). Any other name reads as ``pending``.
public struct ChecklistItemStatus: NamedValue, PropValue {
  /// Being worked on.
  public static let active = Self(rawValue: "active")
  /// Waiting on something, which the item's `note` may say.
  public static let blocked = Self(rawValue: "blocked")
  /// Finished.
  public static let done = Self(rawValue: "done")
  /// Given up on.
  public static let dropped = Self(rawValue: "dropped")
  /// Not started, the default.
  public static let pending = Self(rawValue: "pending")

  /// The name.
  public let rawValue: String

  /// The state named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// One item of a `checklist` phase (`phases[].items`).
public struct ChecklistItem: Hashable, PropValue, Sendable {
  /// The item's id, which keys its `fresh` animation.
  let id: String
  /// The item's text.
  let text: Spans
  /// The item's state.
  let status: ChecklistItemStatus?
  /// A line under the item.
  let note: Spans?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("id", id)
    fields.set("text", text)
    fields.set("status", status)
    fields.set("note", note)
    return fields.json
  }

  /// An item with id `id` reading `text`, in state `status`
  /// (``ChecklistItemStatus/pending`` when none), with `note` as a line under it.
  public init(
    _ text: some SpansConvertible, id: String, status: ChecklistItemStatus? = nil,
    note: (any SpansConvertible)? = nil
  ) {
    self.id = id
    self.text = text.spans
    self.status = status
    self.note = note?.spans
  }
}

/// One phase of a `checklist` (`phases`): a titled group of items that folds.
public struct ChecklistPhase: Hashable, PropValue, Sendable {
  /// The phase's id, which keys its local fold.
  let id: String
  /// The phase's title.
  let title: Spans?
  /// Whether it starts folded.
  var collapsed: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  /// The phase's items.
  let items: [ChecklistItem]

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("id", id)
    fields.set("title", title)
    fields.set("collapsed", collapsed)
    fields.set("items", items)
    return fields.json
  }

  /// A phase with id `id` holding `items`, titled `title` (untitled when none).
  public init(_ id: String, title: (any SpansConvertible)? = nil, items: [ChecklistItem])
  {
    self.id = id
    self.title = title?.spans
    self.collapsed = nil
    self.items = items
  }

  /// This phase starting folded when `collapsed` is true, open when false; a phase that
  /// never says folds when it is complete (`collapsed`).
  public func collapsed(_ collapsed: Bool = true) -> Self {
    var copy = self
    copy.collapsed = collapsed
    return copy
  }
}

// MARK: - suggestions

/// A `suggestions`'s look (`variant`). Any other name reads as ``chips``.
public struct SuggestionsVariant: NamedValue, PropValue {
  /// Small cards, each with its text and a muted line under it.
  public static let cards = Self(rawValue: "cards")
  /// Chips, the default.
  public static let chips = Self(rawValue: "chips")
  /// Numbered rows, with their keys at the right.
  public static let rows = Self(rawValue: "rows")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// One suggestion of a `suggestions` (`items`): a prompt to ask next.
public struct SuggestionsItem: Hashable, PropValue, Sendable {
  /// The suggestion's id, which `activate` names (else its text).
  var id: String?
  /// The prompt as shown.
  let text: String
  /// A second line: muted after the text in `rows`, under it in `cards`, the tooltip in
  /// `chips`.
  var detail: String?
  /// The leading icon.
  var icon: IconName?
  /// The keycaps at the right of a row.
  var keys: WorkKeys?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("id", id)
    fields.set("text", text)
    fields.set("detail", detail)
    fields.set("icon", icon)
    fields.set("keys", keys?.json)
    return fields.json
  }

  /// A suggestion reading `text`, named `id` in the `activate` event (its text by
  /// default), with `detail` as its second line and `icon` leading it.
  public init(
    _ text: String, id: String? = nil, detail: String? = nil, icon: IconName? = nil
  ) {
    self.id = id
    self.text = text
    self.detail = detail
    self.icon = icon
  }

  /// This suggestion showing `key` as a keycap at the right of a row (`keys`, one
  /// string). Display only: the program handles the key.
  public func keyboardShortcut(_ key: String) -> Self {
    var copy = self
    copy.keys = .one(key)
    return copy
  }

  /// This suggestion showing `keys` as keycaps at the right of a row (`keys`, a list,
  /// even of one key); `[]` shows none, where a row shows its number by default.
  public func keyboardShortcut(_ keys: [String]) -> Self {
    var copy = self
    copy.keys = .several(keys)
    return copy
  }

  /// This suggestion showing the keys `first`, `second` and `more` as keycaps at the
  /// right of a row (`keys`, a list): `"cmd", "t"`.
  public func keyboardShortcut(_ first: String, _ second: String, _ more: String...)
    -> Self
  {
    var copy = self
    copy.keys = .several([first, second] + more)
    return copy
  }
}

// MARK: - block

/// A `block`'s state (`state`): anything but ``running`` reads as ``done``.
public struct BlockState: NamedValue, PropValue {
  /// The command finished, the default.
  public static let done = Self(rawValue: "done")
  /// The command is still running.
  public static let running = Self(rawValue: "running")

  /// The name.
  public let rawValue: String

  /// The state named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

// MARK: - agent

/// An `agent`'s state (`status`), its own vocabulary: the `tool` statuses do not apply.
/// Any other name reads as ``pending``.
public struct AgentStatus: NamedValue, PropValue {
  /// Stopped by the user or the program: a slash.
  public static let aborted = Self(rawValue: "aborted")
  /// Finished: a check.
  public static let done = Self(rawValue: "done")
  /// Failed: an x.
  public static let failed = Self(rawValue: "failed")
  /// Standing by: a hollow ring.
  public static let idle = Self(rawValue: "idle")
  /// Paused: a hollow ring.
  public static let parked = Self(rawValue: "parked")
  /// Waiting to start, the default: a hollow ring.
  public static let pending = Self(rawValue: "pending")
  /// Working: a live pulse.
  public static let running = Self(rawValue: "running")

  /// The name.
  public let rawValue: String

  /// The state named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// What an `agent` reports about its work (`stats`): each part shows only when given. The
/// timer counts on from `age` while the agent runs or waits, and shows `took` once it is
/// settled. Without stats the row has no timer.
public struct AgentStats: Hashable, PropValue, Sendable {
  /// The tool calls made, shown when above 0.
  var tools: Int?
  /// The requests made, shown when above 0.
  var requests: Int?
  /// The share done, 0 to 1, drawn as a ring while the agent runs.
  var done: Double?
  /// The context used: a fraction from 0 to 1, or a percent above 1.
  var context: Double?
  /// The meter's tooltip and label, else "N% context".
  var contextLabel: String?
  /// The tokens used, shown when `context` is absent.
  var tokens: Int?
  /// The cost in dollars, shown when above 0.
  var cost: Double?
  /// The milliseconds already elapsed when sent.
  var age: Int?
  /// The final duration in milliseconds.
  var took: Int?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("tools", tools)
    fields.set("requests", requests)
    fields.set("done", done)
    fields.set("context", context)
    fields.set("contextLabel", contextLabel)
    fields.set("tokens", tokens)
    fields.set("cost", cost)
    fields.set("age", age)
    fields.set("took", took)
    return fields.json
  }

  /// Stats with the parts given.
  public init(
    tools: Int? = nil, requests: Int? = nil, done: Double? = nil, context: Double? = nil,
    contextLabel: String? = nil, tokens: Int? = nil, cost: Double? = nil, age: Int? = nil,
    took: Int? = nil
  ) {
    self.tools = tools
    self.requests = requests
    self.done = done
    self.context = context
    self.contextLabel = contextLabel
    self.tokens = tokens
    self.cost = cost
    self.age = age
    self.took = took
  }
}

/// The tool an `agent` runs now (`tool`), shown on its second line while it runs.
public struct AgentTool: Hashable, PropValue, Sendable {
  /// The tool's name, which picks its icon.
  let name: String
  /// What it is doing, shimmering.
  let intent: Spans?
  /// The milliseconds elapsed when sent.
  let age: Int?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("name", name)
    fields.set("intent", intent)
    fields.set("age", age)
    return fields.json
  }

  /// The tool `name` doing `intent`, `age` milliseconds in.
  public init(_ name: String, intent: (any SpansConvertible)? = nil, age: Int? = nil) {
    self.name = name
    self.intent = intent?.spans
    self.age = age
  }
}

/// An `agent`'s retry countdown (`retry`), which wins over its tool on the second line.
public struct AgentRetry: Hashable, PropValue, Sendable {
  /// The attempt (1 when absent).
  var attempt: Int?
  /// The attempts allowed (1 when absent).
  var max: Int?
  /// The wait before the next attempt, in milliseconds.
  var delay: Int?
  /// The milliseconds of the wait already gone when sent.
  var age: Int?
  /// The error, shown as the line's tooltip.
  var error: String?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("attempt", attempt)
    fields.set("max", max)
    fields.set("delay", delay)
    fields.set("age", age)
    fields.set("error", error)
    return fields.json
  }

  /// A countdown with the parts given.
  public init(
    attempt: Int? = nil, max: Int? = nil, delay: Int? = nil, age: Int? = nil,
    error: String? = nil
  ) {
    self.attempt = attempt
    self.max = max
    self.delay = delay
    self.age = age
    self.error = error
  }
}

// MARK: - tool

/// How a `tool`'s string `target` is drawn (`targetKind`). Any other name reads as
/// ``text``.
public struct ToolTargetKind: NamedValue, PropValue {
  /// One shell line split into runs: programs, flags, strings, variables and operators.
  public static let command = Self(rawValue: "command")
  /// A path: the directory dim, the file strong, a `:12` or `:13-36` suffix quiet.
  public static let path = Self(rawValue: "path")
  /// The text between two curly quotes.
  public static let pattern = Self(rawValue: "pattern")
  /// The text between two curly quotes.
  public static let query = Self(rawValue: "query")
  /// The text as given, the default.
  public static let text = Self(rawValue: "text")

  /// The name.
  public let rawValue: String

  /// The kind named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `tool`'s frame (`frame`). Any other name reads as ``card``.
public struct ToolFrame: NamedValue, PropValue {
  /// One ring, warning-toned while it waits for approval and red on an error, the
  /// default.
  public static let card = Self(rawValue: "card")
  /// No ring, tint or status bar: a head line and an indented body.
  public static let inline = Self(rawValue: "inline")

  /// The name.
  public let rawValue: String

  /// The frame named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// How a `tool` clamps its body while folded (`preview`).
public struct ToolPreview: Hashable, PropValue, Sendable {
  /// The whole body, its children clamping themselves.
  public static let children = Self(json: "children")

  /// The value as the wire carries it.
  let json: JSONValue

  /// The body's first `count` lines, under a fade.
  public static func lines(_ count: Int) -> Self {
    Self(json: ["lines": .integer(count)])
  }

  /// The body's last `count` lines, under a fade; this wins over ``lines(_:)``.
  public static func tail(_ count: Int) -> Self {
    Self(json: ["tail": .integer(count)])
  }
}

/// A hover button of a `tool` (`tools`). A click runs its `id` as an action on the tool:
/// `copy`, `open` and `toggle` do what they do on any node, any other id sends `action`.
public struct ToolButton: Hashable, PropValue, Sendable {
  /// The action's id.
  let id: String
  /// The button's label, else the id.
  let label: String?
  /// The keycaps it shows.
  var keys: WorkKeys?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("id", id)
    fields.set("label", label)
    fields.set("keys", keys?.json)
    return fields.json
  }

  /// A button running `id`, labeled `label`.
  public init(_ id: String, label: String? = nil) {
    self.id = id
    self.label = label
  }

  /// This button showing `key` as its keycap (`keys`, one string). Display only.
  public func keyboardShortcut(_ key: String) -> Self {
    var copy = self
    copy.keys = .one(key)
    return copy
  }

  /// This button showing `keys` as keycaps (`keys`, a list, even of one key). Display
  /// only.
  public func keyboardShortcut(_ keys: [String]) -> Self {
    var copy = self
    copy.keys = .several(keys)
    return copy
  }

  /// This button showing the keys `first`, `second` and `more` as keycaps (`keys`, a
  /// list): `"cmd", "c"`. Display only.
  public func keyboardShortcut(_ first: String, _ second: String, _ more: String...)
    -> Self
  {
    var copy = self
    copy.keys = .several([first, second] + more)
    return copy
  }
}

/// The approval look of a `tool` while its status is `ask` (`confirm`). Any other name
/// reads as ``card``.
public struct ToolConfirm: NamedValue, PropValue {
  /// A warning-toned frame, a pulsing chip and Deny and Allow buttons in a foot, the
  /// default.
  public static let card = Self(rawValue: "card")
  /// A radio list of scopes (how long the yes lasts), then the buttons.
  public static let scopes = Self(rawValue: "scopes")
  /// One compact warning strip under the head.
  public static let strip = Self(rawValue: "strip")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// One scope of a `tool`'s approval (`ask.scopes`): how long a yes lasts.
public struct ToolScope: Hashable, PropValue, Sendable {
  /// The scope's id, sent as the buttons' `value`.
  let id: String
  /// Its label, else the id.
  let label: String?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("id", id)
    fields.set("label", label)
    return fields.json
  }

  /// The scope `id`, labeled `label`.
  public init(_ id: String, label: String? = nil) {
    self.id = id
    self.label = label
  }
}

/// A `tool`'s approval panel (`ask`): its question and buttons' labels, and for the
/// `scopes` look its scopes.
public struct ToolAsk: Hashable, PropValue, Sendable {
  /// The question.
  var text: String?
  /// The Allow button's label.
  var allow: String?
  /// The Deny button's label.
  var deny: String?
  /// The Always button's label, or whether it is hidden.
  var always: JSONValue?
  /// The radios of the `scopes` look.
  var scopes: [ToolScope]
  /// The selected scope.
  var scope: String?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("text", text)
    fields.set("allow", allow)
    fields.set("deny", deny)
    fields.set("always", always)
    if !scopes.isEmpty {
      fields.set("scopes", scopes)
    }
    fields.set("scope", scope)
    return fields.json
  }

  /// An approval panel asking `text`, with the labels given (`Allow`, `Deny` and
  /// `Always` by default). `scopes` are the radios of the `scopes` look (once, session
  /// and always when empty), `scope` the selected one, which wins over the person's
  /// pick.
  public init(
    _ text: String? = nil, allow: String? = nil, deny: String? = nil,
    always: String? = nil, scopes: [ToolScope] = [], scope: String? = nil
  ) {
    self.text = text
    self.allow = allow
    self.deny = deny
    self.always = always.map(JSONValue.string)
    self.scopes = scopes
    self.scope = scope
  }

  /// This panel without its Always button (`always` false) in the `card` look.
  public func withoutAlways() -> Self {
    var copy = self
    copy.always = .bool(false)
    return copy
  }
}

/// How a person answered a `tool`'s approval (`approved`), shown as a head chip under any
/// status.
public struct ToolApproval: NamedValue, PropValue {
  /// Allowed every time.
  public static let always = Self(rawValue: "always")
  /// Denied.
  public static let denied = Self(rawValue: "denied")
  /// Allowed this once.
  public static let once = Self(rawValue: "once")
  /// Allowed for the session.
  public static let session = Self(rawValue: "session")

  /// The name.
  public let rawValue: String

  /// The answer named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

// MARK: - message

/// A `message`'s look (`variant`). Any other name reads as ``auto``.
public struct MessageVariant: NamedValue, PropValue {
  /// The agent chat look, the default: an accent bubble for the end side, plain prose
  /// under a small avatar and the name for the start side.
  public static let auto = Self(rawValue: "auto")
  /// Bubbles on both sides, the start side soft gray beside an avatar.
  public static let bubble = Self(rawValue: "bubble")
  /// Rows from the left with an avatar, a name and a time, the body under them.
  public static let flat = Self(rawValue: "flat")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// Which side a `message` is on (`side`). Any other name reads as ``start``.
public struct MessageSide: NamedValue, PropValue {
  /// The local user: the right side, and the accent bubble in `auto` and `bubble`.
  public static let end = Self(rawValue: "end")
  /// Someone else, the default.
  public static let start = Self(rawValue: "start")

  /// The name.
  public let rawValue: String

  /// The side named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// When a `message`'s actions show (`reveal`). Any other name reads as ``hover``.
public struct MessageReveal: NamedValue, PropValue {
  /// Kept up, for the latest answer.
  public static let always = Self(rawValue: "always")
  /// On the pointer, the default.
  public static let hover = Self(rawValue: "hover")

  /// The name.
  public let rawValue: String

  /// The moment named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A reaction chip under a `message` (`reactions`).
public struct MessageReaction: Hashable, PropValue, Sendable {
  /// The emoji or glyph, which is the reaction's identity.
  let text: String
  /// How many reacted, hidden at 0.
  let count: Int?
  /// Whether the local user reacted.
  var on: Bool?  // swiftlint:disable:this discouraged_optional_boolean

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("text", text)
    fields.set("count", count)
    fields.set("on", on)
    return fields.json
  }

  /// A chip of `text` that `count` have reacted with (0 when nil).
  public init(_ text: String, count: Int? = nil) {
    self.text = text
    self.count = count
    self.on = nil
  }

  /// This reaction drawn as the local user's own when `on` is true (`on`).
  public func on(_ on: Bool = true) -> Self {
    var copy = self
    copy.on = on
    return copy
  }
}

// MARK: - stacktrace

/// A `stacktrace`'s look (`variant`). Any other name reads as ``frames``.
public struct StacktraceVariant: NamedValue, PropValue {
  /// An error card with app frames and folded library runs, the default.
  public static let frames = Self(rawValue: "frames")
  /// The frame list beside the selected frame's highlighted code.
  public static let split = Self(rawValue: "split")
  /// A mono well of `at fn (file:line:col)` lines with Copy at the foot.
  public static let mono = Self(rawValue: "mono")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The error a `stacktrace` heads with (`error`).
public struct StackError: Hashable, PropValue, Sendable {
  let type: String?
  let message: String?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("type", type)
    fields.set("message", message)
    return fields.json
  }

  /// An error of `type` with `message`; either may be left out.
  public init(type: String? = nil, message: String? = nil) {
    self.type = type
    self.message = message
  }
}

/// A source excerpt for a `stacktrace` frame, shown by the `split` look
/// (`frames[].code`).
public struct StackCode: Hashable, PropValue, Sendable {
  let start: Int?
  let lines: [String]
  let line: Int?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("start", start)
    fields.storage["lines"] = .array(lines.map(JSONValue.string))
    fields.set("line", line)
    return fields.json
  }

  /// The `lines` of source whose first is line `start` (1 when nil), with `line` marked
  /// (the frame's own line when nil).
  public init(start: Int? = nil, lines: [String], line: Int? = nil) {
    self.start = start
    self.lines = lines
    self.line = line
  }
}

/// One frame of a `stacktrace`, innermost first (`frames`).
public struct StackFrame: Hashable, PropValue, Sendable {
  let fn: String?
  let file: String?
  let line: Int?
  let col: Int?
  var app: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  var code: StackCode?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("fn", fn)
    fields.set("file", file)
    fields.set("line", line)
    fields.set("col", col)
    fields.set("app", app)
    fields.set("code", code)
    return fields.json
  }

  /// A frame in function `fn` (`<anonymous>` when empty or nil) at `file`, 1-based `line`
  /// and `col`.
  public init(fn: String? = nil, file: String? = nil, line: Int? = nil, col: Int? = nil) {
    self.fn = fn
    self.file = file
    self.line = line
    self.col = col
  }

  /// This frame as the program's own code (`true`) or a library's (`false`: folded in
  /// `frames`, dim elsewhere), sent as written; unset it is the program's.
  public func app(_ app: Bool) -> Self {
    var copy = self
    copy.app = app
    return copy
  }

  /// This frame with the source excerpt `code`, for `split`.
  public func code(_ code: StackCode) -> Self {
    var copy = self
    copy.code = code
    return copy
  }
}

// MARK: - trace

/// A `trace`'s look (`variant`). Any other name reads as ``rail``.
public struct TraceVariant: NamedValue, PropValue {
  /// A bare card: a head, a prose body on a hairline and a row of source chips.
  public static let card = Self(rawValue: "card")
  /// Lines on a vertical hairline rail, one glyph per step, the default.
  public static let rail = Self(rawValue: "rail")
  /// One line, "Worked for 12s · 5 steps", that unfolds into a compact list.
  public static let summary = Self(rawValue: "summary")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A source chip of a `trace` or one of its lines (`sources`): a click opens `href`.
public struct TraceSource: Hashable, PropValue, Sendable {
  let title: String?
  let href: String?
  let site: String?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("title", title)
    fields.set("href", href)
    fields.set("site", site)
    return fields.json
  }

  /// A chip for the page at `href` called `title` (the tooltip), showing `site` after a
  /// colored dot (the host of `href`, without `www.`, when nil).
  public init(title: String? = nil, href: String? = nil, site: String? = nil) {
    self.title = title
    self.href = href
    self.site = site
  }
}

/// One step of a `trace` (`lines`). A child of the trace keyed by its `id` is the content
/// that opens under it.
public struct TraceLine: Hashable, PropValue, Sendable {
  let id: String?
  var icon: IconName?
  let title: Spans?
  let target: Spans?
  var detail: Spans?
  var status: WorkStatus?
  var age: Int?
  var took: Int?
  var open: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  var sources: [TraceSource]?  // swiftlint:disable:this discouraged_optional_collection

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("id", id)
    fields.set("icon", icon)
    fields.set("title", title)
    fields.set("target", target)
    fields.set("detail", detail)
    fields.set("status", status)
    fields.set("age", age)
    fields.set("took", took)
    fields.set("open", open)
    fields.set("sources", sources)
    return fields.json
  }

  /// A step identified by `id` (its index when nil, which is also the `toggle` event's
  /// `item`), described in words by `title`, and acting on `target`, in mono.
  public init(
    id: String? = nil, title: (any SpansConvertible)? = nil,
    target: (any SpansConvertible)? = nil
  ) {
    self.id = id
    self.title = title?.spans
    self.target = target?.spans
  }

  /// This step with the glyph `icon` (`clock`, `terminal`, `globe`, `search`, …), tinted
  /// by its status.
  public func icon(_ icon: IconName) -> Self {
    var copy = self
    copy.icon = icon
    return copy
  }

  /// This step with a dim line `detail` under its row.
  public func detail(_ detail: some SpansConvertible) -> Self {
    var copy = self
    copy.detail = detail.spans
    return copy
  }

  /// This step in state `status` (``WorkStatus/pending`` when unset): its glyph, its
  /// shimmer while running and its timer.
  public func status(_ status: WorkStatus) -> Self {
    var copy = self
    copy.status = status
    return copy
  }

  /// This step's milliseconds elapsed when sent, the live timer while it runs.
  public func age(_ age: Int) -> Self {
    var copy = self
    copy.age = age
    return copy
  }

  /// This step's milliseconds once settled (else `age`).
  public func took(_ took: Int) -> Self {
    var copy = self
    copy.took = took
    return copy
  }

  /// This step with its content shown or hidden, as written; a change wins over the
  /// user's choice. Ignored without content.
  public func open(_ open: Bool = true) -> Self {
    var copy = self
    copy.open = open
    return copy
  }

  /// This step with chips `sources` under it.
  public func sources(_ sources: [TraceSource]) -> Self {
    var copy = self
    copy.sources = sources
    return copy
  }
}

// MARK: - questions

/// A `questions` node's look (`variant`). Any other name reads as ``steps``.
public struct QuestionsVariant: NamedValue, PropValue {
  /// Prompt, keyed chips and a hint in the flow: one quick question mid-transcript.
  public static let inline = Self(rawValue: "inline")
  /// Every question in order; answered ones fold to one line.
  public static let list = Self(rawValue: "list")
  /// One card per question with progress and Back, Skip and Next, the default.
  public static let steps = Self(rawValue: "steps")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A choice of a question (`items[].choices`): a bare string as value and label, or a
/// value with its own label and a second line.
public struct QuestionChoice: Hashable, PropValue, ExpressibleByStringLiteral, Sendable {
  let value: String
  let label: String?
  let detail: String?
  let bare: Bool

  var json: JSONValue {
    if bare {
      return .string(value)
    }
    var fields = WorkFields()
    fields.set("value", value)
    fields.set("label", label)
    fields.set("detail", detail)
    return fields.json
  }

  /// A choice sent as the bare string `value`, which is also its label.
  public init(_ value: String) {
    self.value = value
    self.label = nil
    self.detail = nil
    self.bare = true
  }

  /// A choice sent as the bare string `value`, which is also its label.
  public init(stringLiteral value: String) {
    self.init(value)
  }

  /// A choice whose answer is `value`, drawn as `label` (the value when nil) with a
  /// second line `detail` on a card (`steps` only).
  public init(value: String, label: String? = nil, detail: String? = nil) {
    self.value = value
    self.label = label
    self.detail = detail
    self.bare = false
  }
}

/// A question's free-text answer (`items[].other`), taken from the `input` child keyed
/// `<question id>.other`.
public struct QuestionOther: Hashable, PropValue, Sendable {
  /// A free-text answer with no placeholder, sent as `true`.
  public static let enabled = Self(placeholder: nil)

  let placeholder: String?

  var json: JSONValue {
    guard let placeholder else {
      return .bool(true)
    }
    return .object(["placeholder": .string(placeholder)])
  }

  /// A free-text answer whose field says `placeholder`, sent as `{ placeholder }`.
  public static func placeholder(_ placeholder: String) -> Self {
    Self(placeholder: placeholder)
  }
}

/// A question's answer (`answers`): a choice value or text, or an array of values for a
/// `multi` question.
public enum QuestionAnswer: Hashable, PropValue, Sendable {
  /// The values of a `multi` question's picks.
  case many([String])
  /// A choice's value, or the text of an Other answer.
  case one(String)

  var json: JSONValue {
    switch self {
    case .one(let value): .string(value)
    case .many(let values): .array(values.map(JSONValue.string))
    }
  }

  /// The answer `json` holds, or nil for anything but a string or an array of strings.
  init?(json: JSONValue) {
    switch json {
    case .string(let value):
      self = .one(value)
    case .array(let items):
      var values: [String] = []
      for case .string(let value) in items {
        values.append(value)
      }
      guard values.count == items.count else {
        return nil
      }
      self = .many(values)
    default:
      return nil
    }
  }
}

extension QuestionAnswer: ExpressibleByStringLiteral, ExpressibleByArrayLiteral {
  /// The answer `value`.
  public init(stringLiteral value: String) {
    self = .one(value)
  }

  /// The picks `values` of a `multi` question.
  public init(arrayLiteral values: String...) {
    self = .many(values)
  }
}

/// One question of a `questions` node (`items`).
public struct Question: Hashable, PropValue, Sendable {
  let id: String
  let prompt: String?
  var description: String?
  let choices: [QuestionChoice]
  var multi: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  var other: QuestionOther?
  var required: Bool?  // swiftlint:disable:this discouraged_optional_boolean

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("id", id)
    fields.set("prompt", prompt)
    fields.set("description", description)
    fields.set("choices", choices.isEmpty ? nil : choices)
    fields.set("multi", multi)
    fields.set("other", other)
    fields.set("required", required)
    return fields.json
  }

  /// A question identified by `id` (the `item` of its events and its key in `answers`),
  /// asking `prompt`, with `choices`. A question with no `id` would be skipped, so this
  /// one has one; none sent when `choices` is empty.
  public init(id: String, prompt: String? = nil, choices: [QuestionChoice] = []) {
    self.id = id
    self.prompt = prompt
    self.choices = choices
  }

  /// This question with a line `description` under the prompt.
  public func description(_ description: String) -> Self {
    var copy = self
    copy.description = description
    return copy
  }

  /// This question taking several picks: its answer is an array of values (`multi`).
  public func multi(_ multi: Bool = true) -> Self {
    var copy = self
    copy.multi = multi
    return copy
  }

  /// This question taking a free-text answer from the `input` child keyed
  /// `<id>.other` (`other`).
  public func other(_ other: QuestionOther) -> Self {
    var copy = self
    copy.other = other
    return copy
  }

  /// This question with no Skip: Next waits for its answer, Submit for every required one
  /// (`required`).
  public func required(_ required: Bool = true) -> Self {
    var copy = self
    copy.required = required
    return copy
  }
}

// MARK: - prefs

/// A page of a `prefs` node's navigation (`pages`).
public struct PrefsPage: Hashable, PropValue, Sendable {
  let id: String
  let label: String?
  let group: String?
  let icon: IconName?
  var disabled: String?
  var changed: Int?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("id", id)
    fields.set("label", label)
    fields.set("group", group)
    fields.set("icon", icon)
    fields.set("disabled", disabled)
    fields.set("changed", changed)
    return fields.json
  }

  /// A page `id` named `label` (the id when nil) in the nav group `group` (consecutive
  /// pages of one group share its heading) with `icon` (`sliders` when nil).
  public init(
    _ id: String, label: String? = nil, group: String? = nil, icon: IconName? = nil
  ) {
    self.id = id
    self.label = label
    self.group = group
    self.icon = icon
  }

  /// This page dimmed, with `reason` as its tooltip: it can't be opened (`disabled`).
  public func disabled(_ reason: String) -> Self {
    var copy = self
    copy.disabled = reason
    return copy
  }

  /// This page showing `count` settings changed from their default (`changed`; hidden
  /// at 0).
  public func changed(_ count: Int) -> Self {
    var copy = self
    copy.changed = count
    return copy
  }
}

/// How a choice control draws its options (`style`). Any other name reads as ``auto``.
public struct PrefsChoiceStyle: NamedValue, PropValue {
  /// Segments for 2 to 4 options whose labels total 28 characters or fewer, else a popup
  /// button: the default.
  public static let auto = Self(rawValue: "auto")
  /// Segments that select at once.
  public static let segmented = Self(rawValue: "segmented")
  /// A popup button showing the current label.
  public static let menu = Self(rawValue: "menu")

  /// The name.
  public let rawValue: String

  /// The style named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// An option of a choice or multi control (`options`).
public struct PrefsOption: Hashable, PropValue, Sendable {
  let value: String
  let label: String?
  let detail: String?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("value", value)
    fields.set("label", label)
    fields.set("detail", detail)
    return fields.json
  }

  /// An option whose value is `value`, drawn as `label` (the value when nil), with
  /// `detail` as a segment's tooltip or a menu option's second line.
  public init(_ value: String, label: String? = nil, detail: String? = nil) {
    self.value = value
    self.label = label
    self.detail = detail
  }
}

/// The control of a `prefs` row (`control`): one of seven kinds, each made by its own
/// factory.
public struct PrefsControl: Hashable, PropValue, Sendable {
  let kind: String
  var fields: [String: JSONValue]

  var json: JSONValue {
    var all = fields
    all["k"] = .string(kind)
    return .object(all)
  }

  private init(_ kind: String, _ fields: [String: JSONValue] = [:]) {
    self.kind = kind
    self.fields = fields
  }

  /// A toggle, on or off; a click flips it and sends `change` with a boolean.
  public static func `switch`(on: Bool) -> Self {
    Self("switch", ["on": .bool(on)])
  }

  /// A choice of `options` with `value` picked, as segments or a popup per `style`
  /// (``PrefsChoiceStyle/auto`` when nil).
  public static func choice(
    value: String, options: [PrefsOption], style: PrefsChoiceStyle? = nil
  ) -> Self {
    var fields: [String: JSONValue] = [
      "value": .string(value), "options": options.json,
    ]
    fields["style"] = style?.json
    return Self("choice", fields)
  }

  /// A stepper at `value`, kept within `min` and `max` and moved by `step` (1 when nil),
  /// showing `unit` after the number. A whole number goes out as an integer, any other as
  /// a fraction. The numbers are finite: one that is not (infinity, not a number) goes
  /// out as `null`, as JSON has no such number. `labels` name values by number and then
  /// replace the step: the stepper goes to the next key, which is written as JSON writes
  /// the number (`"2"`, `"0.5"`).
  public static func number(
    value: Double, min: Double? = nil, max: Double? = nil, step: Double? = nil,
    unit: String? = nil, labels: [Double: String] = [:]
  ) -> Self {
    var fields: [String: JSONValue] = ["value": numberJSON(value)]
    fields["min"] = min.map(numberJSON)
    fields["max"] = max.map(numberJSON)
    fields["step"] = step.map(numberJSON)
    fields["unit"] = unit?.json
    if !labels.isEmpty {
      fields["labels"] = .object(
        Dictionary(
          labels.map { (numberKey($0.key), $0.value.json) }
        ) { _, last in last })
    }
    return Self("number", fields)
  }

  private static func isWhole(_ number: Double) -> Bool {
    number.rounded() == number && abs(number) < 9_007_199_254_740_992
  }

  private static func numberJSON(_ number: Double) -> JSONValue {
    isWhole(number) ? .integer(Int(number)) : .number(number)
  }

  private static func numberKey(_ number: Double) -> String {
    isWhole(number) ? String(Int(number)) : "\(number)"
  }

  /// A text field look, not an input: a click sends `activate`, and the row's editing
  /// shows its draft. It shows `value` and, when that is empty, `placeholder` ("Not set"
  /// when nil).
  public static func text(value: String, placeholder: String? = nil) -> Self {
    var fields: [String: JSONValue] = ["value": .string(value)]
    fields["placeholder"] = placeholder?.json
    return Self("text", fields)
  }

  /// Keycap groups, one per chord, each an array of key names; they do nothing on click.
  public static func keys(_ chords: [[String]]) -> Self {
    Self("keys", ["keys": chords.json])
  }

  /// Toggle chips of `options`, those named in `values` on, which send `change` with the
  /// enabled values in order.
  public static func multi(values: [String], options: [PrefsOption]) -> Self {
    Self("multi", ["values": values.json, "options": options.json])
  }

  /// A small button that sends `action` with `act` ("edit" when nil) and the row, labeled
  /// `label` ("Edit…" when nil).
  public static func action(act: String? = nil, label: String? = nil) -> Self {
    var fields: [String: JSONValue] = [:]
    fields["act"] = act?.json
    fields["label"] = label?.json
    return Self("action", fields)
  }

  /// This control drawn in mono (`mono`), as a choice's or a text's.
  public func mono(_ mono: Bool = true) -> Self {
    var copy = self
    copy.fields["mono"] = .bool(mono)
    return copy
  }

  /// This text control showing dots in place of its value (`secret`).
  public func secret(_ secret: Bool = true) -> Self {
    var copy = self
    copy.fields["secret"] = .bool(secret)
    return copy
  }

  /// This multi control as a reorderable list, enabled ones first (`ordered`).
  public func ordered(_ ordered: Bool = true) -> Self {
    var copy = self
    copy.fields["ordered"] = .bool(ordered)
    return copy
  }
}

/// A row of a `prefs` section (`rows`).
public struct PrefsRow: Hashable, PropValue, Sendable {
  let id: String
  let label: String?
  var hint: String?
  var warning: String?
  var disabled: String?
  var changed: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  var defaultLabel: String?
  let control: PrefsControl

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("id", id)
    fields.set("label", label)
    fields.set("hint", hint)
    fields.set("warning", warning)
    fields.set("disabled", disabled)
    fields.set("changed", changed)
    fields.set("defaultLabel", defaultLabel)
    fields.set("control", control)
    return fields.json
  }

  /// A row `id`, which is also the `item` of its events, labeled `label` (the id when
  /// nil), with `control`. An id must not hold `=`: a `select` event whose item holds one
  /// reads as an option (`row=value`, split at the first `=`), as omp splits it.
  public init(_ id: String, label: String? = nil, control: PrefsControl) {
    self.id = id
    self.label = label
    self.control = control
  }

  /// This row with a line `hint` under its label.
  public func hint(_ hint: String) -> Self {
    var copy = self
    copy.hint = hint
    return copy
  }

  /// This row with a warning icon before its label and `warning` under it.
  public func warning(_ warning: String) -> Self {
    var copy = self
    copy.warning = warning
    return copy
  }

  /// This row dimmed, its controls doing nothing, with `reason` under its label and as
  /// its tooltip.
  public func disabled(_ reason: String) -> Self {
    var copy = self
    copy.disabled = reason
    return copy
  }

  /// This row marked changed from its default (`changed`): an accent dot and a Reset
  /// button, which sends `change` with a null value.
  public func changed(_ changed: Bool = true) -> Self {
    var copy = self
    copy.changed = changed
    return copy
  }

  /// This row naming `defaultLabel` as the default in its changed dot's tooltip.
  public func defaultLabel(_ defaultLabel: String) -> Self {
    var copy = self
    copy.defaultLabel = defaultLabel
    return copy
  }
}

/// A section of a `prefs` document (`sections`). A section with no rows is skipped.
public struct PrefsSection: Hashable, PropValue, Sendable {
  let id: String?
  let title: String?
  let page: String?
  let rows: [PrefsRow]

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("id", id)
    fields.set("title", title)
    fields.set("page", page)
    fields.storage["rows"] = rows.json
    return fields.json
  }

  /// A section `id` titled `title` of `page` (which groups search results) holding
  /// `rows`.
  public init(
    id: String? = nil, title: String? = nil, page: String? = nil, rows: [PrefsRow]
  ) {
    self.id = id
    self.title = title
    self.page = page
    self.rows = rows
  }
}

/// The row a `prefs` node is being edited at with the keyboard (`editing`).
public struct PrefsEditing: Hashable, PropValue, Sendable {
  let row: String
  let option: String?
  let draft: String?
  let cursor: Int?

  var json: JSONValue {
    var fields = WorkFields()
    fields.set("row", row)
    fields.set("option", option)
    fields.set("draft", draft)
    fields.set("cursor", cursor)
    return fields.json
  }

  /// Editing `row`: a choice row's menu opens with `option` highlighted (the current
  /// value when nil), a multi row's highlight goes on `option`, and a text row shows
  /// `draft` with a caret at UTF-16 offset `cursor`.
  public init(
    row: String, option: String? = nil, draft: String? = nil, cursor: Int? = nil
  ) {
    self.row = row
    self.option = option
    self.draft = draft
    self.cursor = cursor
  }
}

/// What a user did to a `prefs` row's control, from its `change` event.
public enum PrefsValue: Hashable, Sendable {
  /// A choice's new value.
  case choice(String)
  /// A stepper's new number.
  case number(Double)
  /// A switch's new state.
  case on(Bool)
  /// Reset was pressed: the row goes back to its default.
  case reset
  /// A multi control's enabled values, in order.
  case values([String])

  /// The value `json` holds, or nil for a shape no control sends.
  init?(json: JSONValue) {
    switch json {
    case .bool(let on):
      self = .on(on)
    case .string(let value):
      self = .choice(value)
    case .integer(let number):
      self = .number(Double(number))
    case .number(let number):
      self = .number(number)
    case .null:
      self = .reset
    case .array(let items):
      var values: [String] = []
      for case .string(let value) in items {
        values.append(value)
      }
      guard values.count == items.count else {
        return nil
      }
      self = .values(values)
    case .object:
      return nil
    }
  }
}

/// What a click or a pointer on a `prefs` row selected, from its `select` event.
public enum PrefsSelection: Hashable, Sendable {
  /// The pointer on an option of an open menu, once per option, for a live preview.
  case option(row: String, value: String)
  /// A click on the row off its control.
  case row(String)
}
