import TernCore
import TernSDK
import TernWire
import Testing

/// How `RecordedPage` compares a page with its recording: what it takes as the same, what
/// it still catches, and what it says when the page names what the recording lacks.
@Suite(.timeLimit(.minutes(1)))
struct RecordedPageTests {
  /// The tabs of the lists page's screen `tabs`, the tab `selection` active.
  static func tabs(selection: String) -> Tabs<SampleAction> {
    Tabs(
      [
        TabsItem("Files", id: "files"),
        TabsItem([TextSpan("Commits "), TextSpan("12", .muted)], id: "commits"),
        TabsItem("Checks", id: "checks"),
      ],
      selection: selection
    )
    .variant(.underline)
    .id("tabs")
  }

  /// The text page's linked file, its first run `open`.
  static func linkedFile(_ open: TextSpan) -> Text<SampleAction> {
    Text(
      open, TextSpan("main.ts", .path).link("file:///home/dev/acme/src/main.ts"),
      " from the tree."
    )
    .id("file")
  }

  @Test func `a plain run recorded as an object holding only its text is the string`()
    throws
  {
    let page = try RecordedPage("lists")

    page.expect(screen: "tabs", state: 0) { Self.tabs(selection: "files") }
    page.expect(screen: "tabs", state: 1) { Self.tabs(selection: "commits") }
  }

  @Test func `a styled span where the recording has a plain string fails the page`()
    throws
  {
    let page = try RecordedPage("text")

    page.expect(node: "main.linked-text.file") { Self.linkedFile("Open ") }
    withKnownIssue {
      page.expect(node: "main.linked-text.file") {
        Self.linkedFile(TextSpan("Open ", .strong))
      }
    } matching: { issue in
      String(describing: issue).contains(#"prop spans is ["Open ","#)
    }
  }

  @Test
  func `one plain run matches a recorded list of one string, and a string does not`()
    throws
  {
    let page = try RecordedPage("text")

    page.expect(node: "main.math.intro") { Text(TextSpan("Some formulas:")).id("intro") }
    page.expect(node: "main.math.intro") {
      Text([TextSpan("Some formulas:")]).id("intro")
    }
    #expect(!RecordedPage.same(["Some formulas:"], "Some formulas:"))
    withKnownIssue {
      page.expect(node: "main.math.intro") { Text("Some formulas:").id("intro") }
    } matching: { issue in
      let said = String(describing: issue)
      return said.contains("main.math.intro: prop spans")
        || said.contains("prop text is absent")
    }
  }

  @Test func `an object holding only its text is that text's string, and nothing wider`()
  {
    let plain: JSONValue = ["t": "Commits "]

    #expect(RecordedPage.same(plain, "Commits "))
    #expect(RecordedPage.same("Commits ", plain))
    #expect(!RecordedPage.same(plain, "Commits"))
    #expect(!RecordedPage.same(["t": "Commits ", "s": "muted"], "Commits "))
    #expect(!RecordedPage.same("Commits ", ["t": "Commits ", "s": "muted"]))
    #expect(!RecordedPage.same(["text": "Commits "], "Commits "))
  }

  @Test(arguments: [
    "chrome", "data", "el", "input", "layout", "lists", "motion", "text", "work",
  ])
  func `a prop a later frame sets to null is gone from the replayed node`(
    page name: String
  ) throws {
    let page = try RecordedPage(name)

    var nulls: Set<String> = []
    for state in page.states {
      let regions = state.regions
      var pending = [regions.main, regions.dock, regions.layer].compactMap(\.self)
      while let node = pending.popLast() {
        for (prop, value) in node.props where value == .null {
          nulls.insert("\(node.id).\(prop)")
        }
        pending.append(contentsOf: node.children)
      }
    }
    #expect(nulls.isEmpty, "\(nulls.sorted().prefix(5))")
  }

  @Test func `a screen the recording lacks names its screens, a node its neighbours`()
    throws
  {
    let page = try RecordedPage("lists")

    withKnownIssue {
      page.expect(screen: "tabz") { Self.tabs(selection: "files") }
    } matching: { issue in
      String(describing: issue).contains("its screens are list, list-virtual,")
        && String(describing: issue).contains(", tabs, tabs-segmented,")
    }
    withKnownIssue {
      page.expect(node: "main.tabs.tabz") { Self.tabs(selection: "files") }
    } matching: { issue in
      String(describing: issue).contains("the nearest are main.tabs.tabs")
    }
  }
}
