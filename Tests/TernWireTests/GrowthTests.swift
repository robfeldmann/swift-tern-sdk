import CustomDump
import TernWire
import Testing

/// The protocol grows: what this package does not know is kept, and written back as it
/// arrived.
@Suite(.timeLimit(.minutes(1)))
struct GrowthTests {
  private static func json(_ text: String) throws -> JSONValue {
    try JSONValue(parsing: Array(text.utf8))
  }

  /// Reads a program's message and gives it with whether it writes back to equal JSON.
  private static func program(_ verb: String, _ body: String) throws -> ProgramMessage {
    let message = try ProgramMessage(verb: verb, parameters: [], body: Array(body.utf8))
    #expect(try JSONValue(parsing: message.encodedBody()) == json(body))
    return message
  }

  @Test
  func `an unknown verb keeps its parameters and its body unread`() throws {
    let parameters = [Parameter(key: "k", value: "v"), Parameter(key: "id", value: "7")]
    let body = Array("not JSON; at all".utf8)

    let message = try ProgramMessage(verb: "z", parameters: parameters, body: body)

    expectNoDifference(
      message, .other(UnknownMessage(verb: "z", parameters: parameters, body: body)))
    #expect(message.verb == "z")
    #expect(message.parameters == parameters)
    #expect(message.encodedBody() == body)
    #expect(
      try TerminalMessage(verb: "w", body: body)
        == .other(UnknownMessage(verb: "w", body: body)))
  }

  @Test
  func `an unknown kind, a newer prop and a newer node field survive a round trip`()
    throws
  {
    let message = try Self.program(
      "f",
      #"{"sf":"s1","s":4,"ops":[["add","h","main",null,{"id":"h","k":"hologram","p":{"glow":{"r":1}},"z":[1]}]]}"#
    )

    expectNoDifference(
      message,
      .frame(
        Frame(
          surface: "s1", sequence: 4,
          operations: [
            .add(
              id: "h", parent: "main", before: nil,
              node: Node(
                id: "h", kind: "hologram", props: ["glow": ["r": 1]],
                otherFields: ["z": [1]]))
          ])))
  }

  @Test
  func `an unknown operation stays as it arrived while the rest of the frame reads`()
    throws
  {
    let message = try Self.program(
      "f", #"{"sf":"s1","s":5,"ops":[["teleport","m1",3],["del","w1"]]}"#)

    let teleport = FrameOperation.other(["teleport", "m1", 3])
    expectNoDifference(
      message,
      .frame(
        Frame(surface: "s1", sequence: 5, operations: [teleport, .delete(id: "w1")])))
    #expect(teleport.problem == .unknownOperation("teleport"))
    #expect(FrameOperation.delete(id: "w1").problem == nil)
  }

  @Test
  func `a splice carrying half a surrogate pair leaves the rest of its frame readable`()
    throws
  {
    // omp's editor splice sends the differing half of a pair as a lone escape.
    let body = #"{"sf":"s","s":2,"ops":[["splice","a",1,1,"\ude01"],["del","b"]]}"#

    let message = try ProgramMessage(verb: "f", parameters: [], body: Array(body.utf8))

    expectNoDifference(
      message,
      .frame(
        Frame(
          surface: "s", sequence: 2,
          operations: [
            .splice(id: "a", at: 1, delete: 1, text: "\u{FFFD}"), .delete(id: "b"),
          ])))
  }

  @Test(arguments: [
    (
      #"["splice","m1","a",0,"x"]"#,
      WireError.malformed(field: "splice", expected: "an integer at 2")
    ),
    (#"["add","x","main"]"#, .malformed(field: "add", expected: "5 elements")),
    (
      #"["add","x","main",null,{"k":"text"}]"#,
      .malformed(field: "id", expected: "a string")
    ),
    (
      #"["add","x","main",null,{"id":"x","k":"col","c":[{"id":"y"}]}]"#,
      .malformed(field: "k", expected: "a string")
    ),
    (
      #"["text","x","prepend","y"]"#,
      .malformed(field: "text", expected: #""append" or "replace""#)
    ),
    (#"["set","x",[]]"#, .malformed(field: "set", expected: "props as an object")),
    (#"["move","x",null,null]"#, .malformed(field: "move", expected: "a string at 2")),
    (#"["focus",1]"#, .malformed(field: "focus", expected: "a string or null at 1")),
    (#"["del","x","y"]"#, .malformed(field: "del", expected: "2 elements")),
    (#"[]"#, .malformed(field: "op", expected: "an array led by its name")),
    (#""del""#, .malformed(field: "op", expected: "an array led by its name")),
  ])
  func `a malformed operation stays as it arrived with its problem`(
    text: String, problem: WireError
  ) throws {
    let json = try Self.json(text)
    let operation = FrameOperation(json: json)

    #expect(operation == .other(json))
    #expect(operation.problem == problem)
    #expect(operation.json == json)
  }

  @Test
  func `newer fields of every message survive a round trip`() throws {
    expectNoDifference(
      try Self.program("o", #"{"id":"s1","chat":true}"#),
      .open(Open(id: "s1", otherFields: ["chat": true])))
    expectNoDifference(
      try Self.program("x", #"{"id":"s1","why":"done"}"#),
      .close(Close(id: "s1", otherFields: ["why": "done"])))
    expectNoDifference(
      try Self.program("s", #"{"name":"main","css":"","media":"print"}"#),
      .stylesheet(Stylesheet(name: "main", css: "", otherFields: ["media": "print"])))
    expectNoDifference(
      try Self.program("f", #"{"sf":"s1","s":1,"ops":[],"trace":"t"}"#),
      .frame(
        Frame(surface: "s1", sequence: 1, operations: [], otherFields: ["trace": "t"])))
    expectNoDifference(
      try Self.program("q", #"{"q":"hello","v":[1,2],"os":"mac"}"#),
      .query(.hello(HelloQuery(versions: [1, 2], otherFields: ["os": "mac"]))))
    expectNoDifference(
      try Self.program("q", #"{"q":"blobs","ids":[],"all":true}"#),
      .query(.blobs(BlobsQuery(ids: [], otherFields: ["all": true]))))
  }

  @Test
  func `newer fields of terminal messages survive a round trip`() throws {
    let reply = #"""
      {"r":"hello","v":1,"term":"tern","ver":"0.5","kinds":["hologram"],"features":["pace"],
       "apc":4096,"credits":3,"cols":80,"cell":{"w":7,"h":15,"scale":2},"dark":false,
       "reduceMotion":true,"hour12":true,"font":"Menlo"}
      """#
    let event = #"{"ev":"ack","sf":"s1","s":9,"lag":3}"#

    let message = try TerminalMessage(verb: "r", body: Array(reply.utf8))
    expectNoDifference(
      message,
      .reply(
        .hello(
          HelloReply(
            version: 1, terminal: "tern", kinds: ["hologram"], terminalVersion: "0.5",
            features: [TerminalFeature(rawValue: "pace")], bodyLimit: 4_096, credits: 3,
            columns: 80, cell: CellSize(width: 7, height: 15, otherFields: ["scale": 2]),
            dark: false, reduceMotion: true, hour12: true, otherFields: ["font": "Menlo"])
        )))
    #expect(try JSONValue(parsing: message.encodedBody()) == Self.json(reply))
    let ack = try TerminalMessage(verb: "e", body: Array(event.utf8))
    expectNoDifference(
      ack, .event(.ack(AckEvent(surface: "s1", sequence: 9, otherFields: ["lag": 3]))))
    #expect(try JSONValue(parsing: ack.encodedBody()) == Self.json(event))
  }

  @Test(arguments: [
    (
      #"{"r":"hello","v":1,"term":"tern","kinds":["col"]}"#,
      HelloReply(version: 1, terminal: "tern", kinds: ["col"])
    ),
    (
      #"{"r":"hello","v":1,"term":"tern","ver":"0.4.0","kinds":["col","text"],"features":["blobs"],"apc":65536,"credits":2,"cols":120,"cell":{"w":8,"h":17},"dark":true}"#,
      HelloReply(
        version: 1, terminal: "tern", kinds: ["col", "text"], terminalVersion: "0.4.0",
        features: [.blobs], bodyLimit: 65_536, credits: 2, columns: 120,
        cell: CellSize(width: 8, height: 17), dark: true)
    ),
  ])
  func `a reply from an older terminal without the newer fields reads and writes back`(
    reply: String, expected: HelloReply
  ) throws {
    let message = try TerminalMessage(verb: "r", body: Array(reply.utf8))

    expectNoDifference(message, .reply(.hello(expected)))
    #expect(try JSONValue(parsing: message.encodedBody()) == Self.json(reply))
  }

  @Test
  func `an unknown query, reply or event is kept whole`() throws {
    let query = #"{"q":"weather","where":"here"}"#
    let reply = #"{"r":"weather","sky":"clear"}"#
    let event = #"{"ev":"later","sf":"s1","id":"doc","note":"hi"}"#
    let unnamed = #"{"sf":"s1"}"#

    expectNoDifference(
      try Self.program("q", query), .query(.other(["q": "weather", "where": "here"])))
    for (body, expected) in [
      (reply, TerminalMessage.reply(.other(["r": "weather", "sky": "clear"]))),
      (
        event,
        .event(.other(["ev": "later", "sf": "s1", "id": "doc", "note": "hi"]))
      ),
      (unnamed, .event(.other(["sf": "s1"]))),
    ] {
      let verb = body == reply ? "r" : "e"
      let message = try TerminalMessage(verb: verb, body: Array(body.utf8))
      expectNoDifference(message, expected)
      #expect(try JSONValue(parsing: message.encodedBody()) == Self.json(body))
    }
  }

  @Test
  func `a field holding null reads as absent and is written back as null`() throws {
    expectNoDifference(
      try Self.program("s", #"{"sf":"s1","name":"main","css":null}"#),
      .stylesheet(
        Stylesheet(surface: "s1", name: "main", css: nil, otherFields: ["css": nil])))
    expectNoDifference(
      try Self.program("o", #"{"id":"s1","title":null,"listen":null}"#),
      .open(Open(id: "s1", otherFields: ["title": nil, "listen": nil])))
  }

  @Test
  func `an empty collection reads as absent and is written back as it arrived`() throws {
    let node = Node(id: "a", kind: .col, otherFields: ["p": [:], "c": []])

    expectNoDifference(
      try Node(json: Self.json(#"{"id":"a","k":"col","p":{},"c":[]}"#)), node)
    #expect(node.json == (try Self.json(#"{"id":"a","k":"col","p":{},"c":[]}"#)))
    #expect(Node(id: "a", kind: .col).json == ["id": "a", "k": "col"])
    expectNoDifference(
      try Self.program("q", #"{"q":"hello","v":[1],"features":[]}"#),
      .query(.hello(HelloQuery(versions: [1], otherFields: ["features": []]))))
  }

  @Test
  func `a typed field wins over a kept field of its name`() {
    let node = Node(id: "a", kind: .col, props: ["x": 1], otherFields: ["p": [:]])

    #expect(node.json == ["id": "a", "k": "col", "p": ["x": 1]])
  }

  @Test(arguments: [
    (
      "f", #"{"sf":"s1","s":1,"ops":{}}"#,
      WireError.malformed(field: "ops", expected: "an array")
    ),
    ("f", #"{"s":1,"ops":[]}"#, .malformed(field: "sf", expected: "a string")),
    (
      "f", #"{"sf":"s1","s":1.5,"ops":[]}"#,
      .malformed(field: "s", expected: "an integer")
    ),
    ("f", #"[]"#, .malformed(field: "body", expected: "an object")),
    ("f", #"{"sf":"s1""#, .invalidJSON(reason: "unexpected end", offset: 10)),
    ("o", #"{"mode":"flow"}"#, .malformed(field: "id", expected: "a string")),
    (
      "o", #"{"id":"s1","listen":"no"}"#,
      .malformed(field: "listen", expected: "a Boolean")
    ),
    (
      "q", #"{"q":"hello","v":["1"]}"#,
      .malformed(field: "v", expected: "an array of integers")
    ),
    ("q", #"{"q":"hello"}"#, .malformed(field: "v", expected: "an array of integers")),
    ("s", #"{"name":"main","css":5}"#, .malformed(field: "css", expected: "a string")),
    ("x", #""s1""#, .malformed(field: "body", expected: "an object")),
    ("b", "iVBORw0KGgo", .invalidBase64),
    ("b", "iVBORw0KGh==", .invalidBase64),
    ("b", "iVBO\nw0KGgo=", .invalidBase64),
  ])
  func `a body that is not its verb's shape is not read`(
    verb: String, body: String, error: WireError
  ) {
    #expect(throws: error) {
      try ProgramMessage(verb: verb, parameters: [], body: Array(body.utf8))
    }
  }

  @Test(arguments: [
    #"{"ev":"ack","sf":"s1"}"#,
    #"{"ev":"edit","sf":"s1","id":"c","from":0,"to":0,"text":"","cursor":0}"#,
    #"{"ev":"select","sf":"s1","id":"l"}"#,
    #"{"ev":"error","sf":"s1"}"#,
  ])
  func `an event without a field it needs is kept whole`(body: String) throws {
    let message = try TerminalMessage(verb: "e", body: Array(body.utf8))

    guard case .event(.other(let fields)) = message else {
      Issue.record("an event without a field it needs is kept as `.other`: \(body)")
      return
    }
    #expect(try JSONValue.object(fields) == Self.json(body))
    #expect(try JSONValue(parsing: message.encodedBody()) == Self.json(body))
  }

  @Test(arguments: [
    [UInt8](), [0], [0, 1], [0, 1, 2], [0xFF, 0xFE, 0xFD, 0xFC], Array(0...255),
  ])
  func `a blob's bytes come back from their base64`(bytes: [UInt8]) throws {
    let blob = ProgramMessage.blob(Blob(bytes: bytes))

    #expect(
      try ProgramMessage(verb: "b", parameters: [], body: blob.encodedBody()) == blob)
  }

  @Test
  func `only a text kind has primary text`() {
    #expect(Node(id: "a", kind: .md, props: ["text": "hi"]).text == "hi")
    #expect(Node(id: "a", kind: "card", props: ["text": "hi"]).text == nil)
    #expect(Node(id: "a", kind: .editor, props: ["text": 3]).text == nil)
    #expect(Node(id: "a", kind: .el).text == nil)
    #expect(
      Kind.textKinds == [
        .ansi, .code, .doc, .editor, .el, .input, .math, .md, .shimmer, .text,
      ])
  }
}
