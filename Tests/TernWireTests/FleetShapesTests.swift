import CustomDump
import TernWire
import Testing

/// The transcript and fleet shapes of omp's `tsp.ts` (19.4.1), each read into the value
/// that models it and written back to equal JSON: `at`, `interrupted` and a tool's
/// `access`, an `md` node's fleet marks, `actions.swipe`, the tray's `hub`, the tape and
/// its lanes and spans, the composer's addressee, a sent row and an agent's `open` and
/// `reveal`. The reference does not describe them, so `tsp.ts` is the source.
@Suite(.timeLimit(.minutes(1)))
struct FleetShapesTests {
  private static func json(_ body: String) throws -> JSONValue {
    try JSONValue(parsing: Array(body.utf8))
  }

  /// Reads a node and checks that it writes back to equal JSON.
  private static func node(_ body: String) throws -> Node {
    let json = try JSONValue(parsing: Array(body.utf8))
    let node = try Node(json: json)
    #expect(node.json == json)
    return node
  }

  @Test
  func `a transcript block's start, interruption and a tool's access are props`() throws {
    let reply = try Self.node(
      #"{"id":"a","k":"col","p":{"role":"omp.assistant","at":1790000000123,"interrupted":true}}"#
    )
    #expect(reply.at == 1_790_000_000_123)
    #expect(reply.interrupted == true)
    #expect(reply.toolAccess == nil)

    let tool = try Self.node(
      #"{"id":"t","k":"tool","p":{"status":"done","at":1790000000000,"access":"write"}}"#)
    #expect(tool.at == 1_790_000_000_000)
    #expect(tool.toolAccess == .write)
    #expect(tool.interrupted == nil)

    let plain = try Self.node(#"{"id":"p","k":"col","p":{"role":"omp.assistant"}}"#)
    #expect(plain.at == nil)
    #expect(plain.interrupted == nil)
  }

  @Test(arguments: [
    (#"{"access":"read"}"#, ToolAccess.read),
    (#"{"access":"write"}"#, ToolAccess.write),
    (#"{"access":"execute"}"#, ToolAccess.execute),
  ])
  func `a tool's access is one of the three works`(props: String, expected: ToolAccess)
    throws
  {
    let node = try Self.node(#"{"id":"t","k":"tool","p":\#(props)}"#)
    #expect(node.toolAccess == expected)
  }

  @Test
  func `a prop of another type, or an access the reference does not name, is absent`()
    throws
  {
    let node = try Self.node(
      #"{"id":"t","k":"tool","p":{"at":"soon","interrupted":"yes","access":"delete"}}"#)
    #expect(node.at == nil)
    #expect(node.interrupted == nil)
    #expect(node.toolAccess == nil)
    let other = try Self.node(
      #"{"id":"t","k":"tool","p":{"access":7,"actions":{"swipe":"left"}}}"#)
    #expect(other.toolAccess == nil)
    #expect(other.swipe == nil)
  }

  @Test
  func `an md node's marks are strings and spans, a fleet mark names its item`() throws {
    let node = try Self.node(
      """
      {"id":"m","k":"md","p":{"text":"UxDialogs is editing; bg_4 failed.","marks":[\
      {"t":"UxDialogs","href":"agent://UxDialogs","status":"running"},\
      {"t":"bg_4","href":"job://bg_4","status":"failed"},\
      "review",{"t":"@ada","s":"accent","fx":"pulse"},{"s":"code"},7]}}
      """)
    expectNoDifference(
      node.markdownMarks,
      [
        TextMark("UxDialogs", href: "agent://UxDialogs", status: .running),
        TextMark("bg_4", href: "job://bg_4", status: .failed),
        TextMark("review"),
        TextMark("@ada", style: "accent", otherFields: ["fx": "pulse"]),
      ])
    #expect(
      node.markdownMarks.map(\.fleetItem) == [
        FleetItem(kind: .agent, id: "UxDialogs"), FleetItem(kind: .job, id: "bg_4"), nil,
        nil,
      ])
    #expect(node.markdownMarks[0].fleetItem?.href == "agent://UxDialogs")
  }

  @Test
  func `a mark written back is a string when it has nothing but its text`() throws {
    #expect(TextMark("review").json == "review")
    #expect(try TextMark(json: Self.json(#"{"t":"review"}"#)).json == "review")
    let span = try TextMark(
      json: Self.json(#"{"t":"x","status":"done","href":"agent://x","n":1}"#))
    #expect(try TextMark(json: span.json) == span)
    // A state the reference does not name stays as it arrived.
    let odd = try TextMark(json: Self.json(#"{"t":"x","status":"paused"}"#))
    #expect(odd.status == nil)
    #expect(odd.json == (try Self.json(#"{"t":"x","status":"paused"}"#)))
  }

  @Test(arguments: [
    "agent://", "job://", "agent:/x", "https://example.com/agent://x", "mesh://x",
  ])
  func `a link that is not a fleet item's address names none`(href: String) {
    #expect(FleetItem(href: href) == nil)
  }

  @Test
  func `an address with a path is the id after the scheme`() {
    #expect(FleetItem(href: "agent://12/Ux") == FleetItem(kind: .agent, id: "12/Ux"))
  }

  @Test
  func `a swipe names an action for each side it throws to`() throws {
    let node = try Self.node(
      #"{"id":"r","k":"row","p":{"actions":{"swipe":{"left":"dismiss","up":"pin=1","tilt":3}}}}"#
    )
    let misplaced = try Self.node(
      #"{"id":"r","k":"row","p":{"swipe":{"left":"dismiss"}}}"#)
    #expect(misplaced.swipe == nil)
    expectNoDifference(
      node.swipe,
      Swipe(left: "dismiss", up: "pin=1", otherFields: ["tilt": 3]))
    let json = try JSONValue(parsing: Array(#"{"left":"a","down":"b"}"#.utf8))
    #expect(try Swipe(json: json).json == json)
    #expect(try Swipe(json: json).right == nil)
  }

  @Test
  func `the tray's hub flag is read from the tray alone`() throws {
    let tray = try Self.node(#"{"id":"t","k":"col","p":{"role":"omp.tray","hub":true}}"#)
    expectNoDifference(
      tray.trayProps, TrayProps(hub: true, otherFields: ["role": "omp.tray"]))
    let other = try Self.node(#"{"id":"t","k":"col","p":{"role":"omp.tape","hub":true}}"#)
    #expect(other.trayProps == nil)
    let bare = try Self.node(#"{"id":"t","k":"col","p":{"role":"omp.tray"}}"#)
    #expect(bare.trayProps?.hub == nil)
  }

  @Test
  func `a tape, its lanes and their spans read with every prop the reference names`()
    throws
  {
    let tape = try Self.node(
      """
      {"id":"tape","k":"col","p":{"role":"omp.tape","start":1790000000000,\
      "now":1790000360500,"follow":true},"c":[\
      {"id":"l1","k":"col","p":{"role":"omp.tape.lane","ref":"UxDialogs",\
      "name":"UxDialogs","kind":"agent","status":"running","meta":"6m 08s · $0.34"},"c":[\
      {"id":"s1","k":"row","p":{"role":"omp.tape.span","t0":1790000000000,\
      "t1":1790000010000,"state":"ok","label":"Edit dialog.css",\
      "target":{"kind":"file","value":"src/dialog.css","line":12},"tool":"edit"}},\
      {"id":"s2","k":"row","p":{"role":"omp.tape.span","t0":1790000020000,\
      "state":"run","label":"bg_4 ran","target":{"kind":"job","value":"bg_4"}}}]}]}
      """)
    expectNoDifference(
      tape.tapeProps,
      TapeProps(
        start: 1_790_000_000_000, now: 1_790_000_360_500, follow: true,
        otherFields: ["role": "omp.tape"]))
    let lane = try #require(tape.children.first)
    expectNoDifference(
      lane.tapeLaneProps,
      TapeLaneProps(
        ref: "UxDialogs", name: "UxDialogs", kind: .agent, status: .running,
        meta: "6m 08s · $0.34", otherFields: ["role": "omp.tape.lane"]))
    let spans = lane.children.compactMap(\.tapeSpanProps)
    expectNoDifference(
      spans,
      [
        TapeSpanProps(
          start: 1_790_000_000_000, end: 1_790_000_010_000, state: .ok,
          label: "Edit dialog.css",
          target: FleetTarget(kind: .file, value: "src/dialog.css", line: 12),
          tool: "edit", otherFields: ["role": "omp.tape.span"]),
        TapeSpanProps(
          start: 1_790_000_020_000, state: .run, label: "bg_4 ran",
          target: FleetTarget(kind: .job, value: "bg_4"),
          otherFields: ["role": "omp.tape.span"]),
      ])
    #expect(spans[1].end == nil)
    #expect(tape.tapeLaneProps == nil)
    #expect(lane.tapeProps == nil)
    for props in spans {
      #expect(try TapeSpanProps(json: props.json) == props)
    }
  }

  @Test
  func `a span's target that the reference does not describe is absent, kept as it came`()
    throws
  {
    let span = try Self.node(
      """
      {"id":"s","k":"row","p":{"role":"omp.tape.span","state":"err",\
      "target":{"kind":"gist","value":"x"},"t0":1.5}}
      """)
    #expect(span.tapeSpanProps?.target == nil)
    #expect(span.tapeSpanProps?.state == .err)
    #expect(span.tapeSpanProps?.start == 1.5)
    #expect(span.tapeSpanProps?.json == .object(span.props))
  }

  @Test
  func `the composer's addressee and a sent row name their agent`() throws {
    let to = try Self.node(
      """
      {"id":"to","k":"row","p":{"role":"omp.composer.to","ref":"UxDialogs",\
      "status":"stopped","title":"Sending to UxDialogs"},"c":[\
      {"id":"n","k":"text","p":{"role":"omp.composer.to.name","text":"UxDialogs"}}]}
      """)
    expectNoDifference(
      to.composerToProps,
      ComposerToProps(
        ref: "UxDialogs", status: .stopped,
        otherFields: ["role": "omp.composer.to", "title": "Sending to UxDialogs"]))
    #expect(to.fleetSentProps == nil)
    let sent = try Self.node(
      #"{"id":"s","k":"row","p":{"role":"omp.fleet.sent","ref":"UxDialogs","gap":"xs"}}"#)
    expectNoDifference(
      sent.fleetSentProps,
      FleetSentProps(
        ref: "UxDialogs", otherFields: ["role": "omp.fleet.sent", "gap": "xs"]))
    #expect(sent.composerToProps == nil)
  }

  @Test
  func `an agent unfolded as a thread says so, and asks to be revealed`() throws {
    let agent = try Self.node(
      #"{"id":"a","k":"agent","p":{"name":"UxDialogs","status":"running","open":true,"reveal":3}}"#
    )
    expectNoDifference(
      agent.agentThreadProps,
      AgentThreadProps(
        open: true, reveal: 3, otherFields: ["name": "UxDialogs", "status": "running"]))
    let closed = try Self.node(#"{"id":"a","k":"agent","p":{"name":"x","open":"yes"}}"#)
    #expect(closed.agentThreadProps?.open == nil)
    let card = try Self.node(#"{"id":"c","k":"card","p":{"open":true}}"#)
    #expect(card.agentThreadProps == nil)
  }

  @Test(arguments: TrayStatus.allCases)
  func `each state of a fleet item is read by its name`(status: TrayStatus) throws {
    let to = try Self.node(
      #"{"id":"to","k":"row","p":{"role":"omp.composer.to","status":"\#(status.rawValue)"}}"#
    )
    #expect(to.composerToProps?.status == status)
  }
}
