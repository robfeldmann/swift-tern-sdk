// An optional Boolean prop is absent, `true` or `false` on the wire, and absent means the
// program says nothing about it.
// swiftlint:disable discouraged_optional_boolean

/// The props of a `picker` node that omp 19.4.1 added or gave a typed reading, with every
/// other prop kept in ``otherFields``: where the search sits, which way a bar search's
/// list reads, the `completion` a bar draws dim after the query, where the preview goes,
/// which region the keys drive and the chip ``strip``.
///
/// A prop of another type than omp's `tsp.ts` (19.4.1) gives it, or a name it does not
/// list, is not an error: it stays in ``otherFields`` as it arrived and reads as absent,
/// as the terminal ignores a value it does not understand.
public struct PickerProps: JSONRepresentable {
  /// Where the search sits (`search`).
  public var search: PickerSearchPlacement?
  /// Which way the list reads from a `bar` search (`flow`).
  public var flow: PickerFlow?
  /// What accepting the `selected` item adds after `query` as typed (`completion`): a
  /// `bar` search draws it dim after the query.
  public var completion: String?
  /// Where the preview goes (`preview`).
  public var preview: PickerPreviewPlacement?
  /// Which region owns the keyboard (`focus`).
  public var focus: PickerFocus?
  /// The chip strip docked above the action bar (`strip`).
  public var strip: PickerStripProps?
  /// The props other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The props as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("search", search?.rawValue)
    writer.set("flow", flow?.rawValue)
    writer.set("completion", completion)
    writer.set("preview", preview?.rawValue)
    writer.set("focus", focus?.rawValue)
    writer.set("strip", strip)
    return writer.json
  }

  /// The props of a picker with the shapes given.
  public init(
    search: PickerSearchPlacement? = nil, flow: PickerFlow? = nil,
    completion: String? = nil, preview: PickerPreviewPlacement? = nil,
    focus: PickerFocus? = nil, strip: PickerStripProps? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.search = search
    self.flow = flow
    self.completion = completion
    self.preview = preview
    self.focus = focus
    self.strip = strip
    self.otherFields = otherFields
  }

  /// Reads a `picker`'s props.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "p")
    search = reader.tolerant("search") { value in
      JSONValue.readString(value).flatMap(PickerSearchPlacement.init(rawValue:))
    }
    flow = reader.tolerant("flow") { value in
      JSONValue.readString(value).flatMap(PickerFlow.init(rawValue:))
    }
    completion = reader.tolerant("completion", JSONValue.readString)
    preview = reader.tolerant("preview") { value in
      JSONValue.readString(value).flatMap(PickerPreviewPlacement.init(rawValue:))
    }
    focus = reader.tolerant("focus") { value in
      JSONValue.readString(value).flatMap(PickerFocus.init(rawValue:))
    }
    strip = reader.tolerant("strip") { try? PickerStripProps(json: $0) }
    otherFields = reader.others
  }
}

/// Where a picker's search sits (`search`).
public enum PickerSearchPlacement: String, Sendable {
  /// A pill beside the list with the scopes as round buttons after it.
  case bar
  /// In the sheet's head (the default).
  case head
  /// Inline in the list's head.
  case list
  /// Nowhere: the query lives in the composer.
  case none
}

/// Which way a `bar` search's list reads (`flow`).
public enum PickerFlow: String, Sendable {
  /// The first item at the top, as every list reads (the default).
  case down
  /// The first item the bottom row, by the bar, the entries going up from it, groups and
  /// their items last first, and the sheet always rising from its anchor. The program's
  /// up key then walks away from the bar, its down key back toward it.
  case up
}

/// Where a picker's preview children go (`preview`).
public enum PickerPreviewPlacement: String, Sendable {
  /// A glass card of their own beside an anchored `md` sheet, on the side with more free
  /// room; without an `anchor` it behaves as ``side``.
  case aside
  /// Below the list.
  case below
  /// Nowhere.
  case none
  /// Beside the list.
  case side
}

/// Which region of a picker owns the keyboard (`focus`), where the terminal draws the
/// focus ring.
public enum PickerFocus: String, Sendable {
  /// The list (the default), where the caret shows.
  case list
  /// The preview pane.
  case preview
  /// The scope column or a bar's round buttons.
  case scopes
  /// The chip ``PickerProps/strip``: its `selected` chip is ringed.
  case strip
  /// The tabs over the list.
  case tabs
}

/// A picker's chip strip (`strip`), docked above the action bar: the model hub's role
/// assignment. A click on a chip sends `action {act: "strip", value: <chip id>}`.
public struct PickerStripProps: JSONRepresentable {
  /// The text before the chips (`label`).
  public var label: String?
  /// The chips (`items`), in order. An element that is not a chip is left out.
  public var items: [PickerStripItemProps]
  /// The id of the chip the program's keys are on (`selected`), outlined.
  public var selected: String?
  /// The fields other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The strip as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("label", label)
    writer.set("items", collection: items.map { $0.json })
    writer.set("selected", selected)
    return writer.json
  }

  /// A strip of `items`.
  public init(
    label: String? = nil, items: [PickerStripItemProps] = [], selected: String? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.label = label
    self.items = items
    self.selected = selected
    self.otherFields = otherFields
  }

  /// Reads a strip.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "strip")
    label = reader.tolerant("label", JSONValue.readString)
    items =
      reader.tolerant("items") { value in
        guard case .array(let elements) = value, !elements.isEmpty else {
          return nil
        }
        return elements.compactMap { try? PickerStripItemProps(json: $0) }
      } ?? []
    selected = reader.tolerant("selected", JSONValue.readString)
    otherFields = reader.others
  }
}

/// A chip of a picker's ``PickerStripProps``.
public struct PickerStripItemProps: JSONRepresentable {
  /// The chip's id (`id`), which a click sends as the `action`'s `value`.
  public var id: String
  /// The chip's text (`label`), when it is a plain string.
  public var label: String?
  /// Whether the chip is checked (`on`).
  public var on: Bool?
  /// The tone or color token of the dot before the text (`dot`).
  public var dot: String?
  /// The fields other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The chip as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("id", id)
    writer.set("label", label)
    writer.set("on", on)
    writer.set("dot", dot)
    return writer.json
  }

  /// A chip `id`.
  public init(
    id: String, label: String? = nil, on: Bool? = nil, dot: String? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.id = id
    self.label = label
    self.on = on
    self.dot = dot
    self.otherFields = otherFields
  }

  /// Reads a chip; one without an `id` string is an error.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "chip")
    id = try reader.string("id")
    label = reader.tolerant("label", JSONValue.readString)
    on = reader.tolerant("on", JSONValue.readBool)
    dot = reader.tolerant("dot", JSONValue.readString)
    otherFields = reader.others
  }
}

/// The part of a picker's row (an item, `items[]`) that draws its avatar: the `mark`
/// and the `icon`, with every other field kept in ``otherFields``.
///
/// The avatar is the mark's `blob` picture when there is one, else the `icon` when the
/// terminal has it (`provider:<id>` names a model provider's logo by its id), else two
/// initials of the mark's `text` on a gradient picked by its `seed`.
public struct PickerItemProps: JSONRepresentable {
  /// The row's id (`id`), which events send as `item`.
  public var id: String
  /// A named icon (`icon`).
  public var icon: String?
  /// The avatar (`mark`).
  public var mark: PickerMarkProps?
  /// The fields other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The row as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("id", id)
    writer.set("icon", icon)
    writer.set("mark", mark)
    return writer.json
  }

  /// A row `id`.
  public init(
    id: String, icon: String? = nil, mark: PickerMarkProps? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.id = id
    self.icon = icon
    self.mark = mark
    self.otherFields = otherFields
  }

  /// Reads a row; one without an `id` string is an error. A `mark` that is not one is
  /// kept in ``otherFields``.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "item")
    id = try reader.string("id")
    icon = reader.tolerant("icon", JSONValue.readString)
    mark = reader.tolerant("mark") { try? PickerMarkProps(json: $0) }
    otherFields = reader.others
  }
}

/// A picker avatar (`mark`), of an item or a scope.
public struct PickerMarkProps: JSONRepresentable {
  /// The text the initials come from (`text`).
  public var text: String
  /// What the gradient's hue comes from (`seed`); the text when absent.
  public var seed: String?
  /// An icon name (`icon`); `provider:<id>` names a model provider's logo.
  public var icon: String?
  /// The content address of a square picture (`blob`), drawn in place of the icon and
  /// the initials.
  public var blob: String?
  /// The fields other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The mark as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("text", text)
    writer.set("seed", seed)
    writer.set("icon", icon)
    writer.set("blob", blob)
    return writer.json
  }

  /// A mark of `text`.
  public init(
    text: String, seed: String? = nil, icon: String? = nil, blob: String? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.text = text
    self.seed = seed
    self.icon = icon
    self.blob = blob
    self.otherFields = otherFields
  }

  /// Reads a mark; one without a `text` string is an error.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "mark")
    text = try reader.string("text")
    seed = reader.tolerant("seed", JSONValue.readString)
    icon = reader.tolerant("icon", JSONValue.readString)
    blob = reader.tolerant("blob", JSONValue.readString)
    otherFields = reader.others
  }
}

extension Node {
  /// The shaped props of a `picker` node, or nil for a node of another kind.
  public var pickerProps: PickerProps? {
    kind == "picker" ? try? PickerProps(json: .object(props)) : nil
  }
}

// swiftlint:enable discouraged_optional_boolean
