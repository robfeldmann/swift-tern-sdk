import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// What the ports' tests of the html elements assert, as the SDK's builders write them.
struct ElPortTests {
  /// A form of a paragraph and a rule.
  private static func askless() -> El<SampleAction> {
    form {
      p { "q" }
      hr()
    }
  }

  /// Follows the Go, Python and TypeScript tests of the html elements: an input's type,
  /// name, value and checked state, a cell's class, text and attributes, a label holding
  /// an input and its text as a span of its own, a paragraph's and a deleted run's tags,
  /// a tag with no function, a form of a paragraph and a rule, and the radio form of the
  /// protocol's book, whose children are named by the ids of the keys beneath it and
  /// whose button names its act.
  @Test
  func `an element's tag, text, attributes and children go out as written`() {
    expectNoDifference(
      Port.props(input(type: .radio, name: "size", value: "s").checked()),
      ["tag": "input", "type": "radio", "name": "size", "value": "s", "checked": true])
    expectNoDifference(
      Port.props(td { "2.1K" }.class("size").colspan(2)),
      ["tag": "td", "text": "2.1K", "class": "size", "attrs": ["colspan": 2]])
    expectNoDifference(
      Port.props(El<SampleAction>("td") { "2K" }.attribute("colspan", 2)),
      ["tag": "td", "text": "2K", "attrs": ["colspan": 2]])
    expectNoDifference(
      Port.props(p { "Which size?" }), ["tag": "p", "text": "Which size?"])
    expectNoDifference(Port.props(del { "old" })["tag"], "del")
    let plain = Port.node(Self.askless())
    #expect(plain.kind.rawValue == "el")
    expectNoDifference(plain.props, ["tag": "form"])
    #expect(plain.children.map { $0.props["tag"] } == [JSONValue.string("p"), "hr"])

    let small: El<SampleAction> = label {
      input(type: .radio, name: "size", value: "s").checked()
      "Small"
    }.class("opt")
    expectNoDifference(
      Port.json(small),
      [
        "k": "el", "p": ["tag": "label", "class": "opt"],
        "c": [
          [
            "k": "el",
            "p": [
              "tag": "input", "type": "radio", "name": "size", "value": "s",
              "checked": true,
            ],
          ],
          ["k": "el", "p": ["tag": "span", "text": "Small"]],
        ],
      ])

    let book: El<SampleAction> = form {
      p { "Which size?" }.id("q")
      div {
        for key in ["s", "m"] {
          label {
            input(type: .radio, name: "size", value: key).id("r")
            span { key == "s" ? "Small" : "Medium" }.id("t")
          }
          .id(key)
        }
      }
      .class("sizes").id("sizes")
      button { "Create" }.gestures(click: "submit").id("go")
    }
    .class("ask").id("ask")
    let node = Port.node(book)
    #expect(node.id == "main")
    #expect(node.children.count == 3)
    let sizes = node.children[1]
    #expect(sizes.id == "main.sizes")
    expectNoDifference(
      sizes.children.map(\.id), ["main.sizes.s", "main.sizes.m"])
    expectNoDifference(
      sizes.children[1].children.map(\.id), ["main.sizes.m.r", "main.sizes.m.t"])
    expectNoDifference(
      node.children[2].props,
      ["tag": "button", "text": "Create", "actions": ["click": "submit"], "key": "go"])
  }

  /// Follows the Go example of handlers: a button element with a click handler goes out
  /// asking for the click action, under its key. (A Swift page's main is its root, which
  /// the example's reconciler wraps in a `col`.)
  @Test
  func `a button element with a click handler asks for the click action`() {
    expectNoDifference(
      Port.json(button { "Go" }.onClick("clicked").id("go")),
      [
        "k": "el",
        "p": ["actions": ["click": "click"], "key": "go", "tag": "button", "text": "Go"],
      ])
    let page = Page<SampleAction>(
      main: Col { button { "Go" }.onClick("clicked").id("go") })
    let go = page.render().regions.main?.children.first
    #expect(go?.id == "main.go")
    expectNoDifference(
      go?.props,
      ["actions": ["click": "click"], "key": "go", "tag": "button", "text": "Go"])
  }
}
