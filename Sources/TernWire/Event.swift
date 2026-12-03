// An optional Boolean field is absent, `true` or `false` on the wire, and absent means
// the event's source has no such state.
// swiftlint:disable discouraged_optional_boolean

/// An event (`e`), every message a terminal sends a program but a reply:
/// `{"ev": name, …}`.
///
/// An event about one surface carries its id as `sf`.
///
/// An event whose `ev` this package knows but whose fields do not fit it (a field of the
/// wrong type, or a required one missing) is not lost: it is ``other(_:)``, holding the
/// object as it arrived, as an event with an unknown `ev` is. The TypeScript SDK keeps an
/// event raw when a field it needs is missing, and the Rust SDK when a field has the
/// wrong type. `sf` is required on every event about a surface but `resize` and
/// `visible`.
public enum Event: JSONRepresentable {
  /// `ack`: the highest frame applied and drawn.
  case ack(AckEvent)
  /// `action`: a named pointer action on a node, such as a button's click.
  case action(ActionEvent)
  /// `activate`: an item was activated, such as a list item's double click.
  case activate(ItemEvent)
  /// `change`: a control took a new value.
  case change(ChangeEvent)
  /// `checkout`: the window shows the pane's checkout itself, or no longer does.
  case checkout(CheckoutEvent)
  /// `comment`: a comment on a `doc`, new or edited.
  case comment(CommentEvent)
  /// `edit`: native editing of a field's text (program feature `edit`).
  case edit(EditEvent)
  /// `editing`: in-place editing of a `doc` started or ended.
  case editing(EditingEvent)
  /// `error`: something the program sent was rejected.
  case error(ErrorEvent)
  /// `features`: the terminal's features changed.
  case features(FeaturesEvent)
  /// `focus`: a click asked for the keys in a node.
  case focus(NodeEvent)
  /// `gone`: the terminal dropped these nodes or surfaces.
  case gone(GoneEvent)
  /// `motion`: Reduce Motion was toggled.
  case motion(MotionEvent)
  /// An event this package does not read, kept as it arrived, `ev` included: one whose
  /// `ev` it does not know, or a known one whose fields do not fit it.
  case other([String: JSONValue])
  /// `resize`: the pane's live surface was first drawn, or its width or cell size
  /// changed.
  case resize(ResizeEvent)
  /// `select`: an item was selected, such as a list item's click.
  case select(ItemEvent)
  /// `send`: submit text through a composer (program feature `send`).
  case send(SendEvent)
  /// `theme`: the appearance switched.
  case theme(ThemeEvent)
  /// `toggle`: a node was folded or unfolded, or a menu opened or closed.
  case toggle(ToggleEvent)
  /// `uncomment`: a comment on a `doc` was deleted.
  case uncomment(UncommentEvent)
  /// `undo`: undo the last change to a field (program feature `undo`).
  case undo(NodeEvent)
  /// `visible`: the pane was hidden or shown again.
  case visible(VisibleEvent)

  /// The event as JSON.
  public var json: JSONValue {
    let (name, payload): (String, any EventPayload)
    switch self {
    case .ack(let event): (name, payload) = ("ack", event)
    case .action(let event): (name, payload) = ("action", event)
    case .activate(let event): (name, payload) = ("activate", event)
    case .change(let event): (name, payload) = ("change", event)
    case .checkout(let event): (name, payload) = ("checkout", event)
    case .comment(let event): (name, payload) = ("comment", event)
    case .edit(let event): (name, payload) = ("edit", event)
    case .editing(let event): (name, payload) = ("editing", event)
    case .error(let event): (name, payload) = ("error", event)
    case .features(let event): (name, payload) = ("features", event)
    case .focus(let event): (name, payload) = ("focus", event)
    case .gone(let event): (name, payload) = ("gone", event)
    case .motion(let event): (name, payload) = ("motion", event)
    case .other(let fields): return .object(fields)
    case .resize(let event): (name, payload) = ("resize", event)
    case .select(let event): (name, payload) = ("select", event)
    case .send(let event): (name, payload) = ("send", event)
    case .theme(let event): (name, payload) = ("theme", event)
    case .toggle(let event): (name, payload) = ("toggle", event)
    case .uncomment(let event): (name, payload) = ("uncomment", event)
    case .undo(let event): (name, payload) = ("undo", event)
    case .visible(let event): (name, payload) = ("visible", event)
    }
    var writer = FieldWriter(others: payload.otherFields)
    writer.set("ev", name)
    payload.write(&writer)
    return writer.json
  }

  /// Reads an event from its object by its `ev`. An unknown or absent `ev` is
  /// ``other(_:)``, and so is a known one whose fields do not fit that event, the object
  /// kept whole; a body that is not an object is an error.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "body")
    let all = reader.others
    guard case .string(let name)? = all["ev"] else {
      self = .other(all)
      return
    }
    _ = reader.optionalValue("ev")
    do {
      self = try Self.typed(name, &reader) ?? .other(all)
    } catch {
      self = .other(all)
    }
  }

  /// The event named `name` read from its fields, `ev` already taken, or nil for a name
  /// this package does not know; throws when the fields do not fit that event.
  private static func typed(_ name: String, _ reader: inout FieldReader)
    throws(WireError) -> Self?
  {
    switch name {
    case "ack": .ack(try AckEvent(&reader))
    case "action": .action(try ActionEvent(&reader))
    case "activate": .activate(try ItemEvent(&reader))
    case "change": .change(try ChangeEvent(&reader))
    case "checkout": .checkout(try CheckoutEvent(&reader))
    case "comment": .comment(try CommentEvent(&reader))
    case "edit": .edit(try EditEvent(&reader))
    case "editing": .editing(try EditingEvent(&reader))
    case "error": .error(try ErrorEvent(&reader))
    case "features": .features(try FeaturesEvent(&reader))
    case "focus": .focus(try NodeEvent(&reader))
    case "gone": .gone(try GoneEvent(&reader))
    case "motion": .motion(try MotionEvent(&reader))
    case "resize": .resize(try ResizeEvent(&reader))
    case "select": .select(try ItemEvent(&reader))
    case "send": .send(try SendEvent(&reader))
    case "theme": .theme(try ThemeEvent(&reader))
    case "toggle": .toggle(try ToggleEvent(&reader))
    case "uncomment": .uncomment(try UncommentEvent(&reader))
    case "undo": .undo(try NodeEvent(&reader))
    case "visible": .visible(try VisibleEvent(&reader))
    default: nil
    }
  }
}

/// What an event holds besides its name, read and written by the ``Event`` that names it.
protocol EventPayload: Sendable {
  /// The event's fields this payload does not read, kept as they arrived.
  var otherFields: [String: JSONValue] { get }

  /// Reads the payload from an event's fields, `ev` already taken.
  init(_ reader: inout FieldReader) throws(WireError)

  /// Writes the payload's fields.
  func write(_ writer: inout FieldWriter)
}

/// The `ack` event: frame `s` of surface `sf` is applied and drawn, returning a credit
/// for every frame up to it.
public struct AckEvent: Equatable, EventPayload, Sendable {
  /// The surface (`sf`).
  public var surface: String
  /// The highest frame drawn (`s`).
  public var sequence: Int
  /// The event's fields other than `ev`, `sf` and `s`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// Frame `sequence` of `surface` was drawn.
  public init(surface: String, sequence: Int, otherFields: [String: JSONValue] = [:]) {
    self.surface = surface
    self.sequence = sequence
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.string("sf")
    sequence = try reader.integer("s")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("s", sequence)
  }
}

/// The `resize` event: the pane's width in columns, its cell size, and whether it is
/// visible.
///
/// A `cell` that is not a size this package reads stays in ``otherFields`` as it arrived
/// and reads as absent, so it never costs the rest of the event.
public struct ResizeEvent: Equatable, EventPayload, Sendable {
  /// The pane's live surface (`sf`). The reference gives every event about a surface its
  /// id, but omp's wire types, the Rust SDK and the TypeScript SDK read this event
  /// without it, so a terminal may leave it out: nil then.
  public var surface: String?
  /// The pane's width in columns (`cols`).
  public var columns: Int
  /// The pane's cell size in pixels (`cell`).
  public var cell: CellSize?
  /// Whether the pane is visible (`visible`).
  public var visible: Bool?
  /// The event's fields other than the ones above and `ev`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The pane of `surface` is `columns` wide.
  public init(
    surface: String? = nil, columns: Int, cell: CellSize? = nil, visible: Bool? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.columns = columns
    self.cell = cell
    self.visible = visible
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.optionalString("sf")
    columns = try reader.integer("cols")
    cell = reader.tolerant("cell") { try? CellSize(json: $0) }
    visible = try reader.optionalBool("visible")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("cols", columns)
    writer.set("cell", cell)
    writer.set("visible", visible)
  }
}

/// The `theme` event: the terminal's appearance switched.
public struct ThemeEvent: Equatable, EventPayload, Sendable {
  /// Whether the terminal now shows its dark appearance (`dark`).
  public var dark: Bool
  /// The event's fields other than `ev` and `dark`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The appearance is now dark or light.
  public init(dark: Bool, otherFields: [String: JSONValue] = [:]) {
    self.dark = dark
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    dark = try reader.bool("dark")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("dark", dark)
  }
}

/// The `motion` event: Reduce Motion was toggled.
public struct MotionEvent: Equatable, EventPayload, Sendable {
  /// Whether Reduce Motion is now on (`reduce`).
  public var reduce: Bool
  /// The event's fields other than `ev` and `reduce`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// Reduce Motion is now on or off.
  public init(reduce: Bool, otherFields: [String: JSONValue] = [:]) {
    self.reduce = reduce
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    reduce = try reader.bool("reduce")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("reduce", reduce)
  }
}

/// The `visible` event: the pane was hidden (another tab) or shown again.
public struct VisibleEvent: Equatable, EventPayload, Sendable {
  /// The pane's live surface (`sf`). The reference gives every event about a surface its
  /// id, but omp's wire types, the Rust SDK and the TypeScript SDK read this event
  /// without it, so a terminal may leave it out: nil then.
  public var surface: String?
  /// Whether the pane is now visible (`visible`).
  public var visible: Bool
  /// The event's fields other than `ev`, `sf` and `visible`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The pane of `surface` was hidden or shown.
  public init(
    surface: String? = nil, visible: Bool, otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.visible = visible
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.optionalString("sf")
    visible = try reader.bool("visible")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("visible", visible)
  }
}

/// The `toggle` event: a collapsible node was folded or unfolded (`collapsed`), or a
/// menu, select or trace step opened or closed (`open`).
public struct ToggleEvent: Equatable, EventPayload, Sendable {
  /// The surface (`sf`).
  public var surface: String
  /// The node (`id`).
  public var id: String
  /// Whether the node is now folded (`collapsed`).
  public var collapsed: Bool?
  /// Whether the menu or step is now open (`open`), in place of `collapsed`.
  public var open: Bool?
  /// The node's `key` prop, or a tree's item (`key`).
  public var key: String?
  /// The menu or trace line toggled (`item`).
  public var item: String?
  /// The event's fields other than the ones above and `ev`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// Node `id` of `surface` was toggled.
  public init(
    surface: String, id: String, collapsed: Bool? = nil, open: Bool? = nil,
    key: String? = nil, item: String? = nil, otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.id = id
    self.collapsed = collapsed
    self.open = open
    self.key = key
    self.item = item
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.string("sf")
    id = try reader.string("id")
    collapsed = try reader.optionalBool("collapsed")
    open = try reader.optionalBool("open")
    key = try reader.optionalString("key")
    item = try reader.optionalString("item")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("id", id)
    writer.set("collapsed", collapsed)
    writer.set("open", open)
    writer.set("key", key)
    writer.set("item", item)
  }
}

/// The `select` or `activate` event: an item of node `id` was picked (a click) or
/// activated (a double click).
public struct ItemEvent: Equatable, EventPayload, Sendable {
  /// The surface (`sf`).
  public var surface: String
  /// The node the item belongs to (`id`), such as a list or a table.
  public var id: String
  /// The item (`item`): an id, or a stack frame's index.
  public var item: JSONValue
  /// The enclosing `el` form's named controls (`values`); empty outside a form.
  public var values: [String: JSONValue]
  /// The event's fields other than the ones above and `ev`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// Item `item` of node `id` of `surface`.
  public init(
    surface: String, id: String, item: JSONValue, values: [String: JSONValue] = [:],
    otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.id = id
    self.item = item
    self.values = values
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.string("sf")
    id = try reader.string("id")
    guard let item = reader.optionalValue("item") else {
      throw WireError.malformed(field: "item", expected: "a value")
    }
    self.item = item
    values = try reader.fields("values")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("id", id)
    writer.set("item", item)
    writer.set("values", fields: values)
  }
}

/// The `action` event: a named pointer action on node `id`, such as a button's click.
public struct ActionEvent: Equatable, EventPayload, Sendable {
  /// The surface (`sf`).
  public var surface: String
  /// The node (`id`).
  public var id: String
  /// The action's name (`act`).
  public var act: String
  /// The action's data (`value`), such as a sort's column and direction.
  public var value: JSONValue?
  /// The row or menu the action ran on (`item`).
  public var item: String?
  /// The modifiers held (`mods`): `shift`, `ctrl`, `alt`, `meta`.
  public var modifiers: [String]
  /// A check or radio menu row's new state (`checked`).
  public var checked: Bool?
  /// The enclosing `el` form's named controls (`values`); empty outside a form.
  public var values: [String: JSONValue]
  /// The event's fields other than the ones above and `ev`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// Action `act` on node `id` of `surface`.
  public init(
    surface: String, id: String, act: String, value: JSONValue? = nil,
    item: String? = nil,
    modifiers: [String] = [], checked: Bool? = nil, values: [String: JSONValue] = [:],
    otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.id = id
    self.act = act
    self.value = value
    self.item = item
    self.modifiers = modifiers
    self.checked = checked
    self.values = values
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.string("sf")
    id = try reader.string("id")
    act = try reader.string("act")
    value = reader.optionalValue("value")
    item = try reader.optionalString("item")
    modifiers = try reader.collection("mods", "an array of strings", JSONValue.readString)
    checked = try reader.optionalBool("checked")
    values = try reader.fields("values")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("id", id)
    writer.set("act", act)
    writer.set("value", value)
    writer.set("item", item)
    writer.set("mods", collection: modifiers.map(JSONValue.string))
    writer.set("checked", checked)
    writer.set("values", fields: values)
  }
}

/// The `change` event: an `el` checkbox or radio flipped, a `prefs` row changed, an
/// `image` annotated (its `value` is the new ``EncodedPicture``), a `doc` edited in place
/// (its full new source is `text`), or a control kind took a new value.
public struct ChangeEvent: Equatable, EventPayload, Sendable {
  /// The surface (`sf`).
  public var surface: String
  /// The node (`id`).
  public var id: String
  /// The new value (`value`); `null` where the control has none.
  public var value: JSONValue?
  /// Whether the checkbox or radio is now checked (`checked`).
  public var checked: Bool?
  /// The control's form name (`name`).
  public var name: String?
  /// The enclosing `el` form's named controls (`values`); empty outside a form.
  public var values: [String: JSONValue]
  /// The `prefs` row or question changed (`item`).
  public var item: String?
  /// A message reaction's new state (`on`).
  public var on: Bool?
  /// A `doc`'s full new Markdown source after the user edited it in place (`text`).
  public var text: String?
  /// The event's fields other than the ones above and `ev`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The annotated picture an `image` node's `change` carries as its `value`, when `value`
  /// is one: sent when the user finishes annotating an image whose `actions.click` is
  /// `annotate`, and only when the program's `hello` lists `annotate`.
  public var picture: EncodedPicture? {
    value.flatMap { try? EncodedPicture(json: $0) }
  }

  /// Node `id` of `surface` changed.
  public init(
    surface: String, id: String, value: JSONValue? = nil, checked: Bool? = nil,
    name: String? = nil, values: [String: JSONValue] = [:], item: String? = nil,
    on: Bool? = nil, text: String? = nil, otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.id = id
    self.value = value
    self.checked = checked
    self.name = name
    self.values = values
    self.item = item
    self.on = on
    self.text = text
    self.otherFields = otherFields
  }

  /// Image node `id` of `surface` was annotated into `picture`.
  public init(
    surface: String, id: String, picture: EncodedPicture,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.init(surface: surface, id: id, value: picture.json, otherFields: otherFields)
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.string("sf")
    id = try reader.string("id")
    value = reader.optionalValue("value")
    checked = try reader.optionalBool("checked")
    name = try reader.optionalString("name")
    values = try reader.fields("values")
    item = try reader.optionalString("item")
    on = try reader.optionalBool("on")
    text = try reader.optionalString("text")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("id", id)
    writer.set("value", value)
    writer.set("checked", checked)
    writer.set("name", name)
    writer.set("values", fields: values)
    writer.set("item", item)
    writer.set("on", on)
    writer.set("text", text)
  }
}

/// The `checkout` event: the window reads and shows the pane's checkout (branch, changes
/// and pull request) itself, or stopped doing so. While `shown` is true the program shows
/// none of it and reads none of it itself.
public struct CheckoutEvent: Equatable, EventPayload, Sendable {
  /// The pane's live surface (`sf`), when the event names one.
  public var surface: String?
  /// Whether the window now shows the checkout (`shown`).
  public var shown: Bool
  /// The event's fields other than `ev`, `sf` and `shown`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The window shows the checkout of the pane of `surface`, or no longer does.
  public init(
    surface: String? = nil, shown: Bool, otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.shown = shown
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.optionalString("sf")
    shown = try reader.bool("shown")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("shown", shown)
  }
}

/// The `focus` or `undo` event about node `id`: a click asked for the keys in it, or the
/// program should undo the last change to its text.
public struct NodeEvent: Equatable, EventPayload, Sendable {
  /// The surface (`sf`).
  public var surface: String
  /// The node (`id`).
  public var id: String
  /// The event's fields other than `ev`, `sf` and `id`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// About node `id` of `surface`.
  public init(surface: String, id: String, otherFields: [String: JSONValue] = [:]) {
    self.surface = surface
    self.id = id
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.string("sf")
    id = try reader.string("id")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("id", id)
  }
}

/// The `edit` event: replace UTF-16 `[from, to)` of field `id`'s text with `text` as one
/// undo step, then put the caret at `cursor`.
public struct EditEvent: Equatable, EventPayload, Sendable {
  /// The surface (`sf`).
  public var surface: String
  /// The `editor` or `input` (`id`).
  public var id: String
  /// Where the replaced range starts, in UTF-16 code units (`from`).
  public var from: Int
  /// Where the replaced range ends, in UTF-16 code units (`to`).
  public var to: Int
  /// The replacement (`text`).
  public var text: String
  /// Where the caret goes after, in UTF-16 code units (`cursor`).
  public var cursor: Int
  /// The length of the text the terminal saw, in UTF-16 code units (`len`); a program
  /// whose text has another length ignores the event.
  public var length: Int
  /// The event's fields other than the ones above and `ev`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// An edit of field `id` of `surface`.
  public init(
    surface: String, id: String, from: Int, to: Int, text: String, cursor: Int,
    length: Int,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.id = id
    self.from = from
    self.to = to
    self.text = text
    self.cursor = cursor
    self.length = length
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.string("sf")
    id = try reader.string("id")
    from = try reader.integer("from")
    to = try reader.integer("to")
    text = try reader.string("text")
    cursor = try reader.integer("cursor")
    length = try reader.integer("len")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("id", id)
    writer.set("from", from)
    writer.set("to", to)
    writer.set("text", text)
    writer.set("cursor", cursor)
    writer.set("len", length)
  }
}

/// The `send` event: submit `text` through composer `id`'s normal submission path.
public struct SendEvent: Equatable, EventPayload, Sendable {
  /// The surface (`sf`).
  public var surface: String
  /// The composer (`id`).
  public var id: String
  /// The text to submit (`text`).
  public var text: String
  /// The event's fields other than `ev`, `sf`, `id` and `text`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// Submit `text` through composer `id` of `surface`.
  public init(
    surface: String, id: String, text: String, otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.id = id
    self.text = text
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.string("sf")
    id = try reader.string("id")
    text = try reader.string("text")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("id", id)
    writer.set("text", text)
  }
}

/// The `error` event: an operation of frame `s` (`op` its index), a message or a chunked
/// sequence was rejected; or a stylesheet's parse errors (`sheet`), or an `el` with an
/// unknown tag (`id`).
public struct ErrorEvent: Equatable, EventPayload, Sendable {
  /// The surface the rejected message named (`sf`).
  public var surface: String?
  /// The frame (`s`).
  public var sequence: Int?
  /// The 0-based index of the rejected operation in its frame (`op`).
  public var operation: Int?
  /// The stylesheet with parse errors (`sheet`).
  public var sheet: String?
  /// The `el` node with an unknown tag (`id`).
  public var id: String?
  /// What was wrong (`msg`).
  public var message: String
  /// The event's fields other than the ones above and `ev`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// An error saying `message`.
  public init(
    surface: String? = nil, sequence: Int? = nil, operation: Int? = nil,
    sheet: String? = nil, id: String? = nil, message: String,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.sequence = sequence
    self.operation = operation
    self.sheet = sheet
    self.id = id
    self.message = message
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.optionalString("sf")
    sequence = try reader.optionalInteger("s")
    operation = try reader.optionalInteger("op")
    sheet = try reader.optionalString("sheet")
    id = try reader.optionalString("id")
    message = try reader.string("msg")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("s", sequence)
    writer.set("op", operation)
    writer.set("sheet", sheet)
    writer.set("id", id)
    writer.set("msg", message)
  }
}

/// The `gone` event: the terminal dropped these nodes under its retention budget, dropped
/// a surface whose anchor left (its own id), or an `adopt` found nothing.
public struct GoneEvent: Equatable, EventPayload, Sendable {
  /// The surface (`sf`); absent when answering an `adopt`.
  public var surface: String?
  /// The node or surface ids dropped (`ids`).
  public var ids: [String]
  /// The event's fields other than `ev`, `sf` and `ids`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// `ids` are gone.
  public init(
    surface: String? = nil, ids: [String], otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.ids = ids
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.optionalString("sf")
    ids = try reader.array("ids", "an array of strings", JSONValue.readString)
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("ids", .strings(ids))
  }
}

// swiftlint:enable discouraged_optional_boolean
