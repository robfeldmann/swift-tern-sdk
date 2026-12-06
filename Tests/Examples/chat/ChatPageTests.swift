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
