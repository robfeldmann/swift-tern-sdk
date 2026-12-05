import TernCore
import TernSDK
import TernWire
import Testing

extension KindCoverage {
  /// The el page's kinds: each written kind's sample, and the kinds not written yet.
  static var el: PageKinds {
    PageKinds(unwritten: []) {
      p { "Saved" }
    }
  }
}

/// The reference's el page, rebuilt with the SDK's builders, against the recording of the
/// page as Tern's TypeScript SDK sent it.
@Suite(.timeLimit(.minutes(1)))
struct ElPageTests {
  /// What the form test's handlers send.
  enum FormAction: Equatable {
    /// The order, with the form's values when it was sent.
    case order(FormValues)
    /// The notify box flipped to `checked`, with the form's values after the flip.
    case notify(Bool, FormValues)
    /// The loose box flipped to `checked`.
    case loose(Bool)
  }

  /// The recording, replayed.
  let page: RecordedPage

  init() throws {
    page = try RecordedPage("el")
  }

  /// The `el props` screen's first two elements, as the recording's next frame changes
  /// them: the note `note` and the attributes' count `count` and `open`.
  static func props(
    note: El<SampleAction>, count: Int, open: Bool
  ) -> (El<SampleAction>, El<SampleAction>) {
    (
      note.id("note"),
      div { "attributes from the allowlist" }
        .data("count", count)
        .data("open", open)
        .ariaRole("note")
        .aria("live", "polite")
        .id("attrs")
    )
  }

  /// The `checked` screen's row, its box drawn checked when `checked` is true.
  static func checkedRow(_ checked: Bool) -> El<SampleAction> {
    label {
      input(type: .checkbox, name: "notify", value: "on").checked(checked).id("notify")
      span { "Email the team" }.id("t")
    }
    .class("opt")
    .id("row")
  }

  @Test func `tags`() {
    page.expect(screen: "tags") {
      div {
        div { "div: a block" }.id("div")
        div { span { "span: inline" }.id("span") }.id("span-host")
        p { "p: a paragraph" }.id("p")
        section { "section" }.accessibilityLabel("Build section").id("section")
        header { "header" }.id("header")
        footer { "footer" }.id("footer")
        nav { "nav" }.id("nav")
        aside { "aside" }.id("aside")
        main { "main" }.id("main")
        article { "article" }.id("article")
        figure { "figure" }.id("figure")
        blockquote { "blockquote" }.id("quote")
        h1 { "Heading 1" }.id("h1")
        h2 { "Heading 2" }.id("h2")
        h3 { "Heading 3" }.id("h3")
        h4 { "Heading 4" }.id("h4")
        pre { "pre  keeps   its spaces" }.id("pre")
        code { "code" }.id("code")
        kbd { "kbd" }.id("kbd")
        p {
          "Runs: "
          strong { "strong" }.id("strong")
          b { " b" }.id("b")
          em { " em" }.id("em")
          i { " i" }.id("i")
          del { " del" }.id("del")
          mark { " mark" }.id("mark")
        }
        .id("runs")
        hr().id("rule")
      }
      .class("tags")
      .id("tags")
    }
  }

  @Test func `lists and tables`() {
    page.expect(screen: "lists and tables") {
      div {
        ul {
          li { "build.log" }
            .gestures(click: "show", doubleClick: "edit", menu: ["copy", "open"])
            .id("build")
          li { "test.log" }.id("test")
        }
        .id("ul")
        ol {
          li { "first step" }.id("one")
          li { "second step" }.id("two")
        }
        .id("ol")
        dl {
          dt { "Branch" }.id("branch-t")
          dd { "main" }.id("branch-d")
          dt { "Status" }.id("status-t")
          dd { "failing" }.tone(.error).help("Two checks failed").id("status-d")
        }
        .class("facts")
        .id("facts")
        table {
          thead {
            tr {
              th { "Name" }.id("name")
              th { "Size" }.aria("sort", "descending").id("size")
            }
            .id("head-row")
          }
          .id("thead")
          tbody {
            tr {
              td { "api-gateway" }.id("n1")
              td { "4.2 MB" }.class("num").data("col", "size").id("s1")
            }
            .gestures(click: "open")
            .id("r1")
            tr { td { "spans two columns" }.colspan(2).id("wide") }.id("r2")
            tr {
              td { "spans two rows" }.rowspan(2).id("tall")
              td { "row 3" }.id("x3")
            }
            .id("r3")
            tr { td { "row 4" }.id("x4") }.id("r4")
          }
          .id("tbody")
        }
        .class("num")
        .id("table")
      }
      .id("lists")
    }
  }

  @Test func `el props`() {
    page.expect(screen: "el props", state: 0) {
      Col(spacing: .sm) {
        let (note, attrs) = Self.props(
          note: p { "Classed paragraph" }.class("note lead"), count: 3, open: true)
        note
        attrs
        div { "shared props" }
          .role("demo.note")
          .tone(.success)
          .mark("drop")
          .link("https://example.com/docs")
          .help("Hover tooltip")
          .accessibilityLabel("Demo note")
          .id("common")
        span { "hover me" }.hovercard(Text("A floating card")).id("hover")
        div { "hidden" }.hidden().id("hidden")
        Row(spacing: .sm) {
          span { "grow, shrink, basis, min, max" }
            .grow()
            .shrink(0)
            .basis(.fraction(0.5))
            .frame(minWidth: .characters(10), maxHeight: .lines(2))
            .id("sized")
          span { "click me" }.gestures(click: "show").id("click")
        }
        .id("flex")
      }
      .id("props")
    }
    page.expect(screen: "el props", state: 1) {
      Col(spacing: .sm) {
        let (note, attrs) = Self.props(
          note: h3 { "" }.class("title"), count: 4, open: false)
        note
        attrs
      }
      .id("props")
    }
  }

  @Test func `the form`() {
    page.expect(screen: "form") {
      form {
        p { "Select a size" }.id("q")
        div {
          label {
            input(type: .radio, name: "size", value: "s").checked().id("r-s")
            span { "Small" }.id("t-s")
          }
          .class("opt")
          .id("opt-s")
          label {
            input(type: .radio, name: "size", value: "m").id("r-m")
            span { "Medium" }.id("t-m")
          }
          .class("opt")
          .id("opt-m")
          label {
            input(type: .radio, name: "size", value: "l").disabled().id("r-l")
            span { "Large (sold out)" }.id("t-l")
          }
          .class("opt")
          .id("opt-l")
        }
        .ariaRole("radiogroup")
        .accessibilityLabel("Size")
        .id("sizes")
        div {
          label {
            input(type: .checkbox, name: "tags", value: "a").checked().id("c-a")
            span { "tag a" }.id("t-a")
          }
          .id("a")
          label {
            input(type: .checkbox, name: "tags", value: "b").id("c-b")
            span { "tag b" }.id("t-b")
          }
          .id("b")
        }
        .id("tags")
        label {
          input(type: .checkbox, name: "notify").id("c-notify")
          span { "Notify me" }.id("t-notify")
        }
        .id("notify")
        label {
          input(type: .checkbox, name: "off").checked().disabled().id("c-off")
          span { "Disabled, checked" }.id("t-off")
        }
        .id("off")
        input(type: .checkbox).checked().id("loose")
        div {
          button { "Order" }.class("primary").gestures(click: "submit").id("go")
          button { "Cancel" }.class("quiet").gestures(click: "cancel").id("cancel")
          button { "Delete" }.class("danger sm").gestures(click: "delete").id("delete")
        }
        .class("actions")
        .id("actions")
      }
      .class("order")
      .id("order")
    }
  }

  @Test func `checked`() {
    page.expect(screen: "checked", state: 0) { Self.checkedRow(false) }
    page.expect(screen: "checked", state: 1) { Self.checkedRow(true) }
  }

  @Test func `strings after a child are spans of their own, and an unknown tag is kept`()
    throws
  {
    let element: El<SampleAction> = El("video") {
      "a"
      "b"
      span { "c" }
      "d"
    }
    let node = try #require(Page(main: element).render().regions.main)

    #expect(node.props["tag"] == .string("video"))
    #expect(node.props["text"] == .string("ab"))
    #expect(node.children.count == 2)
    #expect(node.children.last?.props["tag"] == .string("span"))
    #expect(node.children.last?.props["text"] == .string("d"))
  }

  @Test func `a submit and a flip send the form's values`() {
    let values: [String: JSONValue] = ["size": "s", "notify": true]
    let element: El<FormAction> = form {
      input(type: .checkbox, name: "notify").onChange { .notify($0, $1) }.id("notify")
      input(type: .checkbox).onChange { .loose($0) }.id("loose")
      button { "Order" }.onSubmit { .order($0) }.id("go")
    }
    let rendering = Page(main: element).render()

    #expect(
      rendering.action(
        for: RoutedEvent(
          surface: nil, node: "main.go",
          event: .action(
            ActionEvent(surface: "s1", id: "main.go", act: "click", values: values))))
        == .order(FormValues(values)))
    #expect(
      rendering.action(
        for: RoutedEvent(
          surface: nil, node: "main.notify",
          event: .change(
            ChangeEvent(surface: "s1", id: "main.notify", checked: true, values: values)))
      )
        == .notify(true, FormValues(values)))
    #expect(
      rendering.action(
        for: RoutedEvent(
          surface: nil, node: "main.loose",
          event: .change(ChangeEvent(surface: "s1", id: "main.loose", checked: false))))
        == .loose(false))
  }

  @Test func `a flip without its checked state and a submit's other events send nothing`()
  {
    let element: El<FormAction> = form {
      input(type: .checkbox).onChange { .loose($0) }.id("loose")
      button { "Order" }.onSubmit { .order($0) }.id("go")
    }
    let rendering = Page(main: element).render()

    #expect(
      rendering.action(
        for: RoutedEvent(
          surface: nil, node: "main.loose",
          event: .change(ChangeEvent(surface: "s1", id: "main.loose", checked: nil))))
        == nil)
    #expect(
      rendering.action(
        for: RoutedEvent(
          surface: nil, node: "main.go",
          event: .action(ActionEvent(surface: "s1", id: "main.go", act: "menu"))))
        == nil)
    #expect(
      rendering.action(
        for: RoutedEvent(
          surface: nil, node: "main.go",
          event: .select(ItemEvent(surface: "s1", id: "main.go", item: "x"))))
        == nil)
  }

  @Test func `form values read a radio's pick, a lone box and a group of boxes`() {
    let values = FormValues([
      "size": "m", "notify": true, "tags": ["a", "c"], "none": .null,
    ])

    #expect(values.choice("size") == "m")
    #expect(values.choice("none") == nil)
    #expect(values.isChecked("notify"))
    #expect(!values.isChecked("size"))
    #expect(values.checkedValues("tags") == ["a", "c"])
    #expect(values.checkedValues("notify").isEmpty)
  }
}
