import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// What the ports' tests of the layout page's kinds, and of the props every kind takes,
/// assert, as the SDK's builders write it.
struct LayoutPortTests {
  /// Follows the Rust test of typed values and escape hatches: a card's status, a tone
  /// of a name the SDK does not list, a least width in characters, a basis, a key as a
  /// number and a prop of a name the SDK has no modifier for; a prop given by name as
  /// null is left out, as the head it removes.
  @Test
  func `a card's typed values and a prop given by name go out as written`() {
    expectNoDifference(
      Port.json(
        Card("Deploy") {}
          .status(.running)
          .tone(Tone(rawValue: "brand-new"))
          .frame(minWidth: .characters(10))
          .basis(.content)
          .id(7)
          .prop("future", [1])
          .prop("head", .null)),
      [
        "k": "card",
        "p": [
          "status": "running", "tone": "brand-new", "min": ["w": "10ch"],
          "basis": "content", "key": 7, "future": [1],
        ],
      ])
  }

  /// Follows the Go test of rich and value types: a card's head of spans, its status and
  /// preview, its tone, bounds and basis, a rule's label, an overlay anchored to a caret
  /// with a size, and a table of columns and a meter cell.
  @Test
  func `a card of spans, a rule, an overlay and a table of a meter go out as written`() {
    expectNoDifference(
      Port.props(
        Card([TextSpan("Deploy", .strong), TextSpan(" api").effect(.shimmer)]) {}
          .status(.running)
          .preview(.lines(3))
          .id("c")
          .tone(.success)
          .frame(minWidth: .characters(20), maxHeight: .fraction(0.5))
          .basis(.content)),
      [
        "basis": "content",
        "head": [["t": "Deploy", "s": "strong"], ["t": " api", "fx": "shimmer"]],
        "key": "c", "max": ["h": 0.5], "min": ["w": "20ch"],
        "preview": ["lines": 3], "status": "running", "tone": "success",
      ])
    expectNoDifference(Port.props(Rule("log")), ["label": "log"])
    expectNoDifference(
      Port.props(Overlay(anchor: .caret("ed"), size: .sm) {}),
      ["anchor": ["caret": "ed"], "size": "sm"])
    expectNoDifference(
      Port.props(
        Table(
          columns: [
            TableColumn("n", head: "Name"), TableColumn("u", alignment: .end),
          ],
          rows: [TableRow("r", cells: ["n": "a", "u": .meter(0.5)])])),
      [
        "cols": [["head": "Name", "id": "n"], ["align": "end", "id": "u"]],
        "rows": [["cells": ["n": "a", "u": ["meter": ["value": 0.5]]], "id": "r"]],
      ])
  }

  /// Follows the TypeScript test that kinds take typed props and string children
  /// become text: a card with a status and a fold, holding markdown, code of a language
  /// and a badge of a tone.
  @Test
  func `a card of a status and a fold holds markdown, code and a badge`() {
    let source = "fn main() {}"

    expectNoDifference(
      Port.json(
        Card("Deploy") {
          Md("**bold**")
          Code(source).language("rust")
          Badge("v2").tone(.accent)
        }
        .status(.running)
        .collapsible()),
      [
        "k": "card",
        "p": ["head": "Deploy", "status": "running", "collapsible": true],
        "c": [
          ["k": "md", "p": ["text": "**bold**"]],
          ["k": "code", "p": ["lang": "rust", "text": "fn main() {}"]],
          ["k": "badge", "p": ["tone": "accent", "text": "v2"]],
        ],
      ])
  }

  /// Follows the Go test that a zero value is sent when it is written: a progress at
  /// zero, a code starting at zero, an editor with its cursor at zero, a shrink of zero
  /// beside a grow of one, a column's transition, written through `prop(_:_:)` as the
  /// layout transition's test says, and a tool collapsible and not collapsed.
  @Test
  func `a value of zero or false is sent when it is written`() {
    expectNoDifference(Port.props(ProgressView(0)), ["value": 0.0])
    expectNoDifference(Port.props(Code("x").start(0)), ["start": 0, "text": "x"])
    expectNoDifference(Port.props(Editor("ab").cursor(0)), ["cursor": 0, "text": "ab"])
    expectNoDifference(
      Port.props(Col {}.grow(1).shrink(0)), ["grow": 1.0, "shrink": 0.0])
    expectNoDifference(
      Port.props(
        Col {}
          .prop("transition", "layout").prop("transitionMs", 300.0)
          .prop("motionKey", "card-7")),
      ["motionKey": "card-7", "transition": "layout", "transitionMs": 300.0])
    expectNoDifference(
      Port.props(Tool("read").collapsible().collapsed(false)),
      ["collapsed": false, "collapsible": true, "name": "read"])
  }

  /// Follows the Python, Rust and TypeScript tests that a node's layout transition props
  /// keep their wire names: `transition`, `transitionMs` and `motionKey` of a column. No
  /// page of the reference lists these props, so the SDK has no builder for them and a prop
  /// given by name, which every node takes, is how they are written.
  @Test
  func `a node's layout transition props keep their wire names`() {
    expectNoDifference(
      Port.json(
        Col<SampleAction> {}
          .prop("transition", "layout").prop("transitionMs", 300.0)
          .prop("motionKey", "card-7")),
      [
        "k": "col",
        "p": ["transition": "layout", "transitionMs": 300.0, "motionKey": "card-7"],
      ])
  }

  /// Follows the Go test of slots and the Python test of slot nodes: a card's head and end
  /// and an overlay's foot become children keyed by the slot's name and named by the
  /// derived id, the prop holding that id; a section's head is a slot too, and a prop of
  /// the slot's name given by hand replaces the node.
  @Test
  func `a slot's node becomes a child keyed by the slot and named by its derived id`() {
    let page = Col<SampleAction> {
      Card(
        icon: nil,
        content: { Text("body") }, header: { Text("h") },
        end: { Button("Go").id("ignored") }
      ).id("c")
      Overlay("Sheet", content: {}, foot: { Button("OK") }).id("o")
      Section(content: {}, header: { Text("h") }).id("s")
      Card("t") {}.prop("end", "main.x").id("x")
    }
    let main = Port.node(page)
    let card = main.children[0]
    expectNoDifference(
      card.children.map(\.id), ["main.c.0", "main.c.head", "main.c.end"])
    #expect(card.props["head"] == "main.c.head")
    #expect(card.props["end"] == "main.c.end")
    expectNoDifference(
      Port.json(of: card.children[2]),
      ["k": "button", "p": ["text": "Go", "key": "end"]])
    expectNoDifference(
      Port.json(of: card.children[1]), ["k": "text", "p": ["text": "h", "key": "head"]])

    let overlay = main.children[1]
    #expect(overlay.props["head"] == "Sheet")
    #expect(overlay.props["foot"] == "main.o.foot")
    expectNoDifference(overlay.children.map(\.id), ["main.o.foot"])
    #expect(overlay.children[0].kind.rawValue == "button")

    #expect(main.children[2].props["head"] == "main.s.head")
    #expect(main.children[3].props["end"] == "main.x")
  }

  /// Follows the TypeScript test of slot nodes: a card of a head node, a meta and an end
  /// button become the card's children with their derived ids, and with an overlay of a
  /// head and a foot button are read as text by `plain`: the head, the meta and the end on
  /// a line over the indented body, and the overlay's head over its body and foot.
  @Test
  func `a card's and an overlay's slot nodes read as text where a head, meta and end go`()
  {
    let card = Col<SampleAction> {
      Card(
        meta: "3 running",
        content: { Text("body") }, header: { Text("Jobs") },
        end: { Button("Refresh") })
    }
    expectNoDifference(
      Port.json(of: Port.node(card), ids: true),
      [
        "id": "main", "k": "col",
        "c": [
          [
            "id": "main.0", "k": "card",
            "p": ["meta": "3 running", "head": "main.0.head", "end": "main.0.end"],
            "c": [
              ["id": "main.0.0", "k": "text", "p": ["text": "body"]],
              ["id": "main.0.head", "k": "text", "p": ["text": "Jobs", "key": "head"]],
              [
                "id": "main.0.end", "k": "button",
                "p": ["text": "Refresh", "key": "end"],
              ],
            ],
          ]
        ],
      ])
    expectNoDifference(plain(card, columns: 80), "Jobs  3 running  [Refresh]\n  body\n")
    expectNoDifference(
      plain(Page<SampleAction>(main: card), columns: 80),
      "Jobs  3 running  [Refresh]\n  body\n")
    let overlay = Col<SampleAction> {
      Overlay("Delete?", content: { Text("Sure") }, foot: { Button("Cancel") })
    }
    expectNoDifference(plain(overlay, columns: 80), "Delete?\n  Sure\n  [Cancel]\n")
  }

  /// Follows the Go and TypeScript tests of the newer slots: a rule's end and a message's
  /// avatar become children keyed by the slot's name and named by the derived id, the
  /// whole of each node compared with its ids, as Go keyed by the page's own keys (a note
  /// rule with a label and a message of markdown with an avatar of its text) and as
  /// TypeScript by places (a message of a text with an avatar of a status, and a pinned
  /// rule with a label and a button).
  @Test
  func `a rule's end and a message's avatar are slots named by their derived ids`() {
    expectNoDifference(
      Port.json(
        of: Port.node(
          Col<SampleAction> {
            Rule("Checkpoint") { Button("Restore") }.variant(.note).id("r")
            Message(
              author: "Sam", content: { Md("hi") }, avatar: { Avatar("Sam") }
            ).id("m")
          }), ids: true),
      [
        "id": "main", "k": "col",
        "c": [
          [
            "id": "main.r", "k": "rule",
            "p": [
              "variant": "note", "label": "Checkpoint", "end": "main.r.end", "key": "r",
            ],
            "c": [
              [
                "id": "main.r.end", "k": "button",
                "p": ["text": "Restore", "key": "end"],
              ]
            ],
          ],
          [
            "id": "main.m", "k": "message",
            "p": ["author": "Sam", "avatar": "main.m.avatar", "key": "m"],
            "c": [
              ["id": "main.m.0", "k": "md", "p": ["text": "hi"]],
              [
                "id": "main.m.avatar", "k": "avatar",
                "p": ["text": "Sam", "key": "avatar"],
              ],
            ],
          ],
        ],
      ])

    expectNoDifference(
      Port.json(
        of: Port.node(
          Col<SampleAction> {
            Message(
              author: "Ana", content: { Text("Hi") },
              avatar: { Avatar("Ana").status(.success) })
            Rule("Restored") { Button("Undo") }.variant(.pin)
          }), ids: true),
      [
        "id": "main", "k": "col",
        "c": [
          [
            "id": "main.0", "k": "message",
            "p": ["author": "Ana", "avatar": "main.0.avatar"],
            "c": [
              ["id": "main.0.0", "k": "text", "p": ["text": "Hi"]],
              [
                "id": "main.0.avatar", "k": "avatar",
                "p": ["text": "Ana", "status": "success", "key": "avatar"],
              ],
            ],
          ],
          [
            "id": "main.1", "k": "rule",
            "p": ["variant": "pin", "label": "Restored", "end": "main.1.end"],
            "c": [
              ["id": "main.1.end", "k": "button", "p": ["text": "Undo", "key": "end"]]
            ],
          ],
        ],
      ])
  }

  /// Follows the Rust module's example: a card headed, running, answering a menu row, and
  /// holding markdown and a progress builds a page's main.
  @Test
  func `a card of markdown and a progress builds a page's main`() {
    let page = Page<SampleAction>(
      main: Card("Deploy") {
        Md("Uploading **api-gateway**")
        ProgressView(0.4, label: "40%")
      }
      .status(.running).onMenu("rerun", action: "rerun"))
    let card = page.render().regions.main
    #expect(card != nil)
    expectNoDifference(
      card?.props,
      [
        "head": "Deploy", "status": "running",
        "actions": ["menu": ["rerun"]],
      ])
    expectNoDifference(
      card?.children.map { Port.json(of: $0) },
      [
        ["k": "md", "p": ["text": "Uploading **api-gateway**"]],
        ["k": "progress", "p": ["value": 0.4, "label": "40%"]],
      ])
  }

  /// Follows the Rust example of the macro of nodes: markdown, a rule and a badge of
  /// different kinds are three children of one column.
  @Test
  func `a column holds markdown, a rule and a badge as three children`() {
    #expect(
      Port.rawKinds(
        Col<SampleAction> {
          Md("# Hi")
          Rule()
          Badge("new")
        }) == ["md", "rule", "badge"])
  }
}
