import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// What a page of the SDK's kinds lowers to, and which action each event its handlers
/// answer gives.
struct RenderTests {
  /// What the counter, a child feature, sends.
  enum CounterAction: Equatable {
    case decrement
    case increment
  }

  /// What a panel, a feature holding the counter, sends.
  enum PanelAction: Equatable {
    case close
    case counter(CounterAction)
  }

  /// What the page sends.
  enum AppAction: Equatable {
    case counter(CounterAction)
    case open(String)
    case panel(PanelAction)
    case refresh
    case rename
    case retry
    case tab(String)
    case wrap(checked: Bool)
  }

  /// The page's nodes as the wire carries them, written by hand.
  static let pageRegions = SurfaceRegions(
    main: Node(
      id: "main", kind: "col", props: ["gap": "sm"],
      children: [
        Node(
          id: "main.0", kind: "tabs",
          props: [
            "active": "files",
            "items": [
              ["id": "files", "label": "Files"], ["id": "logs", "label": "Logs"],
            ],
          ]),
        Node(
          id: "main.1", kind: "card",
          props: [
            "end": "main.1.end", "head": "Build", "meta": "2 min", "status": "done",
          ],
          children: [
            Node(
              id: "main.1.0", kind: "text",
              props: [
                "actions": [
                  "dblclick": "dblclick", "menu": [["id": "rename", "label": "Rename"]],
                ],
                "text": "Done",
              ]),
            Node(
              id: "main.1.1", kind: "row",
              children: [
                Node(
                  id: "main.1.1.0", kind: "button",
                  props: ["actions": ["click": "click"], "text": "−"]),
                Node(id: "main.1.1.1", kind: "text", props: ["text": "3"]),
                Node(
                  id: "main.1.1.plus", kind: "button",
                  props: ["actions": ["click": "click"], "key": "plus", "text": "+"]),
              ]),
            Node(
              id: "main.1.end", kind: "button",
              props: [
                "actions": ["click": "click"], "key": "end", "size": "sm",
                "text": "Refresh", "variant": "quiet",
              ]),
          ]),
      ]),
    dock: Node(
      id: "dock", kind: "row",
      children: [
        Node(
          id: "dock.0", kind: "button",
          props: ["actions": ["click": "wrap"], "text": "Wrap"])
      ]))

  /// The counter, a child feature's view.
  static func counter(count: Int) -> some Element<CounterAction> {
    Row {
      Button("−", action: .decrement)
      "\(count)"
      Button("+", action: .increment).id("plus")
    }
  }

  /// A page of the real kinds, with a handler of each sort and a mapped child.
  static func page(showsCounter: Bool = true) -> Page<AppAction> {
    Page(
      main: Col(spacing: .sm) {
        Tabs(
          [TabsItem("Files", id: "files"), TabsItem("Logs", id: "logs")],
          selection: "files"
        )
        .onSelect { .tab($0) }
        Card("Build", meta: "2 min") {
          Text("Done")
            .onDoubleClick(.open("log"))
            .onMenu("rename", label: "Rename", action: .rename)
          if showsCounter {
            counter(count: 3).map(AppAction.counter)
          }
        } end: {
          Button("Refresh", action: .refresh).variant(.quiet).controlSize(.sm)
        }
        .status(.done)
      },
      dock: Row {
        Button("Wrap")
          .gestures(click: "wrap")
          .onAction("wrap") { .wrap(checked: $0.checked == true) }
      })
  }

  /// An event on the node `node`, as a session routes it.
  static func event(on node: String, _ event: Event) -> RoutedEvent {
    RoutedEvent(surface: nil, node: node, event: event)
  }

  /// An `action` event of `act` on the node `node`.
  static func action(on node: String, _ act: String, checked: Bool = false) -> RoutedEvent
  {
    event(
      on: node, .action(ActionEvent(surface: "s1", id: node, act: act, checked: checked)))
  }

  /// Entry `index` of a long list, keyed `e<index>`: its text and a label that opens it.
  static func entry(_ index: Int, _ text: String) -> some Element<AppAction> {
    Col {
      Text(text)
      Text("tap").onClick(.open("e\(index)"))
    }
    .id("e\(index)")
  }

  /// A page whose `main` is a `Col` of `entries`, each as `entry(_:_:)` makes one.
  static func page(entries: [(Int, String)]) -> Page<AppAction> {
    Page(
      main: Col {
        for (index, text) in entries {
          Self.entry(index, text)
        }
      })
  }

  @Test
  func `a page lowers to the nodes written by hand`() {
    expectNoDifference(Self.page().render().regions, Self.pageRegions)
  }

  @Test
  func `the reconciler derives the ids the page lowers with`() throws {
    let regions = Self.page().render().regions
    var reconciler = Reconciler(surface: "s1")

    let operations = try reconciler.reconcile(regions)

    expectNoDifference(reconciler.document.regions, regions)
    #expect(operations.count == 2)
  }

  @Test
  func `two renders of a page give the same regions, which reconcile to nothing`() throws
  {
    var reconciler = Reconciler(surface: "s1")
    _ = try reconciler.reconcile(Self.page().render().regions)

    let again = Self.page().render().regions

    expectNoDifference(again, Self.page().render().regions)
    #expect(try reconciler.reconcile(again).isEmpty)
  }

  @Test
  func `each handler gives its action for its event`() {
    let rendering = Self.page().render()
    let item = ItemEvent(surface: "s1", id: "main.0", item: "logs")

    #expect(
      rendering.action(for: Self.event(on: "main.0", .select(item))) == .tab("logs"))
    #expect(
      rendering.action(for: Self.action(on: "main.1.0", "dblclick")) == .open("log"))
    #expect(rendering.action(for: Self.action(on: "main.1.0", "rename")) == .rename)
    #expect(rendering.action(for: Self.action(on: "main.1.end", "click")) == .refresh)
    #expect(
      rendering.action(for: Self.action(on: "dock.0", "wrap", checked: true))
        == .wrap(checked: true))
  }

  @Test
  func `a mapped child's handlers give the parent's action`() {
    let rendering = Self.page().render()

    #expect(
      rendering.action(for: Self.action(on: "main.1.1.0", "click"))
        == .counter(.decrement))
    #expect(
      rendering.action(for: Self.action(on: "main.1.1.plus", "click"))
        == .counter(.increment))
  }

  @Test
  func `an event no handler answers gives no action`() {
    let rendering = Self.page().render()
    let item = ItemEvent(surface: "s1", id: "main.1.0", item: "x")

    #expect(rendering.action(for: Self.action(on: "main.1.1.1", "click")) == nil)
    #expect(rendering.action(for: Self.action(on: "main.1.0", "click")) == nil)
    #expect(rendering.action(for: Self.event(on: "main.1.0", .select(item))) == nil)
    #expect(
      rendering.action(
        for: RoutedEvent(surface: nil, node: nil, event: .theme(ThemeEvent(dark: true))))
        == nil)
  }

  @Test
  func `the table holds the id of each node with a handler`() {
    let ids = Self.page().render().handlers.ids.sorted()

    expectNoDifference(
      ids, ["dock.0", "main.0", "main.1.0", "main.1.1.0", "main.1.1.plus", "main.1.end"])
  }

  @Test
  func `a page that names no handler has an empty table`() {
    let page = Page<AppAction>(
      main: Card {
        "Done"
      } header: {
        Text("Build")
        Text("2 min")
      })

    let rendering = page.render()

    #expect(rendering.handlers.isEmpty)
    expectNoDifference(
      rendering.regions,
      SurfaceRegions(
        main: Node(
          id: "main", kind: "card", props: ["head": "main.head"],
          children: [
            Node(id: "main.0", kind: "text", props: ["text": "Done"]),
            Node(
              id: "main.head", kind: "row", props: ["key": "head"],
              children: [
                Node(id: "main.head.0", kind: "text", props: ["text": "Build"]),
                Node(id: "main.head.1", kind: "text", props: ["text": "2 min"]),
              ]),
          ])))
  }

  @Test
  func `a page fills only the regions it is given`() throws {
    let overlay = Page<AppAction>(
      main: Text("Body"),
      layer: Card("Confirm") {
        Button("OK", action: .refresh)
      })
    let rendering = overlay.render()
    var reconciler = Reconciler(surface: "s1")

    expectNoDifference(
      rendering.regions,
      SurfaceRegions(
        main: Node(id: "main", kind: "text", props: ["text": "Body"]),
        layer: Node(
          id: "layer", kind: "card", props: ["head": "Confirm"],
          children: [
            Node(
              id: "layer.0", kind: "button",
              props: ["actions": ["click": "click"], "text": "OK"])
          ])))
    #expect(rendering.action(for: Self.action(on: "layer.0", "click")) == .refresh)
    _ = try reconciler.reconcile(rendering.regions)
    expectNoDifference(reconciler.document.regions, rendering.regions)
    expectNoDifference(
      Page<AppAction>(layer: Text("Only")).render().regions,
      SurfaceRegions(layer: Node(id: "layer", kind: "text", props: ["text": "Only"])))
  }

  @Test
  func `a node's own actions win over what its handlers add`() {
    let page = Page<AppAction>(
      main: Text("Done")
        .gestures(click: "launch", menu: ["rename", .separator])
        .onClick(.open("log"))
        .onMenu("rename", label: "Rename", action: .rename))

    let rendering = page.render()

    expectNoDifference(
      rendering.regions.main?.props["actions"],
      ["click": "launch", "menu": ["rename", "-"]])
    #expect(rendering.action(for: Self.action(on: "main", "launch")) == .open("log"))
    #expect(rendering.action(for: Self.action(on: "main", "click")) == nil)
  }

  @Test
  func `a menu row written as a dash is the separator`() {
    #expect(MenuItem.separator == "-")
  }

  /// The rows of the lists page's `f5` right-click menu (`lists.ts:55`) and its sort menu
  /// (`lists.ts:337`), which record one key as a string and as a list of one.
  @Test
  func `a menu row's keys go out in the form they were given, a button's as a list`() {
    let page = Page<AppAction>(
      main: Row {
        Text("deploy-notes")
          .gestures(menu: [
            MenuItem("open", label: "Open", icon: "file").keyboardShortcut("enter"),
            MenuItem("reveal", label: "Open folder", icon: "folder")
              .keyboardShortcut("cmd", "alt", "R"),
            MenuItem("deploy", label: "Last run").keyboardShortcut(["D"]),
          ])
          .id("rows")
        Button("Stop").keyboardShortcut("esc").id("string")
        Button("Refresh").keyboardShortcut(["r"]).id("list")
        Button("Send").keyboardShortcut("cmd", "enter").id("several")
      })
    let nodes = page.render().regions.main?.children ?? []

    expectNoDifference(
      nodes.first?.props["actions"],
      [
        "menu": [
          ["id": "open", "label": "Open", "icon": "file", "keys": "enter"],
          [
            "id": "reveal", "label": "Open folder", "icon": "folder",
            "keys": ["cmd", "alt", "R"],
          ],
          ["id": "deploy", "label": "Last run", "keys": ["D"]],
        ]
      ])
    expectNoDifference(
      nodes.dropFirst().map { $0.props["keys"] }, [["esc"], ["r"], ["cmd", "enter"]])
  }

  /// The reference types `keys` as a list on a button (`input.md`), a table's button
  /// cell and action, a picker action, a suggestion and a tool button, so the one-string
  /// overload sends a list of one, as the other two do; a menu row takes either form
  /// (`lists.md`), so its overload sends the string as written.
  @Test
  func `every overload of a list-only keys prop sends a list`() {
    let page = Page<AppAction>(
      main: Col {
        Table(
          columns: [], rows: []
        ).bar([
          TableButton("A", act: "a").keyboardShortcut("esc"),
          TableButton("B", act: "b").keyboardShortcut(["esc"]),
          TableButton("C", act: "c").keyboardShortcut("cmd", "enter"),
        ]).id("table")
        Picker(items: []).actions([
          PickerAction("A", id: "a").keyboardShortcut("esc"),
          PickerAction("B", id: "b").keyboardShortcut(["esc"]),
          PickerAction("C", id: "c").keyboardShortcut("cmd", "enter"),
        ]).id("picker")
        Suggestions([
          SuggestionsItem("A", id: "a").keyboardShortcut("esc"),
          SuggestionsItem("B", id: "b").keyboardShortcut(["esc"]),
          SuggestionsItem("C", id: "c").keyboardShortcut("cmd", "enter"),
          SuggestionsItem("D", id: "d").keyboardShortcut([]),
        ]).id("suggestions")
        Tool("bash", title: "Run", status: .done).tools([
          ToolButton("a").keyboardShortcut("esc"),
          ToolButton("b").keyboardShortcut(["esc"]),
          ToolButton("c").keyboardShortcut("cmd", "enter"),
        ]).id("tool")
        Editor().buttons([
          EditorButton("a").keyboardShortcut("esc"),
          EditorButton("b").keyboardShortcut(["esc"]),
          EditorButton("c").keyboardShortcut("cmd", "enter"),
        ]).id("editor")
      })
    let nodes = page.render().regions.main?.children ?? []

    func keys(_ node: Int, _ prop: String) -> [JSONValue?] {
      guard case .array(let entries)? = nodes[node].props[prop] else {
        return []
      }
      return entries.map {
        guard case .object(let fields) = $0 else {
          return nil
        }
        return fields["keys"]
      }
    }
    let list: [JSONValue?] = [["esc"], ["esc"], ["cmd", "enter"]]
    expectNoDifference(keys(0, "bar"), list)
    expectNoDifference(keys(1, "actions"), list)
    expectNoDifference(keys(2, "items"), list + [[]])
    expectNoDifference(keys(3, "tools"), list)
    expectNoDifference(keys(4, "buttons"), list)
  }

  @Test
  func `the later of two handlers for one event wins`() {
    let page = Page<AppAction>(
      main: Row {
        Button("Refresh", action: .refresh).onClick(.rename)
        Text("Done").onClick(.refresh).onClick(.open("log"))
      })

    let rendering = page.render()

    expectNoDifference(
      rendering.regions.main?.children.map { $0.props["actions"] },
      [["click": "click"], ["click": "click"]])
    #expect(rendering.action(for: Self.action(on: "main.0", "click")) == .rename)
    #expect(rendering.action(for: Self.action(on: "main.1", "click")) == .open("log"))
  }

  @Test
  func `a handler in a slot answers on the slot's id`() {
    let page = Page<AppAction>(
      main: Card {
        "Done"
      } header: {
        Button("Build", action: .open("build"))
      } end: {
        Button("Refresh", action: .refresh)
      })

    let rendering = page.render()

    expectNoDifference(
      rendering.regions.main?.props, ["end": "main.end", "head": "main.head"])
    #expect(
      rendering.action(for: Self.action(on: "main.head", "click")) == .open("build"))
    #expect(rendering.action(for: Self.action(on: "main.end", "click")) == .refresh)
    expectNoDifference(rendering.handlers.ids.sorted(), ["main.end", "main.head"])
  }

  @Test
  func `loops and branches lower their children in order`() {
    enum Phase {
      case building
      case done
    }
    func page(phase: Phase, failed: Bool) -> Page<AppAction> {
      Page(
        main: Col {
          for name in ["a", "b"] {
            Text(name).id(name)
          }
          if failed {
            "failed"
          } else {
            "passed"
          }
          switch phase {
          case .building:
            Text("building")
          case .done:
            Button("Open", action: .open("log"))
          }
        })
    }

    let first = page(phase: .building, failed: false).render()
    let second = page(phase: .done, failed: true).render()

    expectNoDifference(
      first.regions.main?.children.map(\.id), ["main.a", "main.b", "main.2", "main.3"])
    expectNoDifference(
      first.regions.main?.children.map { $0.props["text"] },
      ["a", "b", "passed", "building"])
    expectNoDifference(
      second.regions.main?.children.map { $0.props["text"] },
      ["a", "b", "failed", "Open"])
    #expect(first.action(for: Self.action(on: "main.3", "click")) == nil)
    #expect(second.action(for: Self.action(on: "main.3", "click")) == .open("log"))
  }

  @Test
  func `a branch not taken leaves its nodes and handlers out`() throws {
    var reconciler = Reconciler(surface: "s1")
    _ = try reconciler.reconcile(Self.page().render().regions)

    let rendering = Self.page(showsCounter: false).render()
    _ = try reconciler.reconcile(rendering.regions)

    expectNoDifference(
      rendering.regions.main?.children[1].children.map(\.id), ["main.1.0", "main.1.end"])
    expectNoDifference(reconciler.document.regions, rendering.regions)
    expectNoDifference(
      rendering.handlers.ids.sorted(), ["dock.0", "main.0", "main.1.0", "main.1.end"])
    #expect(rendering.action(for: Self.action(on: "main.1.1.plus", "click")) == nil)
  }

  @Test
  func `a node's place in its row and its size go out as the reference's props`() throws {
    let page = Page<AppAction>(
      main: Row {
        Text("Log")
          .basis(.fraction(0.5))
          .frame(minWidth: .characters(20), maxHeight: .lines(3))
        Text("Status").basis(.content).frame(maxWidth: .fraction(0.25)).id(7)
      })
    let regions = page.render().regions
    var reconciler = Reconciler(surface: "s1")

    expectNoDifference(
      regions.main?.children,
      [
        Node(
          id: "main.0", kind: "text",
          props: [
            "basis": 0.5, "max": ["h": "3lines"], "min": ["w": "20ch"], "text": "Log",
          ]),
        Node(
          id: "main.7", kind: "text",
          props: ["basis": "content", "key": 7, "max": ["w": 0.25], "text": "Status"]),
      ])
    _ = try reconciler.reconcile(regions)
    expectNoDifference(reconciler.document.regions, regions)
  }

  @Test
  func `an act with a value answers that value before the act alone`() {
    let page = Page<AppAction>(
      main: Text("Sort")
        .onAction("sort", action: .refresh)
        .onAction("sort=name", action: .rename))
    let rendering = page.render()
    let byName = ActionEvent(surface: "s1", id: "main", act: "sort", value: "name")
    let byAge = ActionEvent(surface: "s1", id: "main", act: "sort", value: "age")

    #expect(rendering.action(for: Self.event(on: "main", .action(byName))) == .rename)
    #expect(rendering.action(for: Self.event(on: "main", .action(byAge))) == .refresh)
  }

  @Test
  func `a mapped page sends the parent's actions`() {
    let page = Page<CounterAction>(main: Self.counter(count: 0)).map(AppAction.counter)

    #expect(
      page.render().action(for: Self.action(on: "main.0", "click"))
        == .counter(.decrement))
  }

  @Test
  func `a mapped page maps every region's handlers`() {
    let page = Page<CounterAction>(
      main: Self.counter(count: 0),
      dock: Button("−", action: .decrement),
      layer: Button("+", action: .increment)
    )
    .map(AppAction.counter)

    let rendering = page.render()

    #expect(
      rendering.action(for: Self.action(on: "main.plus", "click")) == .counter(.increment)
    )
    #expect(
      rendering.action(for: Self.action(on: "dock", "click")) == .counter(.decrement))
    #expect(
      rendering.action(for: Self.action(on: "layer", "click")) == .counter(.increment))
  }

  @Test
  func `a mapped node inside a mapped parent maps through both`() {
    let panel = Col {
      Self.counter(count: 0).map(PanelAction.counter)
      Button("Close", action: .close)
    }
    let page = Page<AppAction>(main: panel.map(AppAction.panel))

    let rendering = page.render()

    #expect(
      rendering.action(for: Self.action(on: "main.0.plus", "click"))
        == .panel(.counter(.increment)))
    #expect(rendering.action(for: Self.action(on: "main.1", "click")) == .panel(.close))
  }

  @Test
  func `a map runs its transform only when a handler fires`() {
    var calls = 0
    let page = Page<CounterAction>(main: Self.counter(count: 0)).map { action in
      calls += 1
      return AppAction.counter(action)
    }

    _ = page.render()
    let rendering = page.render()
    #expect(calls == 0)

    #expect(
      rendering.action(for: Self.action(on: "main.plus", "click")) == .counter(.increment)
    )
    #expect(calls == 1)
  }

  @Test
  func `a hovercard goes out as a tree without ids, each slot's child keyed by its slot`()
  {
    let page = Page<AppAction>(
      main: Text("Build")
        .hovercard(
          Card {
            "Done"
          } header: {
            Text("Build")
          } end: {
            Text("2 min")
          }))

    expectNoDifference(
      page.render().regions.main?.props["hovercard"],
      [
        "k": "card",
        "c": [
          ["k": "text", "p": ["text": "Done"]],
          ["k": "text", "p": ["key": "head", "text": "Build"]],
          ["k": "text", "p": ["key": "end", "text": "2 min"]],
        ],
      ])
  }

  @Test
  func `a string of any sort among the children is a text child`() {
    let name = "build.log"
    let page = Page<AppAction>(
      main: Row {
        name
        name.dropLast(4)
      })

    expectNoDifference(
      page.render().regions.main?.children.map { $0.props["text"] },
      ["build.log", "build"])
  }

  // MARK: Handlers' actions and the rows they add

  /// Follows Go's `TestHandlersReachTheNode` and the TypeScript SDK's test of a button
  /// with `onClick`, which asks for the click action.
  @Test
  func `a button with a click handler asks for the click action`() {
    let rendering = Page<AppAction>(main: Button("Go").onClick(.refresh)).render()

    expectNoDifference(
      rendering.regions.main,
      Node(
        id: "main", kind: "button",
        props: ["actions": ["click": "click"], "text": "Go"]))
    #expect(rendering.action(for: Self.action(on: "main", "click")) == .refresh)
  }

  /// Follows the Python test that a click handler names the click action unless the node
  /// does, and the TypeScript SDK's test of click, double-click and menu handlers.
  @Test
  func `a click, a double click and a menu row name their acts in the node's actions`() {
    let click = Page<AppAction>(main: Text("x").onClick(.refresh)).render()
    expectNoDifference(click.regions.main?.props["actions"], ["click": "click"])

    let own = Page<AppAction>(
      main: Text("x")
        .gestures(click: "open", menu: ["copy"])
        .onClick(.refresh)
        .onDoubleClick(.rename)
    ).render()
    expectNoDifference(
      own.regions.main?.props["actions"],
      ["click": "open", "dblclick": "dblclick", "menu": ["copy"]])
    #expect(own.action(for: Self.action(on: "main", "open")) == .refresh)
    #expect(own.action(for: Self.action(on: "main", "click")) == nil)
    #expect(own.action(for: Self.action(on: "main", "dblclick")) == .rename)

    let all = Page<AppAction>(
      main: Text("x")
        .onClick(.refresh)
        .onDoubleClick(.rename)
        .onMenu("rerun", action: .open("log"))
        .gestures(menu: ["copy"])
    ).render()
    expectNoDifference(
      all.regions.main?.props["actions"],
      ["click": "click", "dblclick": "dblclick", "menu": ["copy", "rerun"]])
    #expect(all.action(for: Self.action(on: "main", "rerun")) == .open("log"))
  }

  /// Follows the Python test that menu handlers add their names once.
  @Test
  func `a menu row is added once, beside the rows the node lists`() {
    let rendering = Page<AppAction>(
      main: Text("x")
        .gestures(menu: ["rerun"])
        .onMenu("rerun", action: .refresh)
        .onMenu("sort=name", action: .rename)
    ).render()
    let sorted = ActionEvent(surface: "s1", id: "main", act: "sort", value: "name")

    expectNoDifference(
      rendering.regions.main?.props["actions"], ["menu": ["rerun", "sort=name"]])
    #expect(rendering.action(for: Self.action(on: "main", "rerun")) == .refresh)
    #expect(rendering.action(for: Self.event(on: "main", .action(sorted))) == .rename)
  }

  /// Follows Go's `TestOnMenuKeepsRichEntries`, the Python test that rich menu entries
  /// keep their handlers once and the TypeScript SDK's test that rich `actions.menu` rows
  /// keep their shape. A row of the shape `MenuItem` writes (an id, a label, an icon) is
  /// one shape; the ports' own rows, given by `prop(_:_:)` (the TypeScript and Python
  /// SDKs' `id`, `icon` and `keys`, Go's `id` and `icon` with no label), are others, and
  /// each stays as given when a handler names its act.
  @Test
  func `a menu row of its own shape is kept, and a handler adds only the acts it lacks`()
  {
    let open = MenuItem("open", label: "Open", icon: "file")
    let rendering = Page<AppAction>(
      main: Text("deploy.log")
        .gestures(menu: [open, .separator])
        .onMenu("open", action: .open("log"))
        .onMenu("trash", action: .rename)
    ).render()
    let ports = Page<AppAction>(
      main: Text("deploy.log")
        .prop(
          "actions",
          [
            "menu": [
              ["id": "open", "icon": "file", "keys": "ctrl+o"],
              ["id": "copy", "icon": "copy"],
            ]
          ]
        )
        .onMenu("open", action: .open("log"))
        .onMenu("copy", label: "Copy", action: .refresh)
        .onMenu("trash", action: .rename)
    ).render()

    expectNoDifference(
      rendering.regions.main?.props["actions"],
      ["menu": [["icon": "file", "id": "open", "label": "Open"], "-", "trash"]])
    expectNoDifference(
      ports.regions.main?.props["actions"],
      [
        "menu": [
          ["id": "open", "icon": "file", "keys": "ctrl+o"],
          ["id": "copy", "icon": "copy"],
          "trash",
        ]
      ])
    #expect(rendering.action(for: Self.action(on: "main", "trash")) == .rename)
    #expect(rendering.action(for: Self.action(on: "main", "open")) == .open("log"))
    #expect(ports.action(for: Self.action(on: "main", "copy")) == .refresh)
  }

  /// Follows Go's `TestOnHoldAddsNamesBesideMenu`, the Python test that hold handlers
  /// add their names once and the TypeScript SDK's test that they add them to
  /// `actions.hold` beside the menu.
  @Test
  func `a hold handler adds its row to the hold menu once, beside the menu's`() {
    let copy = MenuItem("copy", label: "Copy", icon: "copy")
    let rich = Page<AppAction>(
      main: Text("x")
        .gestures(menu: ["copy"], hold: [copy, .separator])
        .onHold("copy", action: .refresh)
        .onHold("retry", action: .retry)
    ).render()
    let named = Page<AppAction>(
      main: Text("x")
        .gestures(menu: ["copy"], hold: ["copy"])
        .onHold("copy", action: .refresh)
        .onHold("retry", action: .retry)
    ).render()
    let ports = Page<AppAction>(
      main: Text("x")
        .prop("actions", ["hold": [["id": "copy", "icon": "copy", "keys": "c"]]])
        .onHold("copy", action: .refresh)
        .onHold("retry", action: .retry)
    ).render()
    let alone = Page<AppAction>(
      main: Text("x").onHold("retry", label: "Retry", action: .retry)
    )
    .render()

    expectNoDifference(
      rich.regions.main?.props["actions"],
      [
        "hold": [["icon": "copy", "id": "copy", "label": "Copy"], "-", "retry"],
        "menu": ["copy"],
      ])
    expectNoDifference(
      named.regions.main?.props["actions"],
      ["hold": ["copy", "retry"], "menu": ["copy"]])
    expectNoDifference(
      alone.regions.main?.props["actions"],
      ["hold": [["id": "retry", "label": "Retry"]]])
    expectNoDifference(
      ports.regions.main?.props["actions"],
      ["hold": [["id": "copy", "icon": "copy", "keys": "c"], "retry"]])
    #expect(named.action(for: Self.action(on: "main", "retry")) == .retry)
  }

  /// Follows the Rust SDK, whose later handler of an act wins the route and which never
  /// moves a row: of handlers that give a row for one act to one menu, the last one's row
  /// replaces the first's in its place, with its action, and the other menu's rows are
  /// its own.
  @Test
  func `of two handlers for one act the later wins, row and action`() {
    let rendering = Page<AppAction>(
      main: Text("x")
        .onMenu("go", label: "First", action: .refresh)
        .onMenu("stay", action: .retry)
        .onMenu("go", label: "Second", action: .rename)
        .onHold("go", label: "Held", action: .retry)
        .onHold("stay", action: .retry)
        .onHold("go", label: "Holding", action: .open("held"))
    ).render()

    expectNoDifference(
      rendering.regions.main?.props["actions"],
      [
        "hold": [["id": "go", "label": "Holding"], "stay"],
        "menu": [["id": "go", "label": "Second"], "stay"],
      ])
    #expect(rendering.action(for: Self.action(on: "main", "go")) == .open("held"))
  }

  // MARK: Props given by name

  /// Follows the Python test of common props and untyped extras and Go's
  /// `TestUntypedPropsOverride`, on a `Text`, since no `Badge` is built yet: a prop given
  /// by `prop(_:_:)` is added beside the modifiers', one given again wins, and a `null`
  /// one is never sent, as the reference reads it as absent (`protocol/documents.md`).
  @Test
  func `a prop given by name is added beside the modifiers' and wins when given later`() {
    let page = Page<AppAction>(
      main: Text("v1")
        .tone(.accent).id(3).frame(minWidth: .characters(9)).basis(.content)
        .hidden(false).prop("future", [1, 2]))
    let override = Page<AppAction>(
      main: Text("x").tone(.accent).prop("tone", .null).prop("future", 1))

    expectNoDifference(
      page.render().regions.main?.props,
      [
        "text": "v1", "key": 3, "tone": "accent", "hidden": false, "basis": "content",
        "min": ["w": "9ch"], "future": [1, 2],
      ])
    expectNoDifference(
      override.render().regions.main?.props, ["text": "x", "future": 1])
  }

  /// Follows the Python test that `None` props and children are dropped, on a `Text`,
  /// since no `Rule` is built yet: Swift has no `None`, so a prop that is `nil` is
  /// removed and a child that is not there is a branch of the builder that is not taken.
  @Test
  func `a nil prop is removed and a child that is not there is left out`() {
    let missing: String? = nil
    let page = Page<AppAction>(
      main: Col {
        if let missing {
          Text(missing)
        }
        Text("rule")
      })
    let unmarked = Text<AppAction>("x").mark(.pick).mark(nil)

    expectNoDifference(page.render().regions.main?.children.map(\.id), ["main.0"])
    expectNoDifference(
      Page(main: unmarked).render().regions.main?.props, ["text": "x"])
  }

  @Test
  func `a later tone of nil removes an earlier tone`() {
    let text = Text<AppAction>("Deploy").tone(.error).tone(nil)

    expectNoDifference(Page(main: text).render().regions.main?.props, ["text": "Deploy"])
  }

  // MARK: Slots and long lists, through the reconciler

  /// Follows the Rust test that a render builds and diffs only what changed, without
  /// its count of the nodes visited, which is the Rust SDK's cache of what it built:
  /// `Page` builds every node of its page again at each `render`, and the reconciler
  /// keeps the nodes it holds unbuilt when the view's are the same
  /// (`ReconcilerPortTests`).
  @Test
  func
    `a page of many entries with one edited reconciles to that edit, its handlers following`()
    throws
  {
    var entries = (0..<500).map { ($0, "entry \($0)") }
    var reconciler = Reconciler(surface: "s1")
    let first = Self.page(entries: entries).render()
    _ = try reconciler.reconcile(first.regions)

    entries[250].1 = "entry 250, edited"
    let second = Self.page(entries: entries).render()
    let operations = try reconciler.reconcile(second.regions)

    expectNoDifference(
      operations, [.text(id: "main.e250.0", mode: .append, text: ", edited")])
    // The same document and operations as views reconciled afresh.
    let fresh = try ReconciledDocument(second.regions)
    #expect(reconciler.document == fresh)
    #expect(
      operations
        == (try ReconciledDocument(first.regions)).operations(to: fresh, surface: "s1"))
    for index in [0, 250, 499] {
      #expect(
        second.action(for: Self.action(on: "main.e\(index).1", "click"))
          == .open("e\(index)"))
    }

    // A dropped entry is deleted, and its handlers go with it.
    let kept = Array(entries[..<499])
    let third = Self.page(entries: kept).render()
    #expect(try reconciler.reconcile(third.regions) == [.delete(id: "main.e499")])
    #expect(third.action(for: Self.action(on: "main.e499.1", "click")) == nil)
    #expect(third.action(for: Self.action(on: "main.e498.1", "click")) == .open("e498"))

    // The same page again gives nothing.
    let fourth = Self.page(entries: kept).render()
    #expect(try reconciler.reconcile(fourth.regions).isEmpty)
    #expect(fourth.action(for: Self.action(on: "main.e3.1", "click")) == .open("e3"))
  }

  /// Follows the Rust test that reordered and inserted children diff as when built
  /// afresh.
  @Test
  func `reordered and inserted entries give what pages rendered afresh give`() throws {
    let entries = (0..<6).map { ($0, "entry \($0)") }
    var reconciler = Reconciler(surface: "s1")
    let first = Self.page(entries: entries).render()
    _ = try reconciler.reconcile(first.regions)

    let next = [
      entries[3], entries[0], entries[1], (9, "new"), (4, "entry 4, edited"), entries[5],
    ]
    let second = Self.page(entries: next).render()
    let operations = try reconciler.reconcile(second.regions)

    let fresh = try ReconciledDocument(second.regions)
    #expect(reconciler.document == fresh)
    expectNoDifference(
      operations,
      try ReconciledDocument(first.regions).operations(to: fresh, surface: "s1"))
    for index in [0, 3, 4, 5, 9] {
      #expect(
        second.action(for: Self.action(on: "main.e\(index).1", "click"))
          == .open("e\(index)"))
    }
    #expect(second.action(for: Self.action(on: "main.e2.1", "click")) == nil)
  }

  /// Follows the Rust test that slotted nodes become keyed children sent by id, without
  /// its second `end`, which replaces the first: a Swift card takes each slot's content
  /// once, as the closure it is given.
  @Test
  func `a card's slotted nodes become keyed children, named by their ids`() {
    let page = Page<AppAction>(
      main: Col {
        Card {
          Text("body")
        } header: {
          Text("Jobs")
        } end: {
          Button("Refresh", action: .refresh)
        }
        .id("panel")
      })

    let rendering = page.render()
    let card = rendering.regions.main?.children.first

    #expect(card?.props["head"] == "main.panel.head")
    #expect(card?.props["end"] == "main.panel.end")
    expectNoDifference(
      card?.children.map(\.id), ["main.panel.0", "main.panel.head", "main.panel.end"])
    #expect(card?.children.last?.props["text"] == "Refresh")
    #expect(
      rendering.action(for: Self.action(on: "main.panel.end", "click")) == .refresh)
  }

  /// Follows the Rust test that text given after a slotted head drops the child: a prop
  /// given later wins over the slot's node, which is dropped.
  @Test
  func `a prop given after a slot's node replaces it`() {
    let page = Page<AppAction>(
      main: Card {
      } header: {
        Text("x")
      }
      .prop("head", "Plain"))

    let card = page.render().regions.main

    #expect(card?.props["head"] == "Plain")
    #expect(card?.children.isEmpty == true)
  }
}
