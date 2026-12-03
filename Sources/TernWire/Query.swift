/// A query (`q`): the `hello` handshake, or which blobs the terminal holds.
public enum Query: JSONRepresentable {
  /// `{"q":"blobs","ids":[…]}`: which of these blobs the terminal holds.
  case blobs(BlobsQuery)
  /// `{"q":"hello","v":[1],…}`: the program asks whether the terminal speaks TSP.
  case hello(HelloQuery)
  /// A query this package does not know, kept as it arrived; a terminal answers none.
  case other([String: JSONValue])

  /// The query as JSON.
  public var json: JSONValue {
    switch self {
    case .blobs(let query):
      query.json
    case .hello(let query):
      query.json
    case .other(let fields):
      .object(fields)
    }
  }

  /// Reads a query by its `q`; an unknown or absent `q` is ``other(_:)``.
  public init(json: JSONValue) throws(WireError) {
    guard case .object(let fields) = json else {
      throw WireError.malformed(field: "body", expected: "an object")
    }
    switch fields["q"] {
    case "blobs":
      self = .blobs(try BlobsQuery(json: json))
    case "hello":
      self = .hello(try HelloQuery(json: json))
    default:
      self = .other(fields)
    }
  }
}

/// The `hello` query: the protocol versions the program speaks, its name and version,
/// and the features it handles.
public struct HelloQuery: JSONRepresentable {
  /// The protocol versions the program speaks (`v`); a terminal answers only a list
  /// holding one it speaks.
  public var versions: [Int]
  /// The program's name (`app`), which the terminal shows for the pane.
  public var app: String?
  /// The program's version (`ver`).
  public var appVersion: String?
  /// What the program handles beyond version 1 (`features`); absent and empty both
  /// clear what an earlier `hello` said.
  public var features: [ProgramFeature]
  /// The query's fields other than `q`, `v`, `app`, `ver` and `features`, kept as they
  /// arrived.
  public var otherFields: [String: JSONValue]

  /// The query as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("q", "hello")
    writer.set("v", .array(versions.map(JSONValue.integer)))
    writer.set("app", app)
    writer.set("ver", appVersion)
    writer.set("features", collection: features.map { .string($0.rawValue) })
    return writer.json
  }

  /// A `hello` query.
  public init(
    versions: [Int], app: String? = nil, appVersion: String? = nil,
    features: [ProgramFeature] = [], otherFields: [String: JSONValue] = [:]
  ) {
    self.versions = versions
    self.app = app
    self.appVersion = appVersion
    self.features = features
    self.otherFields = otherFields
  }

  /// Reads a `hello` query.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "body")
    _ = reader.optionalValue("q")
    versions = try reader.array("v", "an array of integers", JSONValue.readInteger)
    app = try reader.optionalString("app")
    appVersion = try reader.optionalString("ver")
    features = try reader.collection("features", "an array of strings") { value in
      JSONValue.readString(value).map(ProgramFeature.init(rawValue:))
    }
    otherFields = reader.others
  }
}

/// A feature a program announces in its `hello` query, or one newer than this package.
public struct ProgramFeature: Hashable, RawRepresentable, Sendable {
  /// `edit`: the program applies `edit` events, so the terminal may keep a native
  /// selection in its editors.
  public static let edit = Self(rawValue: "edit")
  /// `send`: the program submits text that a `send` event supplies.
  public static let send = Self(rawValue: "send")
  /// `undo`: the program applies `undo` events.
  public static let undo = Self(rawValue: "undo")

  /// The feature's name on the wire.
  public var rawValue: String

  /// The feature named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The `blobs` query: which of these blobs the terminal holds.
public struct BlobsQuery: JSONRepresentable {
  /// The blob ids asked about (`ids`), each the lowercase hex SHA-256 of its bytes.
  public var ids: [String]
  /// The query's fields other than `q` and `ids`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The query as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("q", "blobs")
    writer.set("ids", .strings(ids))
    return writer.json
  }

  /// A `blobs` query.
  public init(ids: [String], otherFields: [String: JSONValue] = [:]) {
    self.ids = ids
    self.otherFields = otherFields
  }

  /// Reads a `blobs` query.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "body")
    _ = reader.optionalValue("q")
    ids = try reader.array("ids", "an array of strings", JSONValue.readString)
    otherFields = reader.others
  }
}
