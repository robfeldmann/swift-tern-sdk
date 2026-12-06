import CustomDump
import TernSDK
import Testing

@testable import chat

/// The lines of `node` and its children, one per node, as `kind id`, indented by depth.
private func outline(_ node: Node, depth: Int, into lines: inout [String]) {
  lines.append(String(repeating: "  ", count: depth) + "\(node.kind.rawValue) \(node.id)")
  for child in node.children {
    outline(child, depth: depth + 1, into: &lines)
  }
}

/// The ids of the page after a message is sent, against the outline the TypeScript
/// example's recording ends with. The viewer's outline also wraps the regions in
/// `surface s1` and `col s1`, which the page does not draw, so those lines are left out.
@Test func `the page's ids match the TypeScript outline once a message is sent`() throws {
  var chat = Chat()
  let pasted = chat.handle(Key(name: "paste", text: "hello there"))
  let sent = chat.handle(Key(name: "enter"))
  #expect(pasted && sent)
  #expect(chat.messages.last?.text == "You said *hello there* (2 words).")
  expectNoDifference(chat.draft, Draft())

  let document = try ReconciledDocument(chat.page().render().regions)
  var lines: [String] = []
  outline(try #require(document.regions.main), depth: 0, into: &lines)
  outline(try #require(document.regions.dock), depth: 0, into: &lines)
  expectNoDifference(
    lines.joined(separator: "\n"),
    """
    col main
      card main.m0
        md main.m0.t
      card main.m1
        md main.m1.t
      card main.m2
        md main.m2.t
    col dock
      editor dock.ed
      status dock.bar
        seg dock.bar.n
        seg dock.bar.keys
    """)
}

/// The whole page after one message, against the props the TypeScript example's recording
/// draws: the transcript's three cards, and the composer with its status strip.
@Test func `the page after one message draws the transcript and the composer`() throws {
  var chat = Chat()
  let pasted = chat.handle(Key(name: "paste", text: "hello there"))
  let sent = chat.handle(Key(name: "enter"))
  #expect(pasted && sent)
  let regions = chat.page().render().regions
  expectNoDifference(
    regions.main,
    Node(
      id: "main", kind: "col",
      children: [
        Node(
          id: "main.m0", kind: "card",
          props: [
            "head": .string("tern"), "key": .string("m0"), "tone": .string("neutral"),
          ],
          children: [
            Node(
              id: "main.m0.t", kind: "md",
              props: [
                "key": .string("t"),
                "text": .string("Type a message and press **Enter**. **Escape** quits."),
              ])
          ]),
        Node(
          id: "main.m1", kind: "card",
          props: ["head": .string("you"), "key": .string("m1"), "tone": .string("user")],
          children: [
            Node(
              id: "main.m1.t", kind: "md",
              props: ["key": .string("t"), "text": .string("hello there")])
          ]),
        Node(
          id: "main.m2", kind: "card",
          props: [
            "head": .string("tern"), "key": .string("m2"), "tone": .string("neutral"),
          ],
          children: [
            Node(
              id: "main.m2.t", kind: "md",
              props: [
                "key": .string("t"),
                "text": .string("You said *hello there* (2 words)."),
              ])
          ]),
      ]))
  expectNoDifference(
    regions.dock,
    Node(
      id: "dock", kind: "col",
      children: [
        Node(
          id: "dock.ed", kind: "editor",
          props: [
            "cursor": .integer(0), "key": .string("ed"),
            "placeholder": .string("Message"),
            "prompt": .string("> "), "text": .string(""),
          ]),
        Node(
          id: "dock.bar", kind: "status", props: ["key": .string("bar")],
          children: [
            Node(
              id: "dock.bar.n", kind: "seg",
              props: [
                "icon": .string("message"), "key": .string("n"),
                "text": .string("3 messages"),
              ]),
            Node(
              id: "dock.bar.keys", kind: "seg",
              props: [
                "key": .string("keys"), "side": .string("right"),
                "text": .string("Enter sends, Esc quits"),
              ]),
          ]),
      ]))
}

/// A draft of only spaces is blank: sending it adds no message and empties the draft.
@Test func `sending a blank draft adds no message`() {
  var chat = Chat()
  let pasted = chat.handle(Key(name: "paste", text: "   "))
  let sent = chat.handle(Key(name: "enter"))
  #expect(pasted && sent)
  #expect(chat.messages.count == 1)
  expectNoDifference(chat.draft, Draft())
}
