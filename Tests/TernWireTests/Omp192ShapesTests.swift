import CustomDump
import TernWire
import Testing

/// What omp's `packages/wire/src/tsp.ts` gains between 19.1.1 and 19.2.1, each shape read
/// into the value that models it and written back to equal JSON: the `checkout` event, an
/// annotated picture in a `change`, a menu's `toggle` with its `item`, the `annotate`
/// feature, and the node props `actions.outside` and `waiting`. The reference's pages do
/// not describe them yet, so `tsp.ts` is the source.
@Suite(.timeLimit(.minutes(1)))
struct Omp192ShapesTests {
  /// Reads a terminal's event and checks that it writes back to equal JSON.
  private static func event(_ body: String) throws -> Event {
    let message = try TerminalMessage(verb: "e", body: Array(body.utf8))
    #expect(
      try JSONValue(parsing: message.encodedBody())
        == JSONValue(parsing: Array(body.utf8)))
    guard case .event(let event) = message else {
      Issue.record("an `e` message is an event")
      return .other([:])
    }
    return event
  }

  /// Reads a node and checks that it writes back to equal JSON.
  private static func node(_ body: String) throws -> Node {
    let json = try JSONValue(parsing: Array(body.utf8))
    let node = try Node(json: json)
    #expect(node.json == json)
    return node
  }

  @Test(arguments: [
    (
      #"{"ev":"checkout","sf":"s1","shown":true}"#,
      Event.checkout(CheckoutEvent(surface: "s1", shown: true))
    ),
    (
      #"{"ev":"checkout","shown":false}"#,
      Event.checkout(CheckoutEvent(shown: false))
    ),
    (
      #"{"ev":"checkout","sf":"s1","shown":true,"branch":"main"}"#,
      Event.checkout(
        CheckoutEvent(surface: "s1", shown: true, otherFields: ["branch": "main"]))
    ),
  ])
  func `the checkout event reads with or without its surface`(
    body: String, expected: Event
  )
    throws
  {
    expectNoDifference(try Self.event(body), expected)
  }

  @Test
  func `an annotated picture reads as the change of its image`() throws {
    let body = """
      {"ev":"change","sf":"s1","id":"chip","value":\
      {"mime":"image/png","data":"iVBORw0KGgo=","w":640,"h":480}}
      """
    let picture = EncodedPicture(
      mime: "image/png", data: "iVBORw0KGgo=", width: 640, height: 480)

    let event = try Self.event(body)

    expectNoDifference(
      event, .change(ChangeEvent(surface: "s1", id: "chip", picture: picture)))
    guard case .change(let change) = event else {
      Issue.record("the event is a change")
      return
    }
    expectNoDifference(change.picture, picture)
  }

  @Test
  func `a picture keeps the fields it does not read`() throws {
    let body = """
      {"ev":"change","sf":"s1","id":"chip","value":\
      {"mime":"image/jpeg","data":"/9j/4A==","w":10,"h":20,"dpi":144}}
      """

    let event = try Self.event(body)

    guard case .change(let change) = event else {
      Issue.record("the event is a change")
      return
    }
    expectNoDifference(
      change.picture,
      EncodedPicture(
        mime: "image/jpeg", data: "/9j/4A==", width: 10, height: 20,
        otherFields: ["dpi": 144]))
  }

  @Test
  func `a change that holds no picture has none`() throws {
    let values = [
      #"{"ev":"change","sf":"s1","id":"prefs","item":"theme","value":"dark"}"#,
      #"{"ev":"change","sf":"s1","id":"doc","text":"Title"}"#,
      #"{"ev":"change","sf":"s1","id":"chip","value":{"mime":"image/png","w":1,"h":1}}"#,
    ]

    for body in values {
      guard case .change(let change) = try Self.event(body) else {
        Issue.record("the event is a change")
        continue
      }
      #expect(change.picture == nil, "\(body)")
    }
  }

  @Test
  func `a menu's toggle names its item, and a trigger's names none`() throws {
    expectNoDifference(
      try Self.event(#"{"ev":"toggle","sf":"s1","id":"bar","open":true,"item":"file"}"#),
      .toggle(ToggleEvent(surface: "s1", id: "bar", open: true, item: "file")))
    expectNoDifference(
      try Self.event(#"{"ev":"toggle","sf":"s1","id":"menu","open":false}"#),
      .toggle(ToggleEvent(surface: "s1", id: "menu", open: false)))
  }

  @Test
  func `a terminal lists annotate among its features`() throws {
    let reply = try HelloReply(
      json: JSONValue(
        parsing: Array(
          #"{"r":"hello","v":1,"term":"tern","kinds":["col"],"features":["annotate","dock"]}"#
            .utf8)))

    #expect(reply.features == [.annotate, .dock])
    #expect(TerminalFeature.annotate.rawValue == "annotate")
  }

  @Test
  func `a node's outside action and an agent's waiting flag are props`() throws {
    let note = try Self.node(
      """
      {"id":"note","k":"col","p":{"role":"omp.btw.note.active",
        "actions":{"click":"btw-focus","menu":["btw-copy"],"hold":["btw-copy"],"outside":"btw-blur"}}}
      """)
    let card = try Self.node(
      """
      {"id":"agent.1","k":"col","p":{"role":"omp.tray.card","item":"agent",
        "status":"running","waiting":true,"acted":1790000000000}}
      """)

    #expect(
      note.props["actions"] == [
        "click": "btw-focus", "menu": ["btw-copy"], "hold": ["btw-copy"],
        "outside": "btw-blur",
      ])
    #expect(card.props["waiting"] == true)
    #expect(card.props["status"] == "running")
  }

  @Test
  func `a settings page reads with or without the caret its search field once carried`()
    throws
  {
    let old = try Self.node(
      #"{"id":"p","k":"prefs","p":{"title":"Settings","query":"th","cursor":2,"sections":[]}}"#
    )
    let new = try Self.node(
      """
      {"id":"p","k":"prefs","p":{"title":"Settings","query":"th","sections":[]},"c":[
        {"id":"p.search","k":"input","p":{"role":"omp.prefs.search","text":"th","cursor":2,
          "placeholder":"Search settings"}}]}
      """)

    #expect(old.props["cursor"] == 2)
    #expect(new.props["cursor"] == nil)
    #expect(new.children.map(\.id) == ["p.search"])
    #expect(new.children.first?.props["cursor"] == 2)
  }
}
