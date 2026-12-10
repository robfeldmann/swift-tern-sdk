import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// What the ports' tests of the text page's kinds assert, as the SDK's builders write it.
///
/// A run without a style, an effect, a link or a citation goes out as the bare string
/// where the Rust and Python SDKs write `{"t": …}` of it, as `SpansTests` holds.
struct TextPortTests {
  /// A page of a doc given `onComment`, `onUncomment` and `onEditing` reads a comment on a
  /// quote, an uncomment and an editing event as the action each names, and gives back the
  /// change event as one the page does not answer.
  private static func expectDocHandlersAnswer() throws {
    var session = Port.connectedSession()
    let (surface, _) = try session.openSurface()
    _ = try session.render(
      Page<SampleAction>(
        main: Doc<SampleAction>("# A")
          .onComment { request in
            switch request {
            case .new(let quote, let at, let note):
              SampleAction(stringLiteral: "comment \(quote) \(at) \(note)")
            case .note(let id, let note):
              SampleAction(stringLiteral: "note \(id) \(note)")
            }
          }
          .onUncomment { SampleAction(stringLiteral: "uncomment " + $0) }
          .onEditing { SampleAction(stringLiteral: "editing \($0)") }),
      on: surface)
    let response = session.read(
      Port.eventBytes(
        #"{"ev":"comment","sf":"s1","id":"main","quote":"A","at":2,"note":"n"}"#)
        + Port.eventBytes(
          #"{"ev":"comment","sf":"s1","id":"main","comment":"c1","note":"m"}"#)
        + Port.eventBytes(#"{"ev":"uncomment","sf":"s1","id":"main","comment":"c1"}"#)
        + Port.eventBytes(#"{"ev":"editing","sf":"s1","id":"main","on":true}"#)
        + Port.eventBytes(#"{"ev":"change","sf":"s1","id":"main","text":"x"}"#))

    var taken: [SampleAction] = []
    var left: [RoutedEvent] = []
    for input in response.inputs {
      switch input {
      case .action(let action, _): taken.append(action)
      case .closure(_, let event), .input(.event(let event)): left.append(event)
      case .input: break
      }
    }
    expectNoDifference(
      taken,
      [
        "comment A 2 n", "note c1 m", "uncomment c1", "editing true",
      ])
    expectNoDifference(
      left,
      [
        RoutedEvent(
          surface: surface, node: "main",
          event: .change(ChangeEvent(surface: "s1", id: "main", text: "x")))
      ])
  }

  /// Follows the Rust test that a `text` takes a string or spans and the Python test of
  /// the same: a string is the `text` prop, spans go out in a mix of bare strings and
  /// objects with their styles joined by a space, their effect and their link, and a
  /// `seg` takes spans beside its icon.
  @Test
  func `a text takes a string or spans, and a seg takes spans beside its icon`() {
    expectNoDifference(Port.json(Text("hi")), ["k": "text", "p": ["text": "hi"]])
    expectNoDifference(Port.json(Text("plain")), ["k": "text", "p": ["text": "plain"]])
    expectNoDifference(
      Port.json(Text("a", TextSpan("b", .muted, .strong))),
      ["k": "text", "p": ["spans": ["a", ["t": "b", "s": "muted strong"]]]])
    expectNoDifference(
      Port.props(
        Text(
          TextSpan("a", .muted), "b", TextSpan("c").effect(.pulse).link("https://x"))),
      [
        "spans": [
          ["t": "a", "s": "muted"], "b", ["t": "c", "fx": "pulse", "href": "https://x"],
        ]
      ])
    expectNoDifference(
      Port.props(Seg(Spans(TextSpan("main")), icon: .branch)),
      ["spans": ["main"], "icon": "branch"])
  }

  /// Follows the TypeScript SDK's test that a `<span>` inside a `<text>` builds styled
  /// spans: a plain run, a styled one, and a run with a style, an effect and a link.
  @Test
  func `spans among a text's runs are styled, pulsing and linked as written`() {
    expectNoDifference(
      Port.json(
        Text(
          "plain ", TextSpan("bold", .accent),
          TextSpan("link", .muted).effect(.pulse).link("https://x.dev"))),
      [
        "k": "text",
        "p": [
          "spans": [
            "plain ", ["t": "bold", "s": "accent"],
            ["t": "link", "s": "muted", "fx": "pulse", "href": "https://x.dev"],
          ]
        ],
      ])
  }

  /// Follows the Rust, Go, Python and TypeScript tests of a `code`'s bars, folds and
  /// overview: a mark's wash and heat, the line numbers it is given, a fold's note or
  /// label and tone with a hover card that goes out as a tree, a fold with neither, and
  /// the overview.
  @Test
  func `a code's marks, folds, hover cards and overview go out as given`() {
    expectNoDifference(
      Port.json(
        Code("a\nb\nc")
          .marks([CodeMark(line: 1, wash: [0.9, 0.3])])
          .folds([
            CodeFold(
              from: 2, to: 3, note: "cut", tone: .error, hovercard: Text<Never>("why")),
            CodeFold(from: 5, to: 6),
          ])
          .overview()
          .nums([1, 2, 7])),
      [
        "k": "code",
        "p": [
          "text": "a\nb\nc", "nums": [1, 2, 7],
          "marks": [["line": 1, "wash": [0.9, 0.3]]],
          "folds": [
            [
              "from": 2, "to": 3, "note": "cut", "tone": "error",
              "hovercard": ["k": "text", "p": ["text": "why"]],
            ],
            ["from": 5, "to": 6],
          ],
          "overview": true,
        ],
      ])
    expectNoDifference(
      Port.props(
        Code("a\nb\nc")
          .marks([CodeMark(line: 1, heat: 0.5, wash: [0.9, 0.3])])
          .folds([
            CodeFold(
              from: 2, to: 3, label: "… [2 lines]", tone: .error,
              hovercard: Text<Never>("cut"))
          ])
          .overview()
          .nums([1, 2, 5])),
      [
        "text": "a\nb\nc", "nums": [1, 2, 5],
        "marks": [["line": 1, "heat": 0.5, "wash": [0.9, 0.3]]],
        "folds": [
          [
            "from": 2, "to": 3, "label": "… [2 lines]", "tone": "error",
            "hovercard": ["k": "text", "p": ["text": "cut"]],
          ]
        ],
        "overview": true,
      ])
  }

  /// Follows the Rust example of the macro of spans: a string and a strong run make two
  /// spans.
  @Test
  func `a string and a strong run are two spans of a text`() {
    expectNoDifference(
      Port.props(Text<SampleAction>("Waiting for ", TextSpan("CI", .strong)))["spans"],
      ["Waiting for ", ["t": "CI", "s": "strong"]])
  }

  /// Follows the Python test of a doc's props and handlers: its source, its flags, a
  /// comment and a jump go out as written, and a comment, an uncomment and an editing event
  /// answer a handler each while a change event, which has none, comes out as an event.
  @Test
  func `a doc's props go out as written and its comment, uncomment and editing answer`()
    throws
  {
    let doc = Doc<SampleAction>("# A").edit().comment()
      .comments([DocMarginComment(id: "c1", quote: "A", at: 2, note: "why?")])
      .jump(DocHeadingJump(heading: 0, n: 1))
    expectNoDifference(
      Port.json(doc),
      [
        "k": "doc",
        "p": [
          "text": "# A", "edit": true, "comment": true,
          "comments": [["id": "c1", "quote": "A", "at": 2, "note": "why?"]],
          "jump": ["heading": 0, "n": 1],
        ],
      ])
    try Self.expectDocHandlersAnswer()
  }

  /// Follows the Rust test of a doc's comments and jump: the source with a blank line, a
  /// comment with its offset and a jump to the first heading go out as written.
  @Test
  func `a doc takes comments and a jump`() {
    expectNoDifference(
      Port.json(
        Doc<SampleAction>("# A\n\nHi").edit().comment()
          .comments([DocMarginComment(id: "c1", quote: "Hi", at: 5, note: "why?")])
          .jump(DocHeadingJump(heading: 0, n: 1))),
      [
        "k": "doc",
        "p": [
          "text": "# A\n\nHi", "edit": true, "comment": true,
          "comments": [["id": "c1", "quote": "Hi", "at": 5, "note": "why?"]],
          "jump": ["heading": 0, "n": 1],
        ],
      ])
  }

  /// Follows the TypeScript test of a doc: its source, flags, comments and jump go out as
  /// written, the comment, uncomment and editing handlers it is given answer, and a doc of
  /// a bare source carries that text alone, and `plain` reads the doc as its source, its
  /// comments and jump left out.
  @Test
  func `a doc takes its source, comments, a jump and doc handlers`() throws {
    let doc = Doc<SampleAction>("# Plan\nShip it").edit().comment()
      .comments([DocMarginComment(id: "c1", quote: "Ship", at: 8, note: "when?")])
      .jump(DocHeadingJump(heading: 0, n: 1))
    expectNoDifference(
      Port.json(doc),
      [
        "k": "doc",
        "p": [
          "edit": true, "comment": true,
          "comments": [["id": "c1", "quote": "Ship", "at": 8, "note": "when?"]],
          "jump": ["heading": 0, "n": 1], "text": "# Plan\nShip it",
        ],
      ])
    expectNoDifference(
      Port.json(Doc<SampleAction>("a")), ["k": "doc", "p": ["text": "a"]])
    expectNoDifference(plain(doc, columns: 80), "# Plan\nShip it\n")
    try Self.expectDocHandlersAnswer()
  }
}
