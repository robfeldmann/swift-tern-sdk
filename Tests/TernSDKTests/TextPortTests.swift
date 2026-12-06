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
      Port.props(Seg(Spans(TextSpan("main")), icon: "branch")),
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
}
