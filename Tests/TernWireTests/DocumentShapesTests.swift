import CustomDump
import TernWire
import Testing

/// The `doc` kind and the events that belong to it, as omp's `tsp.ts` (19.2.1) has them,
/// each read into the value that models it and written back to equal JSON: a document's
/// props, its comments and jump, the `change` with the document's new source, `comment`
/// in both forms, `uncomment` and `editing`; and the `features` event.
@Suite(.timeLimit(.minutes(1)))
struct DocumentShapesTests {
  /// A `doc` node as omp's plan review sends it.
  private static let planBody = """
    {"id":"layer/0/0/split/body/doc","k":"doc","p":{"role":"omp.plan.doc",
      "text":"# Plan\\n\\nShip it.\\n","edit":true,"comment":true,
      "comments":[{"id":"c1","quote":"Ship it","at":8,"note":"When?"},
                  {"id":"c2","quote":"Plan","note":"Name it."}],
      "jump":{"heading":1,"n":2}}}
    """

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

  @Test
  func `a doc's props read as its text, comments and jump, and write back`() throws {
    let json = try JSONValue(parsing: Array(Self.planBody.utf8))
    let node = try Node(json: json)

    #expect(node.json == json)
    #expect(node.kind == .doc)
    #expect(node.text == "# Plan\n\nShip it.\n")
    expectNoDifference(
      node.docProps,
      DocProps(
        text: "# Plan\n\nShip it.\n", edit: true, comment: true,
        comments: [
          DocComment(id: "c1", quote: "Ship it", at: 8, note: "When?"),
          DocComment(id: "c2", quote: "Plan", note: "Name it."),
        ],
        jump: DocJump(heading: 1, n: 2),
        otherFields: ["role": "omp.plan.doc"]))
    #expect(try node.docProps.map { try DocProps(json: $0.json) } == node.docProps)
  }

  @Test
  func `a doc with only text has no comments, jump or flags`() throws {
    let node = Node(id: "d", kind: .doc, props: ["text": "Hi"])

    expectNoDifference(node.docProps, DocProps(text: "Hi"))
    #expect(node.docProps?.comments.isEmpty == true)
    #expect(node.docProps?.json == ["text": "Hi"])
  }

  @Test
  func `only a doc has doc props, and a malformed comment leaves none`() {
    #expect(Node(id: "m", kind: .md, props: ["text": "Hi"]).docProps == nil)
    #expect(
      Node(id: "d", kind: .doc, props: ["comments": [["id": "c1"]]]).docProps == nil)
  }

  @Test
  func `a doc is a text kind`() {
    #expect(Kind.doc.isText)
    #expect(!Kind.reference.contains(.doc))
  }

  @Test
  func `a document edited in place changes with its full new source`() throws {
    let event = try Self.event(
      ##"{"ev":"change","sf":"s1","id":"doc","text":"# Plan\nShip it.\n"}"##)

    expectNoDifference(
      event, .change(ChangeEvent(surface: "s1", id: "doc", text: "# Plan\nShip it.\n")))
    guard case .change(let change) = event else {
      Issue.record("the event is a change")
      return
    }
    #expect(change.value == nil && change.picture == nil)
  }

  @Test
  func `a comment reads as a new one on a quote, or as a new note on a comment`() throws {
    expectNoDifference(
      try Self.event(
        #"{"ev":"comment","sf":"s1","id":"doc","quote":"Alpha","at":0,"note":"clarify"}"#),
      .comment(
        CommentEvent(
          surface: "s1", id: "doc", target: .quote("Alpha", at: 0), note: "clarify")))
    expectNoDifference(
      try Self.event(
        #"{"ev":"comment","sf":"s1","id":"doc","comment":"c1","note":"name the API"}"#),
      .comment(
        CommentEvent(
          surface: "s1", id: "doc", target: .existing("c1"), note: "name the API")))
  }

  @Test
  func `a comment with neither a quote nor a comment is malformed`() {
    #expect(throws: WireError.self) {
      try TerminalMessage(
        verb: "e", body: Array(#"{"ev":"comment","sf":"s1","id":"doc","note":"x"}"#.utf8))
    }
  }

  @Test
  func `an uncomment and the start and end of editing read`() throws {
    expectNoDifference(
      try Self.event(#"{"ev":"uncomment","sf":"s1","id":"doc","comment":"c1"}"#),
      .uncomment(UncommentEvent(surface: "s1", id: "doc", comment: "c1")))
    expectNoDifference(
      try Self.event(#"{"ev":"editing","sf":"s1","id":"doc","on":true}"#),
      .editing(EditingEvent(surface: "s1", id: "doc", on: true)))
    expectNoDifference(
      try Self.event(#"{"ev":"editing","sf":"s1","id":"doc","on":false}"#),
      .editing(EditingEvent(surface: "s1", id: "doc", on: false)))
  }

  @Test(arguments: [
    (
      #"{"ev":"features","features":["blobs","annotate"]}"#,
      Event.features(FeaturesEvent(features: [.blobs, .annotate]))
    ),
    (#"{"ev":"features","features":[]}"#, Event.features(FeaturesEvent(features: []))),
  ])
  func `the features event reads as the list that replaces the hello reply's`(
    body: String, expected: Event
  ) throws {
    expectNoDifference(try Self.event(body), expected)
  }

  @Test
  func `a features event with no features written is the empty list`() {
    #expect(
      Event.features(FeaturesEvent(features: [])).json
        == ["ev": "features", "features": []])
  }
}
