/// A message a program sends a terminal, by its verb: `q`, `o`, `f`, `b`, `s` or `x`, or
/// one this package does not know.
public enum ProgramMessage: Equatable, Sendable {
  /// `b`: a blob's bytes, sent once for `image` nodes to name.
  case blob(Blob)
  /// `x`: close a surface.
  case close(Close)
  /// `f`: a frame of operations on a surface's document.
  case frame(Frame)
  /// `o`: open a surface.
  case open(Open)
  /// A message whose verb this package does not know, kept as it arrived, such as the
  /// obsolete `t`, which a terminal ignores.
  case other(UnknownMessage)
  /// `q`: a query.
  case query(Query)
  /// `s`: a stylesheet.
  case stylesheet(Stylesheet)

  /// The message's verb.
  public var verb: String {
    switch self {
    case .blob:
      "b"
    case .close:
      "x"
    case .frame:
      "f"
    case .open:
      "o"
    case .other(let message):
      message.verb
    case .query:
      "q"
    case .stylesheet:
      "s"
    }
  }

  /// The message's parameters: a blob's `mime`, or an unknown message's as they arrived.
  /// The chunking parameters `c` and `m` are the framing's, never a message's.
  public var parameters: [Parameter] {
    switch self {
    case .blob(let blob):
      blob.mime.map { [Parameter(key: "mime", value: $0)] } ?? []
    case .other(let message):
      message.parameters
    case .close, .frame, .open, .query, .stylesheet:
      []
    }
  }

  /// Reads a whole message's body by its verb: base64 for `b`, JSON for the others.
  ///
  /// Of the parameters, only a blob's `mime` is read, and an unknown verb keeps them
  /// all. The body of an unknown verb is kept unread.
  public init(verb: String, parameters: [Parameter], body: Span<UInt8>) throws(WireError)
  {
    switch verb {
    case "b":
      let mime = parameters.last { $0.key == "mime" }?.value
      self = .blob(Blob(mime: mime, bytes: try Base64.decode(body)))
    case "f":
      self = .frame(try Frame(json: JSONValue(parsing: body)))
    case "o":
      self = .open(try Open(json: JSONValue(parsing: body)))
    case "q":
      self = .query(try Query(json: JSONValue(parsing: body)))
    case "s":
      self = .stylesheet(try Stylesheet(json: JSONValue(parsing: body)))
    case "x":
      self = .close(try Close(json: JSONValue(parsing: body)))
    default:
      self = .other(
        UnknownMessage(verb: verb, parameters: parameters, body: Array(copying: body)))
    }
  }

  /// Reads a whole message's body by its verb; see
  /// ``init(verb:parameters:body:)-(_,_,Span<UInt8>)``.
  public init(verb: String, parameters: [Parameter], body: [UInt8]) throws(WireError) {
    try self.init(verb: verb, parameters: parameters, body: body.span)
  }

  /// The message's body as it goes on the wire, before any chunking.
  public func encodedBody() -> [UInt8] {
    switch self {
    case .blob(let blob):
      Base64.encode(blob.bytes)
    case .close(let close):
      close.json.encoded()
    case .frame(let frame):
      frame.json.encoded()
    case .open(let open):
      open.json.encoded()
    case .other(let message):
      message.body
    case .query(let query):
      query.json.encoded()
    case .stylesheet(let stylesheet):
      stylesheet.json.encoded()
    }
  }
}

/// A blob (`b`): binary data an `image` node names by its id, the lowercase hex SHA-256
/// of its bytes.
public struct Blob: Equatable, Sendable {
  /// The blob's MIME type, from the `mime` parameter.
  public var mime: String?
  /// The blob's bytes, decoded from the body's base64.
  public var bytes: [UInt8]

  /// A blob of `bytes`.
  public init(mime: String? = nil, bytes: [UInt8]) {
    self.mime = mime
    self.bytes = bytes
  }
}

/// A message parameter, `key=value` between a message's verb and its body.
public struct Parameter: Equatable, Sendable {
  /// The parameter's key, of `A–Z a–z 0–9 _ -`.
  public var key: String
  /// The parameter's value, printable ASCII other than `;`.
  public var value: String

  /// The parameter `key=value`.
  public init(key: String, value: String) {
    self.key = key
    self.value = value
  }
}

/// A message whose verb this package does not know, kept as it arrived.
public struct UnknownMessage: Equatable, Sendable {
  /// The message's verb.
  public var verb: String
  /// The message's parameters other than the chunking ones.
  public var parameters: [Parameter]
  /// The message's body, unread.
  public var body: [UInt8]

  /// A message of `verb`.
  public init(verb: String, parameters: [Parameter] = [], body: [UInt8]) {
    self.verb = verb
    self.parameters = parameters
    self.body = body
  }
}
