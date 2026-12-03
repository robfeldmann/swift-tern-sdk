import TernWire
import Testing

/// The events and framing that the Python and Go SDKs' tests pin, fed as the terminal and
/// the program send them: an `e` message through `TerminalMessage`, a program's stream
/// through `ProgramStreamDecoder`.
///
/// The Swift wire requires `sf` on an event about a surface but `resize` and `visible`, so
/// the tests that read the payload add `"sf":"s1"` to a port's text and say so. A port's
/// text without it, and an event with a field that does not fit, are kept whole as an
/// event this package does not read (`.other`): the TypeScript SDK keeps an event with a
/// missing field raw, and the Rust SDK one with a field of the wrong type, where the
/// Python SDK drops the field and keeps the rest typed.
@Suite(.timeLimit(.minutes(1)))
struct PythonPortTests {
  /// The event `text` is, read through `TerminalMessage` as an `e` message.
  private static func event(_ text: String) throws -> Event {
    guard case .event(let event) = try TerminalMessage(verb: "e", body: Array(text.utf8))
    else {
      Issue.record("an `e` message is an event")
      return .other([:])
    }
    return event
  }

  /// `text` with `"sf":"s1"` added as the first field.
  private static func surfaced(_ text: String) -> String {
    "{\"sf\":\"s1\"," + text.dropFirst()
  }

  private static func surfacedEvent(_ text: String) throws -> Event {
    try event(surfaced(text))
  }

  /// Reads `text` as an `e` message and checks that its event is `.other` holding the
  /// object as it arrived.
  private static func expectKept(
    _ text: String, sourceLocation: SourceLocation = #_sourceLocation
  ) throws {
    guard case .other(let fields) = try event(text) else {
      Issue.record(
        "an event whose fields do not fit is kept as `.other`: \(text)",
        sourceLocation: sourceLocation)
      return
    }
    #expect(
      try JSONValue.object(fields) == json(text), sourceLocation: sourceLocation)
  }

  private static func json(_ text: String) throws -> JSONValue {
    try JSONValue(parsing: Array(text.utf8))
  }

  private static func toggle(_ text: String) throws -> ToggleEvent? {
    guard case .toggle(let event) = try surfacedEvent(text) else {
      return nil
    }
    return event
  }

  private static func action(_ text: String) throws -> ActionEvent? {
    guard case .action(let event) = try surfacedEvent(text) else {
      return nil
    }
    return event
  }

  private static func change(_ text: String) throws -> ChangeEvent? {
    guard case .change(let event) = try surfacedEvent(text) else {
      return nil
    }
    return event
  }

  private static func comment(_ text: String) throws -> CommentEvent? {
    guard case .comment(let event) = try surfacedEvent(text) else {
      return nil
    }
    return event
  }

  private static func uncomment(_ text: String) throws -> UncommentEvent? {
    guard case .uncomment(let event) = try surfacedEvent(text) else {
      return nil
    }
    return event
  }

  private static func editing(_ text: String) throws -> EditingEvent? {
    guard case .editing(let event) = try surfacedEvent(text) else {
      return nil
    }
    return event
  }

  private static func selected(_ text: String) throws -> ItemEvent? {
    guard case .select(let event) = try surfacedEvent(text) else {
      return nil
    }
    return event
  }

  private static func activated(_ text: String) throws -> ItemEvent? {
    guard case .activate(let event) = try surfacedEvent(text) else {
      return nil
    }
    return event
  }

  // MARK: - Go: TestEventsCarryNewKindsPayloads

  @Test
  func `the events of the new kinds carry their payloads`() throws {
    for text in [
      #"{"ev":"toggle","id":"bar","item":"file","open":true}"#,
      #"{"ev":"toggle","id":"d","collapsed":true}"#,
      #"{"ev":"action","id":"m","act":"follow","checked":true}"#,
      #"{"ev":"change","id":"s","value":true}"#,
      #"{"ev":"change","id":"m","value":"♥","on":true}"#,
      #"{"ev":"comment","id":"d","quote":"A","at":2,"note":"why?"}"#,
      #"{"ev":"select","id":"st","item":3}"#,
    ] {
      try Self.expectKept(text)
    }

    let bar = try #require(
      try Self.toggle(#"{"ev":"toggle","id":"bar","item":"file","open":true}"#))
    #expect(bar.open == true && bar.item == "file" && bar.collapsed == nil)

    let date = try #require(
      try Self.toggle(#"{"ev":"toggle","id":"d","collapsed":true}"#))
    #expect(date.collapsed == true && date.open == nil)

    let check = try #require(
      try Self.action(#"{"ev":"action","id":"m","act":"follow","checked":true}"#))
    #expect(check.checked == true && check.value == nil)

    let sort = try #require(
      try Self.action(
        #"{"ev":"action","id":"t","act":"sort","value":{"col":"age","dir":"asc"}}"#))
    #expect(try sort.value == (Self.json(#"{"col":"age","dir":"asc"}"#)))

    let bar2 = try #require(
      try Self.action(#"{"ev":"action","id":"t","act":"restart","value":["a","b"]}"#))
    #expect(try bar2.value == (Self.json(#"["a","b"]"#)))

    let focus = try #require(
      try Self.action(#"{"ev":"action","id":"o","act":"focus","value":2}"#))
    #expect(try focus.value == (Self.json("2")))

    let submit = try #require(
      try Self.action(
        #"{"ev":"action","id":"q","act":"submit","value":{"db":"pg","tags":["a"]}}"#))
    #expect(try submit.value == (Self.json(#"{"db":"pg","tags":["a"]}"#)))

    let next = try #require(
      try Self.action(#"{"ev":"action","id":"q","act":"next","item":"db"}"#))
    #expect(next.item == "db")

    let changes: [(body: String, value: String)] = [
      (#"{"ev":"change","id":"s","value":true}"#, "true"),
      (#"{"ev":"change","id":"s","value":0.6}"#, "0.6"),
      (#"{"ev":"change","id":"s","value":"haiku"}"#, "\"haiku\""),
      (#"{"ev":"change","id":"s","value":[0.3,0.7]}"#, "[0.3,0.7]"),
    ]
    for (body, value) in changes {
      let change = try #require(try Self.change(body))
      #expect(try change.value == (Self.json(value)))
    }

    let reaction = try #require(
      try Self.change(#"{"ev":"change","id":"m","value":"♥","on":true}"#))
    #expect(try reaction.on == true && reaction.value == (Self.json("\"♥\"")))

    let answer = try #require(
      try Self.change(#"{"ev":"change","id":"q","item":"db","value":["pg"]}"#))
    #expect(answer.item == "db")

    let docChange = try #require(
      try Self.change(##"{"ev":"change","id":"d","text":"# A"}"##))
    #expect(docChange.text == "# A" && docChange.value == nil)

    let docComment = try #require(
      try Self.comment(#"{"ev":"comment","id":"d","quote":"A","at":2,"note":"why?"}"#))
    #expect(docComment.target == .quote("A", at: 2) && docComment.note == "why?")

    let edited = try #require(
      try Self.comment(#"{"ev":"comment","id":"d","comment":"c1","note":"ok"}"#))
    #expect(edited.target == .existing("c1") && edited.note == "ok")

    let removed = try #require(
      try Self.uncomment(#"{"ev":"uncomment","id":"d","comment":"c1"}"#))
    #expect(removed.comment == "c1")

    let editingOn = try #require(
      try Self.editing(#"{"ev":"editing","id":"d","on":true}"#))
    #expect(editingOn.on == true)

    // The Go SDK turns a numeric item into the string "3"; the Swift wire keeps the JSON
    // number as it arrived.
    let stack = try #require(try Self.selected(#"{"ev":"select","id":"st","item":3}"#))
    #expect(try stack.item == (Self.json("3")))

    // The Go SDK reads a numeric item as "0"; the Swift wire keeps the JSON number.
    let opened = try #require(
      try Self.activated(#"{"ev":"activate","id":"st","item":0}"#))
    #expect(try opened.item == (Self.json("0")))

    let list = try #require(
      try Self.selected(#"{"ev":"select","id":"l","item":"main.l.a"}"#))
    #expect(list.item == "main.l.a" && list.id == "l")

    // The Go SDK calls an object item unknown. The Swift wire keeps it as the item's JSON.
    let object = try #require(try Self.selected(#"{"ev":"select","id":"x","item":{}}"#))
    #expect(try object.item == (Self.json("{}")))
  }

  // MARK: - Python: test_design_kinds.test_action_events_carry_the_row_item

  @Test
  func `an action event carries the row item it names`() throws {
    let text = #"{"ev":"action","id":"main.t","act":"approve","item":"r1"}"#

    try Self.expectKept(text)

    let action = try #require(try Self.action(text))
    #expect(action.act == "approve" && action.item == "r1")
  }

  // MARK: - Python: test_wire.test_doc_events_are_typed

  @Test
  func `doc events are typed and carry their text, comments and flags`() throws {
    let change = try #require(
      try Self.change(##"{"ev":"change","id":"d","text":"# A"}"##))
    #expect(change.text == "# A" && change.value == nil)

    let added = try #require(
      try Self.comment(#"{"ev":"comment","id":"d","quote":"A","at":2,"note":"why?"}"#))
    #expect(added.target == .quote("A", at: 2) && added.note == "why?")

    let edited = try #require(
      try Self.comment(#"{"ev":"comment","id":"d","comment":"c1","note":"ok"}"#))
    #expect(edited.target == .existing("c1") && edited.note == "ok")

    let gone = try #require(
      try Self.uncomment(#"{"ev":"uncomment","id":"d","comment":"c1"}"#))
    #expect(gone.comment == "c1")

    let editing = try #require(try Self.editing(#"{"ev":"editing","id":"d","on":true}"#))
    #expect(editing.on == true)
  }

  // MARK: - Python: test_wire.test_events_are_typed_and_tolerate_bad_fields
  //
  // Not in `Tests/ledger.tsv` as a ported test: four of the six decodes are typed in
  // Python and kept whole here. This test holds what the Swift wire does with the same
  // events.

  @Test
  func
    `an event with a field of the wrong type is kept whole where Python keeps it typed`()
    throws
  {
    // The Python SDK drops a non-string `mods` element and keeps the action typed; the
    // Swift wire keeps the whole event, as the Rust SDK does.
    try Self.expectKept(
      #"{"ev":"action","sf":"s1","id":"go","act":"sort","value":"name","mods":["shift",3]}"#
    )

    let sorted = try #require(
      try Self.action(
        #"{"ev":"action","id":"go","act":"sort","value":"name","mods":["shift"]}"#))
    #expect(try sorted.value == (Self.json("\"name\"")) && sorted.modifiers == ["shift"])

    // The Python SDK drops a `cursor` that is not a number; the Swift wire keeps the event.
    try Self.expectKept(
      #"{"ev":"edit","sf":"s1","id":"ed","from":1,"to":3,"text":"x","cursor":"?","len":9}"#
    )

    // The Python SDK reads `to` 3.0 as 3; the Swift wire takes only an integer, so it
    // keeps the event.
    try Self.expectKept(
      #"{"ev":"edit","sf":"s1","id":"ed","from":1,"to":3.0,"text":"x","cursor":2,"len":9}"#
    )

    // The Python SDK drops a boolean `s`; the Swift wire keeps the event.
    try Self.expectKept(#"{"ev":"ack","sf":"s1","s":true}"#)

    // The Python SDK reads an event about a surface with no `sf`; the Swift wire keeps it.
    try Self.expectKept(#"{"ev":"action","id":"go","act":"sort"}"#)

    let change = try #require(
      try Self.change(#"{"ev":"change","id":"p","item":"row","value":[1]}"#))
    #expect(try change.item == "row" && change.value == (Self.json("[1]")))

    // An event this package does not know is kept as it arrived, `ev` included.
    guard case .other(let fields) = try Self.event(#"{"ev":"future","x":1}"#) else {
      Issue.record("an unknown event is kept as `.other`")
      return
    }
    #expect(try JSONValue.object(fields) == (Self.json(#"{"ev":"future","x":1}"#)))

    // The Python SDK drops a `cell` of the wrong type and keeps the reply typed; the Swift
    // wire does too: the reply stays typed, with no `cell`, and the `cell` is written
    // back as it arrived.
    guard
      case .object(let ill) = try Self.json(
        #"{"r":"hello","v":1,"term":"x","kinds":[],"cell":{"w":"x"},"reduceMotion":true}"#
      ),
      case .reply(.hello(let illHello)) = try TerminalMessage(
        verb: "r", body: JSONValue.object(ill).encoded())
    else {
      Issue.record("a hello reply with a cell of the wrong type is typed")
      return
    }
    #expect(illHello.cell == nil && illHello.reduceMotion == true)
    #expect(illHello.json == .object(ill))

    guard
      case .reply(.hello(let hello)) = try TerminalMessage(
        verb: "r",
        body: Array(
          #"{"r":"hello","v":1,"term":"x","kinds":[],"reduceMotion":true}"#.utf8))
    else {
      Issue.record("a hello reply")
      return
    }
    #expect(hello.reduceMotion == true && hello.cell == nil)
  }

  // MARK: - Python: test_wire.test_new_kinds_events_keep_their_payloads

  @Test
  func `events of the new kinds keep their payloads as typed fields`() throws {
    let menu = try #require(
      try Self.toggle(#"{"ev":"toggle","id":"main.bar","item":"file","open":true}"#))
    #expect(menu.open == true && menu.item == "file" && menu.collapsed == nil)

    let date = try #require(
      try Self.toggle(#"{"ev":"toggle","id":"main.d","collapsed":false}"#))
    #expect(date.collapsed == false && date.open == nil)

    let row = try #require(
      try Self.action(
        #"{"ev":"action","id":"m","act":"follow","item":"view","checked":false}"#))
    #expect(row.act == "follow" && row.item == "view" && row.checked == false)
    #expect(row.value == nil)

    let values: [String] = [
      #"{"col":"age","dir":"asc"}"#, #"["r1","r2"]"#, #"{"size":"m"}"#, "2",
      "\"session\"",
    ]
    for value in values {
      let action = try #require(
        try Self.action(#"{"ev":"action","id":"t","act":"x","value":\#(value)}"#))
      #expect(try action.value == (Self.json(value)))
    }

    let changed: [String] = [
      "true", "0.6", "[200,1200]", "[0.3,0.7]", "\"2026-10-30\"", #"["s","m"]"#,
    ]
    for value in changed {
      let change = try #require(
        try Self.change(#"{"ev":"change","id":"c","value":\#(value)}"#))
      #expect(try change.value == (Self.json(value)))
    }

    let react = try #require(
      try Self.change(#"{"ev":"change","id":"msg","value":"👍","on":true}"#))
    #expect(try react.value == (Self.json("\"👍\"")) && react.on == true)

    let answer = try #require(
      try Self.change(#"{"ev":"change","id":"q","item":"size","value":["s","m"]}"#))
    #expect(answer.item == "size" && answer.on == nil)

    // The Python SDK reads the number 3 as "3"; the Swift wire keeps the JSON number.
    let frame = try #require(try Self.selected(#"{"ev":"select","id":"st","item":3}"#))
    #expect(try frame.item == (Self.json("3")))

    // The Python SDK reads 0.0 as "0"; the Swift wire keeps the JSON number.
    let opened = try #require(
      try Self.activated(#"{"ev":"activate","id":"st","item":0.0}"#))
    #expect(try opened.item == (Self.json("0.0")))

    let crumb = try #require(
      try Self.selected(#"{"ev":"select","id":"bc","item":"src","values":null}"#))
    #expect(crumb.item == "src" && crumb.values.isEmpty)
  }

  // MARK: - Python: test_wire.test_split_keeps_body_with_semicolons_and_equals

  @Test
  func `a message body keeps its semicolons and equals signs`() throws {
    // A chunk's `c` and `m` are the framing's, not parameters: `m=1` says more follows,
    // so the message waits, and `c` names it, as the failure for a timeout shows.
    var chunked = ProgramStreamDecoder()
    let first = chunked.feed(Array("\u{1B}_tsp;f;c=k7;m=1;{\"a\":\"x=1;\"}\u{1B}\\".utf8))
    let waiting = chunked.isJoiningChunks
    let chunks = chunked.chunksRead
    #expect(first.isEmpty && waiting && chunks == 1)
    #expect(
      chunked.timeOut() == .chunksDropped(verb: "f", chunk: "k7", reason: .timedOut))

    // `m=0` ends it: the joined message keeps the bodies, and neither `c` nor `m`.
    var joined = ProgramStreamDecoder()
    let parts = joined.feed(
      Array(
        ("\u{1B}_tsp;t;c=k7;m=1;{\"a\":\"x=1;\"}\u{1B}\\"
          + "\u{1B}_tsp;t;c=k7;m=0;{\"b\":\"y=2;\"}\u{1B}\\").utf8))
    #expect(
      parts == [
        .message(
          .other(
            UnknownMessage(
              verb: "t", parameters: [],
              body: Array(#"{"a":"x=1;"}{"b":"y=2;"}"#.utf8))))
      ])
    let stillJoining = joined.isJoiningChunks
    #expect(!stillJoining)

    var whole = ProgramStreamDecoder()
    let items = whole.feed(Array("\u{1B}_tsp;t;x=1;{\"a\":\"x=1;\"}\u{1B}\\".utf8))
    #expect(
      items == [
        .message(
          .other(
            UnknownMessage(
              verb: "t", parameters: [Parameter(key: "x", value: "1")],
              body: Array(#"{"a":"x=1;"}"#.utf8))))
      ])

    // A message with no verb gives nothing.
    var empty = ProgramStreamDecoder()
    #expect(empty.feed(Array("\u{1B}_tsp;;x\u{1B}\\".utf8)).isEmpty)
  }
}
