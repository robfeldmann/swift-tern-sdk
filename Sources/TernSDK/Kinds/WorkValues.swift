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

  /// An item with id `id` reading `text`, in state `status` (``ChecklistItemStatus/pending``
  /// when none), with `note` as a line under it.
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
