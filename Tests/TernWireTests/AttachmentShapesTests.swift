import CustomDump
import TernWire
import Testing

/// The `attachment` kind as omp's `tsp.ts` (19.4.1) has it: its props and its list of
/// actions, each read into the value that models it and written back to equal JSON, and
/// the `action` event a click on its buttons sends.
@Suite(.timeLimit(.minutes(1)))
struct AttachmentShapesTests {
  /// A failed upload chip with every prop the reference names, and one of its own.
  private static let body = """
    {"id":"main.report","k":"attachment","p":{"name":"report.pdf","variant":"tile",
      "ext":".pdf","mime":"application/pdf","size":2400000,"meta":"Signed","blob":"ab12",
      "href":"https://example.com/r","path":"r.pdf","state":"error","progress":0.62,
      "error":"Too large","removable":true,
      "actions":[{"act":"download","icon":"download","title":"Save"},{"act":"share"}],
      "role":"omp.read"}}
    """

  private static func node(_ body: String) throws -> Node {
    try Node(json: JSONValue(parsing: Array(body.utf8)))
  }

  @Test
  func `an attachment's props read as its look, state and actions, and write back`()
    throws
  {
    let json = try JSONValue(parsing: Array(Self.body.utf8))
    let node = try Node(json: json)

    #expect(node.json == json)
    expectNoDifference(
      node.attachmentProps,
      AttachmentProps(
        name: "report.pdf", variant: .tile, ext: ".pdf", mime: "application/pdf",
        size: 2_400_000, meta: "Signed", blob: "ab12", href: "https://example.com/r",
        path: "r.pdf", state: .error, progress: 0.62, error: "Too large", removable: true,
        actions: [
          AttachmentAction(act: "download", icon: "download", title: "Save"),
          AttachmentAction(act: "share"),
        ],
        otherFields: ["role": "omp.read"]))
    #expect(
      try node.attachmentProps.map { try AttachmentProps(json: $0.json) }
        == node.attachmentProps)
    #expect(node.attachmentProps?.json == .object(node.props))
  }

  @Test
  func `a name alone is an idle chip with no actions`() throws {
    let node = Node(id: "a", kind: .attachment, props: ["name": "x.csv"])

    expectNoDifference(node.attachmentProps, AttachmentProps(name: "x.csv"))
    #expect(node.attachmentProps?.actions.isEmpty == true)
    #expect(node.attachmentProps?.state?.isBusy != true)
    #expect(node.attachmentProps?.json == ["name": "x.csv"])
  }

  @Test
  func `a node of another kind has no attachment props`() {
    #expect(Node(id: "a", kind: .col, props: ["name": "x"]).attachmentProps == nil)
  }

  @Test
  func `a value of another type or an unknown variant or state is kept, never fatal`()
    throws
  {
    let body = """
      {"id":"a","k":"attachment","p":{"name":7,"variant":"banner","state":"queued",
        "size":"big","progress":null,"removable":"yes","actions":"none","ext":"zip"}}
      """
    let json = try JSONValue(parsing: Array(body.utf8))
    let node = try Node(json: json)
    let props = try #require(node.attachmentProps)

    #expect(props.name == nil)
    #expect(props.variant == nil)
    #expect(props.state == nil)
    #expect(props.size == nil)
    #expect(props.removable == nil)
    #expect(props.actions.isEmpty)
    #expect(props.ext == "zip")
    #expect(props.json == node.json.objectProps)
  }

  @Test
  func `an element of the action list that is no action is left out`() throws {
    let node = try Self.node(
      """
      {"id":"a","k":"attachment","p":{"name":"x","actions":[3,{"icon":"x"},{"act":"open"}]}}
      """)

    expectNoDifference(
      node.attachmentProps?.actions, [AttachmentAction(act: "open")])
  }

  @Test
  func `an empty action list and a whole number write back as they came, 1.0 as 1`()
    throws
  {
    let body = """
      {"id":"a","k":"attachment","p":{"name":"x","actions":[],"progress":1,"size":0}}
      """
    let json = try JSONValue(parsing: Array(body.utf8))
    let node = try Node(json: json)

    #expect(node.attachmentProps?.progress == 1)
    #expect(node.attachmentProps?.size == 0)
    #expect(node.attachmentProps?.json == .object(node.props))
  }

  @Test
  func `a number written with a fraction part of zero is written back as a whole one`()
    throws
  {
    let json = try JSONValue(
      parsing: Array(
        #"{"id":"a","k":"attachment","p":{"name":"x","progress":1.0,"size":2.0}}"#.utf8))
    let props = try #require(try Node(json: json).attachmentProps)

    #expect(props.progress == 1)
    #expect(props.size == 2)
    #expect(
      props.json == .object(["name": "x", "progress": 1, "size": 2]))
  }

  @Test
  func `the upload states say which are busy`() {
    #expect(
      [AttachmentState.idle, .uploading, .processing, .error, .done].map(\.isBusy)
        == [false, true, true, false, false])
  }

  @Test
  func `a click on an attachment's button is an action event with its act`() throws {
    let body = #"{"ev":"action","sf":"s1","id":"main.report","act":"remove"}"#
    let message = try TerminalMessage(verb: "e", body: Array(body.utf8))

    #expect(
      try JSONValue(parsing: message.encodedBody())
        == JSONValue(parsing: Array(body.utf8)))
    guard case .event(.action(let event)) = message else {
      Issue.record("an `e` message with `ev` `action` is an action event")
      return
    }
    #expect(event.id == "main.report")
    #expect(event.act == "remove")
  }
}

extension JSONValue {
  /// The `p` object of a node's JSON.
  fileprivate var objectProps: JSONValue {
    guard case .object(let fields) = self, let props = fields["p"] else {
      return .null
    }
    return props
  }
}
