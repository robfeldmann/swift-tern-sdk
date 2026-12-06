import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// The `doc` kind, which is omp's and the wire's and not a page of the reference: the
/// node against the one omp's plan review sends (`DocumentShapesTests` holds it) and the
/// one the TypeScript SDK's test expects, and the action each event its handlers answer
/// gives, with the payloads a terminal sends.
struct DocTests {
  /// What the page sends.
  enum DocAction: Equatable {
    case commented(String, Int, String)
    case edited(String)
    case editing(Bool)
    case noted(String, String)
    case uncommented(String)
  }

  /// The source the TypeScript SDK's test gives.
  static let source = "# Plan\nShip it"

  /// The page: a document and a sibling that has no handlers.
  static func rendering() -> Rendering<DocAction> {
    Page(
      main: Col {
        Doc(source)
          .edit().comment()
          .onChange { .edited($0) }
          .onComment {
            switch $0 {
            case .new(let quote, let at, let note): .commented(quote, at, note)
            case .note(let id, let note): .noted(id, note)
            }
          }
          .onUncomment { .uncommented($0) }
          .onEditing { .editing($0) }
          .id("doc")
        Doc().id("other")
      }
    )
    .render()
  }

  /// `event` on the node `node`.
  static func event(on node: String, _ event: Event) -> RoutedEvent {
    RoutedEvent(surface: nil, node: node, event: event)
  }

  @Test func `a document lowers to the node omp's plan review sends`() throws {
    let page = Page<Never>(
      main: Doc("# Plan\n\nShip it.\n")
        .edit().comment()
        .comments([
          DocMarginComment(id: "c1", quote: "Ship it", at: 8, note: "When?"),
          DocMarginComment(id: "c2", quote: "Plan", note: "Name it."),
        ])
        .jump(DocHeadingJump(heading: 1, n: 2))
        .role("omp.plan.doc")
    )
    // A hand copy of `DocumentShapesTests.planBody`, the `doc` node omp's plan review sends.
    let sent = try Node(
      json: JSONValue(
        parsing: Array(
          """
          {"id":"main","k":"doc","p":{"role":"omp.plan.doc",
            "text":"# Plan\\n\\nShip it.\\n","edit":true,"comment":true,
            "comments":[{"id":"c1","quote":"Ship it","at":8,"note":"When?"},
                        {"id":"c2","quote":"Plan","note":"Name it."}],
            "jump":{"heading":1,"n":2}}}
          """.utf8)))

    expectNoDifference(page.render().regions.main, sent)
  }

  @Test func `a document lowers to the node the TypeScript SDK's test expects`() {
    let page = Page<Never>(
      main: Doc(Self.source).edit().comment()
        .comments([DocMarginComment(id: "c1", quote: "Ship", at: 8, note: "when?")])
        .jump(DocHeadingJump(heading: 0, n: 1)))

    expectNoDifference(
      page.render().regions.main,
      Node(
        id: "main", kind: .doc,
        props: [
          "edit": true, "comment": true,
          "comments": [["id": "c1", "quote": "Ship", "at": 8, "note": "when?"]],
          "jump": ["heading": 0, "n": 1], "text": "# Plan\nShip it",
        ]))
    expectNoDifference(
      Page<Never>(main: Doc("a")).render().regions.main,
      Node(id: "main", kind: .doc, props: ["text": "a"]))
  }

  @Test func `a nil text, a false flag and a removed prop go out as written`() {
    let node = Page<Never>(
      main: Doc().edit(false).jump(DocHeadingJump(heading: 0, n: 0)).prop("jump", nil)
    )
    .render().regions.main

    expectNoDifference(node, Node(id: "main", kind: .doc, props: ["edit": false]))
  }

  @Test func `a document gives the source the user edited it to`() {
    let rendering = Self.rendering()
    let edit = ChangeEvent(surface: "s1", id: "main.doc", text: "# Plan\nShip it now")
    let value = ChangeEvent(surface: "s1", id: "main.doc", value: "# Plan")

    #expect(
      rendering.action(for: Self.event(on: "main.doc", .change(edit)))
        == .edited("# Plan\nShip it now"))
    #expect(rendering.action(for: Self.event(on: "main.doc", .change(value))) == nil)
    #expect(rendering.action(for: Self.event(on: "main.other", .change(edit))) == nil)
  }

  @Test func `a document gives a new comment and an edited note`() {
    let rendering = Self.rendering()
    let new = CommentEvent(
      surface: "s1", id: "main.doc", target: .quote("Ship it", at: 7), note: "When?")
    let edited = CommentEvent(
      surface: "s1", id: "main.doc", target: .existing("c1"), note: "Soon.")

    #expect(
      rendering.action(for: Self.event(on: "main.doc", .comment(new)))
        == .commented("Ship it", 7, "When?"))
    #expect(
      rendering.action(for: Self.event(on: "main.doc", .comment(edited)))
        == .noted("c1", "Soon."))
    #expect(rendering.action(for: Self.event(on: "main.other", .comment(new))) == nil)
  }

  @Test func `a document gives the id of a comment deleted and whether editing began`() {
    let rendering = Self.rendering()
    let deleted = UncommentEvent(surface: "s1", id: "main.doc", comment: "c1")
    let began = EditingEvent(surface: "s1", id: "main.doc", on: true)
    let ended = EditingEvent(surface: "s1", id: "main.doc", on: false)

    #expect(
      rendering.action(for: Self.event(on: "main.doc", .uncomment(deleted)))
        == .uncommented("c1"))
    #expect(
      rendering.action(for: Self.event(on: "main.doc", .editing(began))) == .editing(true)
    )
    #expect(
      rendering.action(for: Self.event(on: "main.doc", .editing(ended)))
        == .editing(false))
    #expect(rendering.action(for: Self.event(on: "main.other", .editing(began))) == nil)
    #expect(
      rendering.action(for: Self.event(on: "main.other", .uncomment(deleted))) == nil)
  }

  @Test func `a document answers none of another kind's events`() {
    let rendering = Self.rendering()
    let select = ItemEvent(surface: "s1", id: "main.doc", item: "x")

    #expect(rendering.action(for: Self.event(on: "main.doc", .select(select))) == nil)
    #expect(
      rendering.action(
        for: Self.event(
          on: "main.doc",
          .toggle(ToggleEvent(surface: "s1", id: "main.doc", collapsed: true))
        )) == nil)
  }

  @Test func `every prop the wire's doc props hold has a call on Doc`() throws {
    let node = try #require(
      Page<Never>(
        main: Doc("# Plan")
          .edit().comment()
          .comments([DocMarginComment(id: "c1", quote: "Plan", at: 2, note: "Name it.")])
          .jump(DocHeadingJump(heading: 0, n: 1))
      ).render().regions.main)
    let props = try #require(node.docProps)

    for child in Mirror(reflecting: props).children {
      let name = child.label ?? "?"
      if name == "otherFields" {
        #expect(
          (child.value as? [String: JSONValue])?.isEmpty == true, "\(name) is empty")
      } else if case Optional<Any>.none = child.value {
        Issue.record("`DocProps.\(name)` is not set by any call on `Doc`")
      } else if let list = child.value as? [DocComment], list.isEmpty {
        Issue.record("`DocProps.\(name)` is not set by any call on `Doc`")
      }
    }
  }
}
