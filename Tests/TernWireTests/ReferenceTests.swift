import CustomDump
import TernWire
import Testing

/// The reference's examples (`protocol/*.md`), each read into the value it describes and
/// written back to equal JSON.
@Suite(.timeLimit(.minutes(1)))
struct ReferenceTests {
  /// Reads a program's message and checks that it writes back to equal JSON.
  private static func program(
    _ verb: String, _ body: String, parameters: [Parameter] = []
  ) throws -> ProgramMessage {
    let message = try ProgramMessage(
      verb: verb, parameters: parameters, body: Array(body.utf8))
    #expect(message.verb == verb)
    #expect(
      try JSONValue(parsing: message.encodedBody())
        == JSONValue(parsing: Array(body.utf8)))
    return message
  }

  /// Reads a terminal's message and checks that it writes back to equal JSON.
  private static func terminal(_ verb: String, _ body: String) throws -> TerminalMessage {
    let message = try TerminalMessage(verb: verb, body: Array(body.utf8))
    #expect(message.verb == verb)
    #expect(
      try JSONValue(parsing: message.encodedBody())
        == JSONValue(parsing: Array(body.utf8)))
    return message
  }

  @Test
  func `the hello query reads as the program and features it names`() throws {
    let message = try Self.program(
      "q",
      #"{"q":"hello","v":[1],"app":"omp","ver":"14.2.0","features":["edit","undo","send"]}"#
    )

    expectNoDifference(
      message,
      .query(
        .hello(
          HelloQuery(
            versions: [1], app: "omp", appVersion: "14.2.0",
            features: [.edit, .undo, .send]))))
  }

  @Test
  func `the hello reply reads as what the terminal draws and supports`() throws {
    let message = try Self.terminal(
      "r",
      #"""
      {"r":"hello","v":1,"term":"tern","ver":"0.4.3",
       "kinds":["col","row","card","section","rule","spacer","text","md","code","diff","ansi","math",
        "image","media","kv","stats","table","tree","json","badge","kbd","icon","spinner","shimmer","elapsed","progress",
        "rate","list","item","tabs","editor","input","button","status","seg","overlay","toast","rows","picker","prefs",
        "tool","checklist","agent","chart","meter","block","effort","select","switch","slider","field","otp",
        "buttons","avatar","avatars","breadcrumb","pager","empty","skeleton","calendar","date","menu","menubar",
        "nav","split","scroll","carousel","message","attachment","trace","stacktrace","suggestions","questions","el"],
       "features":["blobs","settle","adopt","dock","reduce-motion","aside","scroll","styles","flow","font"],
       "apc":65536,"credits":2,
       "cols":120,"cell":{"w":8,"h":17},"dark":true,"reduceMotion":false,"hour12":false}
      """#)

    expectNoDifference(
      message,
      .reply(
        .hello(
          HelloReply(
            version: 1, terminal: "tern", kinds: Kind.reference, terminalVersion: "0.4.3",
            features: [
              .blobs, .settle, .adopt, .dock, .reduceMotion, .aside, .scroll, .styles,
              .flow,
              .font,
            ],
            bodyLimit: 65_536, credits: 2, columns: 120,
            cell: CellSize(width: 8, height: 17),
            dark: true, reduceMotion: false, hour12: false))))
  }

  @Test
  func `the blobs query and its reply read as the ids they list`() throws {
    let query = try Self.program("q", #"{"q":"blobs","ids":["9f86d0…","2c26b4…"]}"#)
    let reply = try Self.terminal("r", #"{"r":"blobs","have":["9f86d0…"]}"#)

    expectNoDifference(query, .query(.blobs(BlobsQuery(ids: ["9f86d0…", "2c26b4…"]))))
    expectNoDifference(reply, .reply(.blobs(BlobsReply(have: ["9f86d0…"]))))
  }

  @Test
  func `the first frame of the documents example adds main and its subtree`() throws {
    let message = try Self.program(
      "f",
      #"""
      {"sf":"s1","s":1,"ops":[["add","main","s1",null,{"id":"main","k":"col","c":[
          {"id":"m1","k":"md","p":{"text":"Checking the build"}},
          {"id":"t9","k":"card","p":{"head":"cargo check","status":"running","collapsible":true,"collapsed":true},"c":[
            {"id":"o9","k":"code","p":{"lang":"text","text":"Checking stencil-term v0.1.0\n    Finished dev profile in 4.2s"}}]},
          {"id":"w1","k":"shimmer","p":{"text":"Working"}}]}]]}
      """#)

    let main = Node(
      id: "main", kind: .col,
      children: [
        Node(id: "m1", kind: .md, props: ["text": "Checking the build"]),
        Node(
          id: "t9", kind: "card",
          props: [
            "head": "cargo check", "status": "running", "collapsible": true,
            "collapsed": true,
          ],
          children: [
            Node(
              id: "o9", kind: .code,
              props: [
                "lang": "text",
                "text": "Checking stencil-term v0.1.0\n    Finished dev profile in 4.2s",
              ])
          ]),
        Node(id: "w1", kind: .shimmer, props: ["text": "Working"]),
      ])
    expectNoDifference(
      message,
      .frame(
        Frame(
          surface: "s1", sequence: 1,
          operations: [.add(id: "main", parent: "s1", before: nil, node: main)])))
    #expect(main.children.map(\.text) == ["Checking the build", nil, "Working"])
  }

  @Test
  func `the second frame of the documents example appends, sets, deletes and adds`()
    throws
  {
    let message = try Self.program(
      "f",
      #"""
      {"sf":"s1","s":2,"ops":[
          ["text","m1","append",", then the tests."],
          ["set","t9",{"status":"done","collapsed":false}],
          ["del","w1"],
          ["add","m2","main",null,{"id":"m2","k":"md","p":{"text":"All **42** tests pass."}}]]}
      """#)

    expectNoDifference(
      message,
      .frame(
        Frame(
          surface: "s1", sequence: 2,
          operations: [
            .text(id: "m1", mode: .append, text: ", then the tests."),
            .set(id: "t9", props: ["status": "done", "collapsed": false]),
            .delete(id: "w1"),
            .add(
              id: "m2", parent: "main", before: nil,
              node: Node(id: "m2", kind: .md, props: ["text": "All **42** tests pass."])),
          ])))
  }

  @Test
  func `the transport example's frame streams text and settles a card`() throws {
    let message = try Self.program(
      "f",
      #"{"sf":"s1","s":812,"ops":[["text","a41","append"," and then the parser"],["set","t9",{"tone":"success","status":"done"}]]}"#
    )

    expectNoDifference(
      message,
      .frame(
        Frame(
          surface: "s1", sequence: 812,
          operations: [
            .text(id: "a41", mode: .append, text: " and then the parser"),
            .set(id: "t9", props: ["tone": "success", "status": "done"]),
          ])))
  }

  @Test
  func `every frame operation of the table reads into its case`() throws {
    let message = try Self.program(
      "f",
      #"""
      {"sf":"s1","s":3,"ops":[
        ["add","n","main","m1",{"id":"n","k":"text"}],
        ["set","n",{"tone":null}],
        ["text","n","replace","x"],
        ["splice","n",1,2,"yz"],
        ["move","n","dock",null],
        ["del","n"],
        ["settle","t9"],
        ["focus","composer"],
        ["focus",null],
        ["reveal","r","start"],
        ["scroll","log","page-down"],
        ["suspend"],
        ["resume"]]}
      """#)

    expectNoDifference(
      message,
      .frame(
        Frame(
          surface: "s1", sequence: 3,
          operations: [
            .add(id: "n", parent: "main", before: "m1", node: Node(id: "n", kind: .text)),
            .set(id: "n", props: ["tone": nil]),
            .text(id: "n", mode: .replace, text: "x"),
            .splice(id: "n", at: 1, delete: 2, text: "yz"),
            .move(id: "n", parent: "dock", before: nil),
            .delete(id: "n"),
            .settle(id: "t9"),
            .focus(id: "composer"),
            .focus(id: nil),
            .reveal(id: "r", position: .start),
            .scroll(id: "log", by: .pageDown),
            .suspend,
            .resume,
          ])))
  }

  @Test
  func `the surface examples open, style and close surfaces`() throws {
    expectNoDifference(
      try Self.program("o", #"{"id":"pick","mode":"flow","font":"sans"}"#),
      .open(Open(id: "pick", mode: .flow, font: .sans)))
    expectNoDifference(
      try Self.program("o", #"{"id":"ls","mode":"flow","listen":false}"#),
      .open(Open(id: "ls", mode: .flow, listen: false)))
    expectNoDifference(
      try Self.program(
        "o", #"{"id":"app","mode":"screen","title":"Deploys","font":"sans"}"#),
      .open(Open(id: "app", mode: .screen, title: "Deploys", font: .sans)))
    expectNoDifference(
      try Self.program(
        "s", #"{"sf":"ls","name":"main","css":".size{text-align:right}"}"#),
      .stylesheet(Stylesheet(surface: "ls", name: "main", css: ".size{text-align:right}"))
    )
    expectNoDifference(
      try Self.program("x", #"{"id":"pick","keep":true}"#),
      .close(Close(id: "pick", keep: true)))
  }

  @Test
  func `a blob reads its mime and its bytes and writes them back as base64`() throws {
    let message = try ProgramMessage(
      verb: "b", parameters: [Parameter(key: "mime", value: "image/png")],
      body: Array("iVBORw0KGgo=".utf8))

    expectNoDifference(
      message,
      .blob(
        Blob(mime: "image/png", bytes: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])))
    #expect(message.parameters == [Parameter(key: "mime", value: "image/png")])
    #expect(message.encodedBody() == Array("iVBORw0KGgo=".utf8))
  }

  @Test(arguments: [
    (
      #"{"ev":"ack","sf":"pick","s":1}"#,
      Event.ack(AckEvent(surface: "pick", sequence: 1))
    ),
    (
      #"{"ev":"resize","sf":"s1","cols":120,"cell":{"w":8,"h":17},"visible":true}"#,
      .resize(
        ResizeEvent(
          surface: "s1", columns: 120, cell: CellSize(width: 8, height: 17), visible: true
        ))
    ),
    (#"{"ev":"theme","dark":true}"#, .theme(ThemeEvent(dark: true))),
    (#"{"ev":"motion","reduce":true}"#, .motion(MotionEvent(reduce: true))),
    (
      #"{"ev":"visible","sf":"s1","visible":false}"#,
      .visible(VisibleEvent(surface: "s1", visible: false))
    ),
    (
      #"{"ev":"toggle","sf":"s1","id":"t9","collapsed":false,"key":"build"}"#,
      .toggle(ToggleEvent(surface: "s1", id: "t9", collapsed: false, key: "build"))
    ),
    (
      #"{"ev":"toggle","sf":"s1","id":"bar","item":"file","open":true}"#,
      .toggle(ToggleEvent(surface: "s1", id: "bar", open: true, item: "file"))
    ),
    (
      #"{"ev":"select","sf":"s1","id":"list","item":"row-2"}"#,
      .select(ItemEvent(surface: "s1", id: "list", item: "row-2"))
    ),
    (
      #"{"ev":"select","sf":"s1","id":"st","item":3}"#,
      .select(ItemEvent(surface: "s1", id: "st", item: 3))
    ),
    (
      #"{"ev":"activate","sf":"s1","id":"list","item":"row-2","values":{"size":"l"}}"#,
      .activate(
        ItemEvent(surface: "s1", id: "list", item: "row-2", values: ["size": "l"]))
    ),
    (
      #"{"ev":"action","sf":"pick","id":"go","act":"submit","values":{"size":"l","notify":true,"tags":["a","c"]}}"#,
      .action(
        ActionEvent(
          surface: "pick", id: "go", act: "submit",
          values: ["size": "l", "notify": true, "tags": ["a", "c"]]))
    ),
    (
      #"{"ev":"action","sf":"s1","id":"menu","act":"wrap","item":"view","mods":["shift"],"checked":true,"value":{"col":"name","dir":"asc"}}"#,
      .action(
        ActionEvent(
          surface: "s1", id: "menu", act: "wrap", value: ["col": "name", "dir": "asc"],
          item: "view", modifiers: ["shift"], checked: true))
    ),
    (
      #"{"ev":"change","sf":"pick","id":"l.r","value":"l","checked":true,"name":"size","values":{"size":"l"}}"#,
      .change(
        ChangeEvent(
          surface: "pick", id: "l.r", value: "l", checked: true, name: "size",
          values: ["size": "l"]))
    ),
    (
      #"{"ev":"change","sf":"s1","id":"prefs","item":"theme","value":null}"#,
      .change(ChangeEvent(surface: "s1", id: "prefs", value: .null, item: "theme"))
    ),
    (
      #"{"ev":"change","sf":"s1","id":"msg","value":"+1","on":true}"#,
      .change(ChangeEvent(surface: "s1", id: "msg", value: "+1", on: true))
    ),
    (
      #"{"ev":"focus","sf":"s1","id":"composer"}"#,
      .focus(NodeEvent(surface: "s1", id: "composer"))
    ),
    (
      #"{"ev":"edit","sf":"s1","id":"composer","from":2,"to":5,"text":"é","cursor":3,"len":12}"#,
      .edit(
        EditEvent(
          surface: "s1", id: "composer", from: 2, to: 5, text: "é", cursor: 3, length: 12)
      )
    ),
    (
      #"{"ev":"undo","sf":"s1","id":"composer"}"#,
      .undo(NodeEvent(surface: "s1", id: "composer"))
    ),
    (
      #"{"ev":"send","sf":"s1","id":"composer","text":"one\ntwo"}"#,
      .send(SendEvent(surface: "s1", id: "composer", text: "one\ntwo"))
    ),
    (
      #"{"ev":"error","sf":"s1","s":2,"op":1,"msg":"unknown id t7"}"#,
      .error(
        ErrorEvent(surface: "s1", sequence: 2, operation: 1, message: "unknown id t7"))
    ),
    (
      #"{"ev":"error","msg":"malformed q body: …"}"#,
      .error(ErrorEvent(message: "malformed q body: …"))
    ),
    (
      #"{"ev":"error","msg":"chunked f message c=k7 dropped: interrupted"}"#,
      .error(ErrorEvent(message: "chunked f message c=k7 dropped: interrupted"))
    ),
    (
      #"{"ev":"error","sf":"s1","sheet":"main","msg":"3:7: unknown property"}"#,
      .error(ErrorEvent(surface: "s1", sheet: "main", message: "3:7: unknown property"))
    ),
    (
      #"{"ev":"error","sf":"s1","id":"x","msg":"unknown tag blink"}"#,
      .error(ErrorEvent(surface: "s1", id: "x", message: "unknown tag blink"))
    ),
    (#"{"ev":"gone","ids":["s1"]}"#, .gone(GoneEvent(ids: ["s1"]))),
    (
      #"{"ev":"gone","sf":"s1","ids":["s1"]}"#,
      .gone(GoneEvent(surface: "s1", ids: ["s1"]))
    ),
  ])
  func `each event of the input page reads into its case`(body: String, expected: Event)
    throws
  {
    expectNoDifference(try Self.terminal("e", body), .event(expected))
  }
}
