import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// How spans reach the wire: a `text`'s, and a spans prop of another kind.
struct SpansTests {
  /// The props of the node `element` renders to.
  static func props(_ element: some Element<SampleAction>) -> [String: JSONValue] {
    Page(main: element).render().regions.main?.props ?? [:]
  }

  @Test
  func `a text of spans carries a plain run as a string and a styled one as an object`() {
    expectNoDifference(
      Self.props(
        Text(TextSpan("+12", .ins, .num), " lines", TextSpan(" ago").link("https://a"))),
      [
        "spans": [
          ["t": "+12", "s": "ins num"], " lines", ["t": " ago", "href": "https://a"],
        ]
      ])
  }

  @Test func `plain text is the text prop, however it is written`() {
    let count = 3

    expectNoDifference(Self.props(Text("Saved")), ["text": "Saved"])
    expectNoDifference(Self.props(Text("\(count) files")), ["text": "3 files"])
    expectNoDifference(Self.props(Text(Spans("Saved"))), ["text": "Saved"])
  }

  @Test func `a string variable or a substring goes out as the literal does`() {
    let title = "Notes"
    let line = "Notes, updated"
    let word = line.prefix(5)
    let literal: [String: JSONValue] = ["head": "Notes", "meta": "Notes"]

    expectNoDifference(Self.props(Card("Notes", meta: "Notes") {}), literal)
    expectNoDifference(Self.props(Card(title, meta: title) {}), literal)
    expectNoDifference(Self.props(Card(word, meta: word) {}), literal)
    expectNoDifference(Self.props(Text(title)), ["text": "Notes"])
    expectNoDifference(Self.props(Text(word)), ["text": "Notes"])
  }

  @Test func `an unstyled span is the bare string, however its text is written`() {
    let word = "Syncing "
    let total = 3
    let plain: [String: JSONValue] = [
      "spans": [["t": "2", "s": "num"], "Syncing ", " of 3"]
    ]

    expectNoDifference(
      Self.props(Text(TextSpan("2", .num), "Syncing ", " of \(total)")), plain)
    expectNoDifference(
      Self.props(Text(TextSpan("2", .num), TextSpan(word), TextSpan(" of 3"))), plain)
    expectNoDifference(
      Self.props(Card([TextSpan("Deploy", .strong), " \(total) files"]) {}),
      ["head": [["t": "Deploy", "s": "strong"], " 3 files"]])
  }

  @Test func `one plain run in a spans prop is the bare string, and more stay a list`() {
    let word = "Files"
    let tabs = Tabs<SampleAction>(
      [
        Tab(word, id: "string"), Tab(TextSpan(word), id: "span"),
        Tab([TextSpan(word)], id: "array"), Tab(Spans(TextSpan(word)), id: "spans"),
        Tab([TextSpan(word), " list"], id: "runs"),
        Tab([TextSpan(word, .strong)], id: "styled"),
      ], selection: nil)

    expectNoDifference(
      Self.props(tabs),
      [
        "items": [
          ["id": "string", "label": "Files"], ["id": "span", "label": "Files"],
          ["id": "array", "label": "Files"], ["id": "spans", "label": "Files"],
          ["id": "runs", "label": ["Files", " list"]],
          ["id": "styled", "label": [["t": "Files", "s": "strong"]]],
        ]
      ])
  }

  @Test func `one citation is an object, more are a list`() {
    let one = TextSpan("fact").cite(Citation("https://a", number: 1))
    let two = one.cite(Citation("https://b", site: "b"))

    expectNoDifference(
      Self.props(Text(one, two.effect(.shimmer))),
      [
        "spans": [
          ["t": "fact", "cite": ["href": "https://a", "n": 1]],
          [
            "t": "fact", "fx": "shimmer",
            "cite": [
              ["href": "https://a", "n": 1], ["href": "https://b", "site": "b"],
            ],
          ],
        ]
      ])
  }

  @Test func `a spans prop takes a string or spans`() {
    expectNoDifference(
      Self.props(Card("Notes", meta: [TextSpan("draft", .muted), " saved"]) {}),
      ["head": "Notes", "meta": [["t": "draft", "s": "muted"], " saved"]])
  }
}
