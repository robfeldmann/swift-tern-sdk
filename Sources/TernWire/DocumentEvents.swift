/// The `comment` event: the user commented on a `doc`, either a new comment on a quote of
/// its source (`quote`, and `at`, the UTF-16 offset of the quote's first character in the
/// source the user saw), or the edited `note` of an existing comment (`comment`, its id).
public struct CommentEvent: Equatable, EventPayload, Sendable {
  /// What the comment is on.
  public enum Target: Equatable, Sendable {
    /// A new comment on `quote`, which starts at UTF-16 offset `at` of the source.
    case quote(String, at: Int)
    /// A new note for the existing comment with this id.
    case existing(String)
  }

  /// The surface (`sf`).
  public var surface: String
  /// The `doc` node (`id`).
  public var id: String
  /// What the comment is on: a quote (`quote` and `at`) or a comment's id (`comment`).
  public var target: Target
  /// The comment's note (`note`).
  public var note: String
  /// The event's fields other than the ones above and `ev`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// A comment event on node `id` of `surface`.
  public init(
    surface: String, id: String, target: Target, note: String,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.id = id
    self.target = target
    self.note = note
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.string("sf")
    id = try reader.string("id")
    if let comment = try reader.optionalString("comment") {
      target = .existing(comment)
    } else {
      let quote = try reader.string("quote")
      target = .quote(quote, at: try reader.integer("at"))
    }
    note = try reader.string("note")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("id", id)
    switch target {
    case .quote(let quote, let at):
      writer.set("quote", quote)
      writer.set("at", at)
    case .existing(let comment):
      writer.set("comment", comment)
    }
    writer.set("note", note)
  }
}

/// The `uncomment` event: the user deleted comment `comment` of a `doc`.
public struct UncommentEvent: Equatable, EventPayload, Sendable {
  /// The surface (`sf`).
  public var surface: String
  /// The `doc` node (`id`).
  public var id: String
  /// The deleted comment's id (`comment`).
  public var comment: String
  /// The event's fields other than the ones above and `ev`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// Comment `comment` of node `id` of `surface` was deleted.
  public init(
    surface: String, id: String, comment: String, otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.id = id
    self.comment = comment
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.string("sf")
    id = try reader.string("id")
    comment = try reader.string("comment")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("id", id)
    writer.set("comment", comment)
  }
}

/// The `editing` event: in-place editing of a `doc` started or ended (`on`).
public struct EditingEvent: Equatable, EventPayload, Sendable {
  /// The surface (`sf`).
  public var surface: String
  /// The `doc` node (`id`).
  public var id: String
  /// Whether editing started (`on`) or ended.
  public var on: Bool
  /// The event's fields other than the ones above and `ev`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// Editing of node `id` of `surface` started or ended.
  public init(
    surface: String, id: String, on: Bool, otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.id = id
    self.on = on
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    surface = try reader.string("sf")
    id = try reader.string("id")
    on = try reader.bool("on")
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("sf", surface)
    writer.set("id", id)
    writer.set("on", on)
  }
}

/// The `features` event: the terminal's features changed, such as a setting that drops
/// `tray`. The list replaces the `hello` reply's.
public struct FeaturesEvent: Equatable, EventPayload, Sendable {
  /// The terminal's features now (`features`); an empty list means it has none.
  public var features: [TerminalFeature]
  /// The event's fields other than `ev` and `features`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The terminal now has `features`.
  public init(features: [TerminalFeature], otherFields: [String: JSONValue] = [:]) {
    self.features = features
    self.otherFields = otherFields
  }

  init(_ reader: inout FieldReader) throws(WireError) {
    features = try reader.array("features", "an array of strings") { value in
      JSONValue.readString(value).map(TerminalFeature.init(rawValue:))
    }
    otherFields = reader.others
  }

  func write(_ writer: inout FieldWriter) {
    writer.set("features", .strings(features.map { $0.rawValue }))
  }
}
