// An optional Boolean prop is absent, `true` or `false` on the wire, and absent means the
// program says nothing about it.
// swiftlint:disable discouraged_optional_boolean

/// The props of a `doc` node: a rich Markdown document the user reads and selects, and,
/// in a terminal that supports it, edits in place and comments on.
///
/// A prop of another type than the reference gives it is not an error: it stays in
/// ``otherFields`` as it arrived and reads as absent, so one bad prop never costs the
/// node its others. An element of `comments` that is not a comment (one without an `id`,
/// `quote` or `note` string) is left out of ``comments``, and a `jump` without integer
/// `heading` and `n` is absent. The common props (`role`, `title`, …) are kept in
/// ``otherFields``.
public struct DocProps: JSONRepresentable {
  /// Markdown source in omp's dialect (`text`).
  public var text: String?
  /// Whether a double click enters in-place editing (`edit`).
  public var edit: Bool?
  /// Whether a still, non-empty selection offers a Comment bubble (`comment`).
  public var comment: Bool?
  /// The comments drawn on the document (`comments`).
  public var comments: [DocComment]
  /// The heading to scroll to the top (`jump`).
  public var jump: DocJump?
  /// The props other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The props as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("text", text)
    writer.set("edit", edit)
    writer.set("comment", comment)
    writer.set("comments", collection: comments.map { $0.json })
    writer.set("jump", jump)
    return writer.json
  }

  /// The props of a document that holds `text`.
  public init(
    text: String? = nil, edit: Bool? = nil, comment: Bool? = nil,
    comments: [DocComment] = [], jump: DocJump? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.text = text
    self.edit = edit
    self.comment = comment
    self.comments = comments
    self.jump = jump
    self.otherFields = otherFields
  }

  /// Reads a `doc`'s props.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "p")
    text = reader.tolerant("text", JSONValue.readString)
    edit = reader.tolerant("edit", JSONValue.readBool)
    comment = reader.tolerant("comment", JSONValue.readBool)
    comments =
      reader.tolerant("comments") { value in
        guard case .array(let elements) = value, !elements.isEmpty else {
          return nil
        }
        return elements.compactMap { try? DocComment(json: $0) }
      } ?? []
    jump = reader.tolerant("jump") { try? DocJump(json: $0) }
    otherFields = reader.others
  }
}

/// A comment drawn on a `doc`, anchored to a quote of its source.
public struct DocComment: JSONRepresentable {
  /// The program's comment id (`id`), which the `comment` and `uncomment` events name.
  public var id: String
  /// The commented source text (`quote`).
  public var quote: String
  /// The UTF-16 offset of the quote's first character in the source (`at`); the first
  /// occurrence of the quote where it does not match there, or when absent.
  public var at: Int?
  /// The comment's note (`note`).
  public var note: String
  /// The comment's fields other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The comment as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("id", id)
    writer.set("quote", quote)
    writer.set("at", at)
    writer.set("note", note)
    return writer.json
  }

  /// A comment `id` with `note` on `quote`.
  public init(
    id: String, quote: String, at: Int? = nil, note: String,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.id = id
    self.quote = quote
    self.at = at
    self.note = note
    self.otherFields = otherFields
  }

  /// Reads a comment; one without an `id`, `quote` or `note` string is an error. An `at`
  /// that is not an integer stays in ``otherFields`` and reads as absent.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "comment")
    id = try reader.string("id")
    quote = try reader.string("quote")
    at = reader.tolerant("at", JSONValue.readInteger)
    note = try reader.string("note")
    otherFields = reader.others
  }
}

/// A scroll a `doc` asks for: heading number `heading` to the top, again for each new `n`.
public struct DocJump: JSONRepresentable {
  /// The heading's number: 0-based, in document order, every level counted (`heading`).
  public var heading: Int
  /// The request's counter (`n`): each new one scrolls again.
  public var n: Int
  /// The jump's fields other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The jump as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("heading", heading)
    writer.set("n", n)
    return writer.json
  }

  /// A jump to heading `heading`, request `n`.
  public init(heading: Int, n: Int, otherFields: [String: JSONValue] = [:]) {
    self.heading = heading
    self.n = n
    self.otherFields = otherFields
  }

  /// Reads a jump; one without an integer `heading` and `n` is an error.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "jump")
    heading = try reader.integer("heading")
    n = try reader.integer("n")
    otherFields = reader.others
  }
}

extension Node {
  /// The props of a `doc` node, or nil for a node of another kind.
  public var docProps: DocProps? {
    kind == .doc ? try? DocProps(json: .object(props)) : nil
  }
}

// swiftlint:enable discouraged_optional_boolean
