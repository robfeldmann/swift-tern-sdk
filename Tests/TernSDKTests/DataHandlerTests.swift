import TernCore
import TernSDK
import TernWire
import Testing

/// The data page's handlers, each given the payload its reference page shows.
struct DataHandlerTests {
  /// What the page sends.
  enum DataAction: Equatable {
    case collapsed(String, Bool)
    case moved(Int)
    case opened(String)
    case picked([String])
    case promote(String)
    case removed
    case retried
    case selected(String)
    case sorted(String, TableSortDirection)
  }

  /// The page: an attachment, a carousel, a tree and a table, each under its key.
  static func rendering() -> Rendering<DataAction> {
    Page(
      main: Col {
        Attachment("a.pdf").removable()
          .onRemove(.removed).onRetry(.retried).id("file")
        Carousel(index: 0) {
          Media("a.png")
        }
        .onChange { .moved($0) }
        .id("slides")
        Tree([TreeNode("src", id: "src", icon: "folder", children: [])])
          .onToggle { .collapsed($0, $1) }
          .id("files")
        Table(
          columns: [TableColumn("name", sortable: true)],
          rows: [
            TableRow(
              "api", cells: ["name": .button(TableButton("Promote", act: "promote"))])
          ]
        )
        .onSelect { .selected($0) }
        .onActivate { .opened($0) }
        .onChange { .picked($0) }
        .onSort { .sorted($0.column, $0.direction) }
        .onAction("promote") { event in .promote(event.item ?? "") }
        .id("services")
      }
    )
    .render()
  }

  /// `event` on the node `node`.
  static func event(on node: String, _ event: Event) -> RoutedEvent {
    RoutedEvent(surface: nil, node: node, event: event)
  }

  /// An `action` event of `act` on `node`.
  static func action(
    on node: String, _ act: String, value: JSONValue? = nil, item: String? = nil
  ) -> RoutedEvent {
    event(
      on: node,
      .action(ActionEvent(surface: "s1", id: node, act: act, value: value, item: item)))
  }

  @Test func `an attachment answers its remove and its retry`() {
    let rendering = Self.rendering()

    #expect(rendering.action(for: Self.action(on: "main.file", "remove")) == .removed)
    #expect(rendering.action(for: Self.action(on: "main.file", "retry")) == .retried)
    #expect(rendering.action(for: Self.action(on: "main.file", "download")) == nil)
  }

  @Test func `a carousel gives the index it moved to`() {
    let rendering = Self.rendering()
    let moved = ChangeEvent(surface: "s1", id: "main.slides", value: 2)
    let picture = ChangeEvent(surface: "s1", id: "main.slides", value: "two")

    #expect(
      rendering.action(for: Self.event(on: "main.slides", .change(moved))) == .moved(2))
    #expect(rendering.action(for: Self.event(on: "main.slides", .change(picture))) == nil)
  }

  @Test func `a tree gives the item and whether it is folded`() {
    let rendering = Self.rendering()
    let folded = ToggleEvent(surface: "s1", id: "main.files", collapsed: true, key: "src")
    let unfolded = ToggleEvent(
      surface: "s1", id: "main.files", collapsed: false, key: "src")
    let keyless = ToggleEvent(surface: "s1", id: "main.files", collapsed: true)
    let unfolding = ToggleEvent(surface: "s1", id: "main.files", key: "src")
    let item = ToggleEvent(surface: "s1", id: "main.files", item: "src")

    #expect(
      rendering.action(for: Self.event(on: "main.files", .toggle(folded)))
        == .collapsed("src", true))
    #expect(
      rendering.action(for: Self.event(on: "main.files", .toggle(unfolded)))
        == .collapsed("src", false))
    #expect(rendering.action(for: Self.event(on: "main.files", .toggle(keyless))) == nil)
    #expect(
      rendering.action(for: Self.event(on: "main.files", .toggle(unfolding))) == nil)
    #expect(rendering.action(for: Self.event(on: "main.files", .toggle(item))) == nil)
    #expect(
      rendering.action(for: Self.event(on: "main.files.src", .toggle(folded))) == nil)
  }

  @Test func `a table gives the row selected and the row opened`() {
    let rendering = Self.rendering()
    let row = ItemEvent(surface: "s1", id: "main.services", item: "api")
    let number = ItemEvent(surface: "s1", id: "main.services", item: 3)

    #expect(
      rendering.action(for: Self.event(on: "main.services", .select(row)))
        == .selected("api"))
    #expect(
      rendering.action(for: Self.event(on: "main.services", .activate(row)))
        == .opened("api"))
    #expect(
      rendering.action(for: Self.event(on: "main.services", .select(number))) == nil)
    #expect(
      rendering.action(for: Self.event(on: "main.services", .activate(number))) == nil)
  }

  @Test
  func `a table gives the ids of the rows picked, and none for an empty list or object`()
  {
    let rendering = Self.rendering()
    let picks = ChangeEvent(
      surface: "s1", id: "main.services", value: ["billing", "web"])
    let none = ChangeEvent(surface: "s1", id: "main.services", value: [])
    let cleared = ChangeEvent(surface: "s1", id: "main.services", value: [:])
    let text = ChangeEvent(surface: "s1", id: "main.services", value: "billing")

    #expect(
      rendering.action(for: Self.event(on: "main.services", .change(picks)))
        == .picked(["billing", "web"]))
    #expect(
      rendering.action(for: Self.event(on: "main.services", .change(none))) == .picked([])
    )
    #expect(
      rendering.action(for: Self.event(on: "main.services", .change(cleared)))
        == .picked([]))
    #expect(rendering.action(for: Self.event(on: "main.services", .change(text))) == nil)
  }

  @Test func `a table gives the sort a header asks for`() {
    let rendering = Self.rendering()
    let ascending = JSONValue.object(["col": "age", "dir": "asc"])
    let descending = JSONValue.object(["col": "age", "dir": "desc"])

    #expect(
      rendering.action(for: Self.action(on: "main.services", "sort", value: ascending))
        == .sorted("age", .ascending))
    #expect(
      rendering.action(for: Self.action(on: "main.services", "sort", value: descending))
        == .sorted("age", .descending))
    #expect(rendering.action(for: Self.action(on: "main.services", "other")) == nil)
  }

  @Test func `a sort without a column is declined and a direction but desc is ascending`()
  {
    let rendering = Self.rendering()
    let noColumn = JSONValue.object(["dir": "asc"])
    let sideways = JSONValue.object(["col": "age", "dir": "sideways"])

    #expect(rendering.action(for: Self.action(on: "main.services", "sort")) == nil)
    #expect(
      rendering.action(for: Self.action(on: "main.services", "sort", value: "name"))
        == nil)
    #expect(
      rendering.action(for: Self.action(on: "main.services", "sort", value: noColumn))
        == nil)
    #expect(
      rendering.action(for: Self.action(on: "main.services", "sort", value: sideways))
        == .sorted("age", .ascending))
  }

  @Test func `a button cell gives its act with the row`() {
    let rendering = Self.rendering()

    #expect(
      rendering.action(
        for: Self.action(on: "main.services", "promote", item: "api-gateway"))
        == .promote("api-gateway"))
    #expect(rendering.action(for: Self.action(on: "main.services", "demote")) == nil)
  }
}
