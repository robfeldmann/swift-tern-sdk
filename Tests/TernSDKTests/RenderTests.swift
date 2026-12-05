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
        Tabs([Tab("Files", id: "files"), Tab("Logs", id: "logs")], selection: "files")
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

  @Test
  func `a menu row's one key is a string, several a list`() {
    let page = Page<AppAction>(
      main: Text("deploy-notes")
        .gestures(menu: [
          MenuItem("open", label: "Open", icon: "file").keyboardShortcut("enter"),
          MenuItem("reveal", label: "Open folder", icon: "folder")
            .keyboardShortcut("cmd", "alt", "R"),
        ]))

    expectNoDifference(
      page.render().regions.main?.props["actions"],
      [
        "menu": [
          ["id": "open", "label": "Open", "icon": "file", "keys": "enter"],
          [
            "id": "reveal", "label": "Open folder", "icon": "folder",
            "keys": ["cmd", "alt", "R"],
          ],
        ]
      ])
  }

  @Test
  func `a typed modifier given nil removes the prop`() {
    let removed = Page<AppAction>(
      main: Text("x").tone(.accent).tone(nil).mark(.pick).mark(nil))

    expectNoDifference(removed.render().regions.main?.props, ["text": "x"])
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
}
