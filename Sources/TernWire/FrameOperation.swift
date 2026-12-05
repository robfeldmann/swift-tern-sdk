/// A frame (`f`): an atomic batch of operations on one surface's document,
/// `{"sf": surface, "s": seq, "ops": [op…]}`.
///
/// An operation that cannot be read stays in ``operations`` as
/// ``FrameOperation/other(_:)``, so the rest of the frame still applies.
public struct Frame: JSONRepresentable {
  /// The surface the frame changes (`sf`).
  public var surface: String
  /// The frame's sequence number (`s`), which the terminal echoes in `ack` and `error`.
  public var sequence: Int
  /// The operations (`ops`), applied in order.
  public var operations: [FrameOperation]
  /// The frame's fields other than `sf`, `s` and `ops`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The frame as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("sf", surface)
    writer.set("s", sequence)
    writer.set("ops", .array(operations.map { $0.json }))
    return writer.json
  }

  /// A frame of `operations` for `surface`.
  public init(
    surface: String, sequence: Int, operations: [FrameOperation],
    otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.sequence = sequence
    self.operations = operations
    self.otherFields = otherFields
  }

  /// Reads a frame; it fails only when `sf`, `s` or `ops` is not one, never for one
  /// operation.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "body")
    surface = try reader.string("sf")
    sequence = try reader.integer("s")
    operations = try reader.array("ops", "an array") { value in
      FrameOperation(json: value)
    }
    otherFields = reader.others
  }
}

/// One operation of a frame, a JSON array that its name leads: `["set", id, props]`.
public enum FrameOperation: JSONRepresentable {
  /// `["add", id, parent, before|null, node]`: insert `node`, a whole subtree, under
  /// `parent`, before the sibling `before` or last when it is nil.
  case add(id: String, parent: String, before: String?, node: Node)
  /// `["del", id]`: remove a subtree.
  case delete(id: String)
  /// `["focus", id|null]`: the `editor` or `input` that owns the caret and IME, or none.
  case focus(id: String?)
  /// `["move", id, parent, before|null]`: reparent or reorder a subtree.
  case move(id: String, parent: String, before: String?)
  /// An operation this package cannot read, kept as it arrived: an unknown name, or a
  /// known one whose arguments are not its shape. ``problem`` says which.
  case other(JSONValue)
  /// `["resume"]`: take the pane again after a `suspend`.
  case resume
  /// `["reveal", id, "start"|"end"|"nearest"]`: scroll a node into view.
  case reveal(id: String, position: RevealPosition)
  /// `["scroll", id, by]`: move the nearest scroll container at or above a node
  /// (feature `scroll`).
  case scroll(id: String, by: ScrollAmount)
  /// `["set", id, props]`: merge props shallowly; a `null` value deletes a prop.
  case set(id: String, props: [String: JSONValue])
  /// `["settle", id]`: a hint that the subtree is unlikely to change soon.
  case settle(id: String)
  /// `["splice", id, at, del, string]`: replace `delete` UTF-16 code units at `at` in a
  /// text kind's primary text with `text`.
  case splice(id: String, at: Int, delete: Int, text: String)
  /// `["suspend"]`: hand the pane back to the grid.
  case suspend
  /// `["text", id, "append"|"replace", string]`: update a text kind's primary text.
  case text(id: String, mode: TextMode, text: String)

  /// Why this operation is ``other(_:)``: its unknown name, or the argument that is not
  /// its shape; nil for an operation this package reads.
  public var problem: WireError? {
    guard case .other(let json) = self else {
      return nil
    }
    do {
      _ = try Self.read(json)
      return nil
    } catch {
      return error
    }
  }

  /// The operation as JSON.
  public var json: JSONValue {
    switch self {
    case .add(let id, let parent, let before, let node):
      [
        "add", .string(id), .string(parent), before.map(JSONValue.string) ?? .null,
        node.json,
      ]
    case .delete(let id):
      ["del", .string(id)]
    case .focus(let id):
      ["focus", id.map(JSONValue.string) ?? .null]
    case .move(let id, let parent, let before):
      ["move", .string(id), .string(parent), before.map(JSONValue.string) ?? .null]
    case .other(let json):
      json
    case .resume:
      ["resume"]
    case .reveal(let id, let position):
      ["reveal", .string(id), .string(position.rawValue)]
    case .scroll(let id, let amount):
      ["scroll", .string(id), .string(amount.rawValue)]
    case .set(let id, let props):
      ["set", .string(id), .object(props)]
    case .settle(let id):
      ["settle", .string(id)]
    case .splice(let id, let at, let delete, let text):
      ["splice", .string(id), .integer(at), .integer(delete), .string(text)]
    case .suspend:
      ["suspend"]
    case .text(let id, let mode, let text):
      ["text", .string(id), .string(mode.rawValue), .string(text)]
    }
  }

  /// Reads an operation; one that cannot be read is ``other(_:)``.
  public init(json: JSONValue) {
    do {
      self = try Self.read(json)
    } catch {
      self = .other(json)
    }
  }

  private static func read(_ json: JSONValue) throws(WireError) -> Self {
    guard case .array(let elements) = json, case .string(let name)? = elements.first
    else {
      throw WireError.malformed(field: "op", expected: "an array led by its name")
    }
    let arguments = Arguments(name: name, elements: elements)
    let operation: Self
    switch name {
    case "add":
      try arguments.count(5)
      operation = .add(
        id: try arguments.string(1), parent: try arguments.string(2),
        before: try arguments.optionalString(3), node: try Node(json: elements[4]))
    case "del":
      try arguments.count(2)
      operation = .delete(id: try arguments.string(1))
    case "focus":
      try arguments.count(2)
      operation = .focus(id: try arguments.optionalString(1))
    case "move":
      try arguments.count(4)
      operation = .move(
        id: try arguments.string(1), parent: try arguments.string(2),
        before: try arguments.optionalString(3))
    case "resume":
      try arguments.count(1)
      operation = .resume
    case "reveal":
      try arguments.count(3)
      operation = .reveal(
        id: try arguments.string(1),
        position: RevealPosition(rawValue: try arguments.string(2)))
    case "scroll":
      try arguments.count(3)
      operation = .scroll(
        id: try arguments.string(1), by: ScrollAmount(rawValue: try arguments.string(2)))
    case "set":
      try arguments.count(3)
      guard case .object(let props) = elements[2] else {
        throw WireError.malformed(field: "set", expected: "props as an object")
      }
      operation = .set(id: try arguments.string(1), props: props)
    case "settle":
      try arguments.count(2)
      operation = .settle(id: try arguments.string(1))
    case "splice":
      try arguments.count(5)
      operation = .splice(
        id: try arguments.string(1), at: try arguments.integer(2),
        delete: try arguments.integer(3), text: try arguments.string(4))
    case "suspend":
      try arguments.count(1)
      operation = .suspend
    case "text":
      try arguments.count(4)
      guard let mode = TextMode(rawValue: try arguments.string(2)) else {
        throw WireError.malformed(field: "text", expected: "\"append\" or \"replace\"")
      }
      operation = .text(
        id: try arguments.string(1), mode: mode, text: try arguments.string(3))
    default:
      throw WireError.unknownOperation(name)
    }
    return operation
  }
}

/// How a `text` operation changes a primary text.
public enum TextMode: String, Equatable, Sendable {
  /// `append`: add to the end; on a node without text, set it. The streaming path.
  case append
  /// `replace`: set the whole text.
  case replace
}

/// Where a `reveal` operation puts a node: `start`, `end` or `nearest`, or a newer name,
/// which reads as `nearest`.
public struct RevealPosition: Hashable, RawRepresentable, Sendable {
  /// `end`: the node's end at the view's end.
  public static let end = Self(rawValue: "end")
  /// `nearest`: the least scrolling that shows the node.
  public static let nearest = Self(rawValue: "nearest")
  /// `start`: the node's start at the view's start, honoring `scroll-padding`.
  public static let start = Self(rawValue: "start")

  /// The position's name on the wire.
  public var rawValue: String

  /// The position named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// How far a `scroll` operation moves: a line, a viewport less a line, or to an end, or a
/// name newer than this package.
public struct ScrollAmount: Hashable, RawRepresentable, Sendable {
  /// `end`: to the end; a following `ansi` block follows its tail again.
  public static let end = Self(rawValue: "end")
  /// `line-down`: one line down.
  public static let lineDown = Self(rawValue: "line-down")
  /// `line-up`: one line up.
  public static let lineUp = Self(rawValue: "line-up")
  /// `page-down`: a viewport less a line down.
  public static let pageDown = Self(rawValue: "page-down")
  /// `page-up`: a viewport less a line up.
  public static let pageUp = Self(rawValue: "page-up")
  /// `start`: to the start.
  public static let start = Self(rawValue: "start")

  /// The amount's name on the wire.
  public var rawValue: String

  /// The amount named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// Reads an operation's positional arguments, naming the operation in an error.
private struct Arguments {
  let name: String
  let elements: [JSONValue]

  func count(_ expected: Int) throws(WireError) {
    guard elements.count == expected else {
      throw WireError.malformed(field: name, expected: "\(expected) elements")
    }
  }

  func string(_ index: Int) throws(WireError) -> String {
    guard case .string(let string) = elements[index] else {
      throw WireError.malformed(field: name, expected: "a string at \(index)")
    }
    return string
  }

  func optionalString(_ index: Int) throws(WireError) -> String? {
    switch elements[index] {
    case .null:
      return nil
    case .string(let string):
      return string
    default:
      throw WireError.malformed(field: name, expected: "a string or null at \(index)")
    }
  }

  func integer(_ index: Int) throws(WireError) -> Int {
    guard case .integer(let integer) = elements[index] else {
      throw WireError.malformed(field: name, expected: "an integer at \(index)")
    }
    return integer
  }
}
