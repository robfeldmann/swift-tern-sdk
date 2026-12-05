/// A message a terminal sends a program, by its verb: `r` or `e`, or one this package
/// does not know.
///
/// A terminal's message has no parameters and is never chunked.
public enum TerminalMessage: Equatable, Sendable {
  /// `e`: an event.
  case event(Event)
  /// A message whose verb this package does not know, kept as it arrived.
  case other(UnknownMessage)
  /// `r`: the reply to a query.
  case reply(Reply)

  /// How many bytes `encoded()` adds around the verb and the body: `ESC _`, the
  /// identifier, two `;` and `ESC \`.
  static let framingCount = 2 + TSPProtocol.identifier.utf8.count + 2 + 2

  /// The message's verb.
  public var verb: String {
    switch self {
    case .event:
      "e"
    case .other(let message):
      message.verb
    case .reply:
      "r"
    }
  }

  /// Reads a message's JSON body by its verb; the body of an unknown verb is kept unread.
  public init(verb: String, body: Span<UInt8>) throws(WireError) {
    switch verb {
    case "e":
      self = .event(try Event(json: JSONValue(parsing: body)))
    case "r":
      self = .reply(try Reply(json: JSONValue(parsing: body)))
    default:
      self = .other(UnknownMessage(verb: verb, body: Array(copying: body)))
    }
  }

  /// Reads a message's JSON body by its verb; see
  /// ``init(verb:body:)-(_,Span<UInt8>)``.
  public init(verb: String, body: [UInt8]) throws(WireError) {
    try self.init(verb: verb, body: body.span)
  }

  /// The message's body as it goes on the wire.
  public func encodedBody() -> [UInt8] {
    switch self {
    case .event(let event):
      event.json.encoded()
    case .other(let message):
      message.body
    case .reply(let reply):
      reply.json.encoded()
    }
  }

  /// The message as it goes on the pty's input side:
  /// `ESC _ tsp;<verb>;<body> ESC \`, with no parameters and never chunked. The body's
  /// JSON escapes every control character, so it never holds the `ESC` that ends it.
  public func encoded() -> [UInt8] {
    let body = encodedBody()
    var bytes: [UInt8] = []
    bytes.reserveCapacity(body.count + verb.utf8.count + Self.framingCount)
    bytes.append(contentsOf: [0x1B, UInt8(ascii: "_")])
    bytes.append(contentsOf: TSPProtocol.identifier.utf8)
    bytes.append(UInt8(ascii: ";"))
    bytes.append(contentsOf: verb.utf8)
    bytes.append(UInt8(ascii: ";"))
    bytes.append(contentsOf: body)
    bytes.append(contentsOf: [0x1B, UInt8(ascii: "\\")])
    return bytes
  }
}

/// The reply to a query (`r`).
public enum Reply: JSONRepresentable {
  /// `{"r":"blobs","have":[…]}`: the blobs asked about that the terminal holds.
  case blobs(BlobsReply)
  /// `{"r":"hello","v":1,…}`: the terminal speaks TSP, and what it draws and supports.
  case hello(HelloReply)
  /// A reply this package does not know, kept as it arrived.
  case other([String: JSONValue])

  /// The reply as JSON.
  public var json: JSONValue {
    switch self {
    case .blobs(let reply):
      reply.json
    case .hello(let reply):
      reply.json
    case .other(let fields):
      .object(fields)
    }
  }

  /// Reads a reply by its `r`. An unknown or absent `r` is ``other(_:)``, and so is a
  /// `blobs` reply without `have` or a `blobs` or `hello` reply with a field of the wrong
  /// type, the object kept whole, as the Rust SDK keeps a reply with a field of the wrong
  /// type; a body that is not an object is an error.
  public init(json: JSONValue) throws(WireError) {
    guard case .object(let fields) = json else {
      throw WireError.malformed(field: "body", expected: "an object")
    }
    switch fields["r"] {
    case "blobs":
      self = (try? BlobsReply(json: json)).map(Self.blobs) ?? .other(fields)
    case "hello":
      self = (try? HelloReply(json: json)).map(Self.hello) ?? .other(fields)
    default:
      self = .other(fields)
    }
  }
}

// An optional Boolean field is absent, `true` or `false` on the wire, and an older
// terminal leaves the newer ones out; `kinds` absent is not `kinds` empty.
// swiftlint:disable discouraged_optional_boolean discouraged_optional_collection

/// The `hello` reply: the version the terminal picked, what it draws and supports, and
/// the pane's appearance.
///
/// Every field may be absent, as from an older terminal or a test's stand-in, and an
/// absent field stays absent: the reply is written back without it. A program then
/// assumes what the reference says (`apc` 65,536, `credits` 2, `hour12` false). A `cell`
/// that is not a size this package reads stays in ``otherFields`` as it arrived and
/// reads as absent, so it never costs the rest of the reply.
public struct HelloReply: JSONRepresentable {
  /// The protocol version the terminal picked from the program's list (`v`); nil when
  /// the terminal did not say.
  public var version: Int?
  /// The terminal's name (`term`), such as `tern`; nil when the terminal did not say.
  public var terminal: String?
  /// Every node kind the terminal draws (`kinds`). Nil means the terminal did not say; the
  /// TypeScript SDK's session then takes every kind to be drawn. An empty list is a list
  /// that names none.
  public var kinds: [Kind]?
  /// The terminal's version (`ver`).
  public var terminalVersion: String?
  /// Behavior a kind alone does not imply (`features`); absent reads as none.
  public var features: [TerminalFeature]
  /// The largest body to send in one message (`apc`), in bytes; a larger one is chunked.
  public var bodyLimit: Int?
  /// How many frames a program may have unacknowledged (`credits`).
  public var credits: Int?
  /// The pane's width in columns (`cols`).
  public var columns: Int?
  /// The pane's cell size in pixels (`cell`).
  public var cell: CellSize?
  /// Whether the terminal shows its dark appearance (`dark`).
  public var dark: Bool?
  /// Whether Reduce Motion is on (`reduceMotion`).
  public var reduceMotion: Bool?
  /// Whether the user's system reads a 12-hour clock (`hour12`).
  public var hour12: Bool?
  /// The reply's fields other than the ones above and `r`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The reply as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("r", "hello")
    writer.set("v", version)
    writer.set("term", terminal)
    if let kinds {
      writer.set("kinds", .strings(kinds.map { $0.rawValue }))
    }
    writer.set("ver", terminalVersion)
    writer.set("features", collection: features.map { .string($0.rawValue) })
    writer.set("apc", bodyLimit)
    writer.set("credits", credits)
    writer.set("cols", columns)
    writer.set("cell", cell)
    writer.set("dark", dark)
    writer.set("reduceMotion", reduceMotion)
    writer.set("hour12", hour12)
    return writer.json
  }

  /// A `hello` reply.
  public init(
    version: Int?, terminal: String?, kinds: [Kind]?, terminalVersion: String? = nil,
    features: [TerminalFeature] = [], bodyLimit: Int? = nil, credits: Int? = nil,
    columns: Int? = nil, cell: CellSize? = nil, dark: Bool? = nil,
    reduceMotion: Bool? = nil, hour12: Bool? = nil, otherFields: [String: JSONValue] = [:]
  ) {
    self.version = version
    self.terminal = terminal
    self.kinds = kinds
    self.terminalVersion = terminalVersion
    self.features = features
    self.bodyLimit = bodyLimit
    self.credits = credits
    self.columns = columns
    self.cell = cell
    self.dark = dark
    self.reduceMotion = reduceMotion
    self.hour12 = hour12
    self.otherFields = otherFields
  }

  /// Reads a `hello` reply.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "body")
    _ = reader.optionalValue("r")
    version = try reader.optionalInteger("v")
    terminal = try reader.optionalString("term")
    kinds = try reader.optionalArray("kinds", "an array of strings") { value in
      JSONValue.readString(value).map(Kind.init(rawValue:))
    }
    terminalVersion = try reader.optionalString("ver")
    features = try reader.collection("features", "an array of strings") { value in
      JSONValue.readString(value).map(TerminalFeature.init(rawValue:))
    }
    bodyLimit = try reader.optionalInteger("apc")
    credits = try reader.optionalInteger("credits")
    columns = try reader.optionalInteger("cols")
    cell = reader.tolerant("cell") { try? CellSize(json: $0) }
    dark = try reader.optionalBool("dark")
    reduceMotion = try reader.optionalBool("reduceMotion")
    hour12 = try reader.optionalBool("hour12")
    otherFields = reader.others
  }
}

// swiftlint:enable discouraged_optional_boolean discouraged_optional_collection

/// A feature a terminal lists in its `hello` reply, or one newer than this package.
public struct TerminalFeature: Hashable, RawRepresentable, Sendable {
  /// `adopt`: `o` with `adopt:true` reopens a closed surface.
  public static let adopt = Self(rawValue: "adopt")
  /// `annotate`: an `image` whose `actions.click` is `annotate` opens in the terminal's
  /// annotator, and Done sends a `change` event carrying the annotated picture.
  public static let annotate = Self(rawValue: "annotate")
  /// `aside`: a `prefs` node in an inline surface's `layer` docks beside the pane.
  public static let aside = Self(rawValue: "aside")
  /// `blobs`: the `b` verb and the `blobs` query.
  public static let blobs = Self(rawValue: "blobs")
  /// `dock`: the `dock` region sticks to the pane's bottom.
  public static let dock = Self(rawValue: "dock")
  /// `flow`: `mode:"flow"` surfaces and `listen:false`.
  public static let flow = Self(rawValue: "flow")
  /// `font`: `o` takes `font:"sans"`.
  public static let font = Self(rawValue: "font")
  /// `reduce-motion`: `reduceMotion` and `motion` events are reported.
  public static let reduceMotion = Self(rawValue: "reduce-motion")
  /// `scroll`: the `scroll` operation.
  public static let scroll = Self(rawValue: "scroll")
  /// `settle`: the `settle` operation is a useful hint.
  public static let settle = Self(rawValue: "settle")
  /// `styles`: the `s` verb.
  public static let styles = Self(rawValue: "styles")

  /// The feature's name on the wire.
  public var rawValue: String

  /// The feature named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A pane's cell size in pixels, `{"w", "h"}`: each a number that may hold a fraction
/// (`7.5`), as the Rust and TypeScript SDKs read it.
public struct CellSize: JSONRepresentable {
  /// The cell's width in pixels (`w`), a number that may hold a fraction.
  public var width: Double
  /// The cell's height in pixels (`h`), a number that may hold a fraction.
  public var height: Double
  /// The size's fields other than `w` and `h`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The size as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("w", width)
    writer.set("h", height)
    return writer.json
  }

  /// A cell `width` by `height` pixels, each a number that may hold a fraction.
  public init(width: Double, height: Double, otherFields: [String: JSONValue] = [:]) {
    self.width = width
    self.height = height
    self.otherFields = otherFields
  }

  /// Reads a cell size.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "cell")
    width = try reader.number("w")
    height = try reader.number("h")
    otherFields = reader.others
  }
}

/// The `blobs` reply: the ids asked about that the terminal holds, in the order asked.
///
/// A reply without `have` is not this reply: ``Reply`` keeps it as an unknown reply,
/// where the Rust SDK reads it with an empty list.
public struct BlobsReply: JSONRepresentable {
  /// The ids the terminal holds (`have`).
  public var have: [String]
  /// The reply's fields other than `r` and `have`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The reply as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("r", "blobs")
    writer.set("have", .strings(have))
    return writer.json
  }

  /// A `blobs` reply.
  public init(have: [String], otherFields: [String: JSONValue] = [:]) {
    self.have = have
    self.otherFields = otherFields
  }

  /// Reads a `blobs` reply.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "body")
    _ = reader.optionalValue("r")
    have = try reader.array("have", "an array of strings", JSONValue.readString)
    otherFields = reader.others
  }
}
