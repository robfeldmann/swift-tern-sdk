import TernCore
import TernSDK
import TernWire
import Testing

extension KindCoverage {
  /// The lists page's kinds: each written kind's sample, and the kinds not written yet.
  static var lists: PageKinds {
    PageKinds(
      unwritten: [
        "picker"
      ]
    ) {
      Tabs([TabsItem("Logs", id: "logs")], selection: "logs")
      Breadcrumb([BreadcrumbItem("acme", id: "acme")])
      Pager(page: 1, total: 30, size: 10)
      Nav([NavItem("Overview", id: "overview")], active: "overview")
      List {
        Item("Logs")
      }
      Menu("More", items: ["copy"])
      Menubar([MenubarMenu("File", id: "file", items: ["new"])])
    }
  }
}

/// The reference's lists page, rebuilt with the SDK's builders, against the recording of
/// the page as Tern's TypeScript SDK sent it.
@Suite(.timeLimit(.minutes(1)))
struct ListsPageTests {
  /// The recording, replayed.
  let page: RecordedPage

  init() throws {
    page = try RecordedPage("lists")
  }

  /// What `element`, as the only node of a page's `main`, makes of `event`, sent to it.
  static func action<Action>(
    of element: some Element<Action>, on event: Event
  ) -> Action? {
    let render = Page(main: Col { element.id("node") }).render()
    return render.action(for: RoutedEvent(surface: nil, node: "main.node", event: event))
  }

  /// The three levels of folders and the two leaves the breadcrumb screens share.
  static var folders: [BreadcrumbItem] {
    [
      BreadcrumbItem("acme", id: "acme", icon: "folder"),
      BreadcrumbItem("infra", id: "infra", icon: "folder"),
      BreadcrumbItem("k8s", id: "k8s", icon: "folder"),
    ]
  }

  @Test func `breadcrumb chevron`() {
    page.expect(screen: "breadcrumb chevron") {
      Breadcrumb(
        Self.folders + [
          BreadcrumbItem("clusters", id: "clusters"),
          BreadcrumbItem(
            "prod-eu", id: "prod-eu",
            href: "https://console.acme.dev/clusters/prod-eu"),
        ]
      )
      .variant(.chevron)
      .active("clusters")
      .id("where")
      Breadcrumb([
        BreadcrumbItem("work", id: "work"),
        BreadcrumbItem("src", id: "src"),
        BreadcrumbItem("main.ts", id: 2),
      ])
      .variant(.path)
      .id("path")
    }
  }

  @Test func `breadcrumb fold`() {
    let trail = ["acme", "infra", "k8s", "clusters", "prod-eu"]
    page.expect(screen: "breadcrumb fold") {
      Breadcrumb(trail.map { BreadcrumbItem($0, id: BreadcrumbID(stringLiteral: $0)) })
        .variant(.path)
        .max(2)
        .active("k8s")
        .id("folded")
      Breadcrumb(
        Self.folders + [
          BreadcrumbItem("clusters", id: "clusters"),
          BreadcrumbItem("prod-eu", id: "prod-eu"),
        ]
      )
      .variant(.chevron)
      .max(3)
      .open()
      .active("infra")
      .id("open")
    }
  }

  @Test func `breadcrumb long`() {
    page.expect(screen: "breadcrumb long") {
      Breadcrumb([
        BreadcrumbItem("observability-platform", id: "org"),
        BreadcrumbItem("ingest", id: "pipes"),
        BreadcrumbItem("observability-ingest-pipeline-eu-west", id: "leaf"),
      ])
      .id("long")
    }
  }

  @Test func `a breadcrumb's select event names the crumb as it was written`() {
    let element = Breadcrumb<String>([BreadcrumbItem("src", id: 2)]).onSelect {
      "go \($0)"
    }
    let event = Event.select(ItemEvent(surface: "s1", id: "main.node", item: .integer(2)))
    #expect(Self.action(of: element, on: event) == "go number(2)")
  }

  @Test func `pager range`() {
    page.expect(screen: "pager range") {
      Pager(page: 2, total: 312, size: 12, label: "rows").id("range")
      Pager(page: 1, total: 312, size: 12, label: "rows").help("Deploys, first page")
        .id("first")
      Pager(page: 26, total: 312, size: 12, label: "rows").id("last")
      Pager(page: 1, total: 3, size: 25, label: "deployments").id("single")
      Pager(page: 9_000, total: 1_048_576, size: 50, label: "rows").id("huge")
      Pager(page: 3, pages: 26).accessibilityLabel("Deploy pages").id("pages-only")
      Pager(page: 4, total: 312, size: 12, label: "rows").loading().id("loading")
      Pager(total: 0, size: 25, label: "rows").id("empty")
    }
  }

  @Test func `pager pages`() {
    page.expect(screen: "pager pages") {
      Pager(page: 1, pages: 26).variant(.pages).id("p1")
      Pager(page: 3, pages: 26).variant(.pages).id("p3")
      Pager(page: 13, pages: 26).variant(.pages).id("p13")
      Pager(page: 26, pages: 26).variant(.pages).id("p26")
      Pager(page: 2, pages: 3).variant(.pages).id("three")
      Pager(page: 1, pages: 1).variant(.pages).id("one")
      Pager(page: 263, total: 1_048_576, size: 2_000).variant(.pages).id("huge")
      Pager(page: 13, pages: 26).variant(.pages).loading().id("busy")
    }
  }

  @Test func `pager more`() {
    page.expect(screen: "pager more") {
      Pager(page: 1, total: 312, size: 50, label: "commits").variant(.more).id("first")
      Pager(page: 6, total: 312, size: 50, label: "commits").variant(.more).id("last")
      Pager(page: 7, total: 312, size: 50, label: "commits").variant(.more).id("done")
      Pager(page: 2, pages: 5).variant(.more).id("pages")
      Pager(size: 100, label: "events").variant(.more).id("nocount")
      Pager(page: 9_000, total: 1_048_576, size: 50, label: "rows").variant(.more)
        .id("huge")
    }
  }

  @Test func `pager more load`() {
    func feed(page: Int, loading: Bool) -> Pager<SampleAction> {
      Pager(page: page, total: 312, size: 50, label: "commits")
        .variant(.more).loading(loading).id("feed")
    }
    page.expect(screen: "pager more load", state: 0) { feed(page: 1, loading: false) }
    page.expect(screen: "pager more load", state: 1) { feed(page: 2, loading: true) }
    page.expect(screen: "pager more load", state: 2) { feed(page: 2, loading: false) }
  }

  @Test func `a pager's change event names the page`() {
    let element = Pager<String>(page: 1, pages: 3).onChange { "page \($0)" }
    let event = Event.change(
      ChangeEvent(surface: "s1", id: "main.node", value: .integer(3)))
    #expect(Self.action(of: element, on: event) == "page 3")
  }

  /// The nav's items, which both looks share.
  static var sections: [NavItem] {
    [
      NavItem("Overview", id: "overview").icon("eye"),
      NavItem("Deploys", id: "deploys").items([
        NavSubitem("Production", id: "production").detail("Live in each region")
          .icon("rocket"),
        NavSubitem("History", id: "history").detail("Full history, undos").icon(
          "history"),
        NavSubitem("Previews", id: "previews").detail(12).icon("eye"),
        NavSubitem("Hooks", id: "hooks").detail("Smoke tests before a push").icon("bolt"),
      ]),
    ]
  }

  @Test func `nav pills`() {
    let items =
      Self.sections + [
        NavItem("Usage", id: "usage").count("new"),
        NavItem("Issues", id: "issues").count(3),
      ]
    page.expect(screen: "nav pills", state: 0) {
      Nav(items, active: "production").variant(.pills).open("deploys").id("nav")
    }
    page.expect(screen: "nav pills", state: 1) {
      Nav(items, active: "usage").variant(.pills).id("nav")
    }
  }

  @Test func `nav links`() {
    page.expect(screen: "nav links") {
      Nav(
        Self.sections + [
          NavItem("Usage", id: "usage"),
          NavItem("Issues", id: "issues").icon("warning").count(3),
          NavItem("Settings", id: "settings").icon("jobs"),
        ],
        active: "production"
      )
      .variant(.links)
      .open("deploys")
      .id("pages")
    }
  }

  @Test func `a nav's select event names the item`() {
    let element = Nav<String>(Self.sections).onSelect { "go \($0)" }
    let event = Event.select(
      ItemEvent(surface: "s1", id: "main.node", item: .string("history")))
    #expect(Self.action(of: element, on: event) == "go history")
  }

  /// The files screen's five items.
  static var files: [Item<SampleAction>] {
    [
      Item("session-log").detail("logs/session.log").value("2.1k").icon("file").id("f1"),
      Item("fix-login").detail("origin/fix-login").value("↑2").icon("git-branch")
        .tone(.warning).id("f2"),
      Item("catalog").detail("no remote").icon("folder").disabled().id("f3"),
      Item("release-log").detail("tags/v2.3.1").icon("history").hint("cmd", "enter")
        .gestures(click: "open", doubleClick: "run").id("f4"),
      Item("deploy-notes").detail("docs/deploy.md").icon("file")
        .gestures(menu: [
          MenuItem("open", label: "Open", icon: "file").keyboardShortcut("enter"),
          MenuItem("reveal", label: "Open folder", icon: "folder")
            .keyboardShortcut("cmd", "alt", "R"),
          .separator,
          MenuItem("trash", label: "Delete file", icon: "trash").danger(),
        ])
        .id("f5"),
    ]
  }

  @Test func `list`() {
    func files(selected: String) -> List<SampleAction> {
      List(selection: "main.list.files.\(selected)") {
        for file in Self.files { file }
      }
      .filter("log").max(.lines(4)).id("files")
    }
    page.expect(screen: "list", state: 0) {
      files(selected: "f2")
      List {}.empty(TextSpan("No results for “zzz”", .muted)).id("none")
    }
    page.expect(screen: "list", state: 1) {
      files(selected: "f5")
    }
  }

  @Test func `list virtual`() {
    let steps = [
      "step 1 · checkout", "step 2 · install", "step 3 · tests failed",
      "step 4 · retry tests", "step 5 · lint", "step 6 · package", "step 7 · upload",
      "step 8 · notify",
    ]
    func log(selected: String) -> List<SampleAction> {
      List(selection: "main.list-virtual.log.\(selected)") {
        for (index, step) in steps.enumerated() {
          Item(step).id("l\(index + 1)")
        }
      }
      .virtual().max(.fraction(0.5)).filter("fail").id("log")
    }
    page.expect(screen: "list virtual", state: 0) { log(selected: "l3") }
    page.expect(screen: "list virtual", state: 1) { log(selected: "l7") }
  }

  @Test func `item tones`() {
    let tones: [Tone] = [
      .neutral, .accent, .info, .success, .warning, .error, .pending, .muted, .user,
    ]
    page.expect(screen: "item tones") {
      List {
        for tone in tones {
          Item(tone.rawValue).icon("file").tone(tone).id(tone.rawValue)
        }
        Item(Spans("deploy ", TextSpan("staging", .strong)))
          .detail(TextSpan("3 hosts", .muted)).value(TextSpan("↓5", .warning)).id("spans")
      }
      .id("tones")
      Item("Deploy").detail("production").icon("jobs").hint("cmd", "enter").tone(.accent)
        .id("deploy")
      Item("Stop").icon("trash").hint("cmd", ".").disabled().id("stop")
      Item("Roll back").value(TextSpan("v2.2.0", .muted)).hint("cmd", "shift", "R")
        .id("rollback")
    }
  }

  @Test func `a list's select and activate events name the item`() {
    let element = List<String> {
      Item("fix-login").id("f2")
    }
    .onSelect { "select \($0)" }
    .onActivate { "activate \($0)" }
    let item = JSONValue.string("main.node.f2")
    #expect(
      Self.action(
        of: element, on: .select(ItemEvent(surface: "s1", id: "main.node", item: item)))
        == "select main.node.f2")
    #expect(
      Self.action(
        of: element, on: .activate(ItemEvent(surface: "s1", id: "main.node", item: item)))
        == "activate main.node.f2")
  }

  /// The rows of the `more` menu.
  static var releaseRows: [MenuItem] {
    [
      .header("Deployment"),
      MenuItem("logs", label: "Open logs", icon: "list").keyboardShortcut("cmd", "L"),
      MenuItem("follow", label: "Tail output", icon: "history").checked(),
      .separator,
      MenuItem("copy", label: "Copy URL", icon: "file")
        .keyboardShortcut("cmd", "shift", "C"),
      MenuItem("share", label: "Send preview", icon: "download")
        .detail("Expires in 7 days"),
      MenuItem("pin", label: "Bookmark service").disabled(reason: "Needs a sidebar"),
      MenuItem("export", label: "Export", icon: "download")
        .submenu([
          MenuItem("json", label: "JSON"),
          MenuItem("csv", label: "CSV").detail("Spreadsheet"),
          "logs-text",
        ]),
      .separator,
      MenuItem("mute", label: "Mute alerts").disabled(),
      MenuItem("delete", label: "Delete…", icon: "trash").danger(),
      "open-file",
    ]
  }

  @Test func `menu more`() {
    func more() -> Menu<SampleAction> {
      Menu("More", icon: "list", items: Self.releaseRows)
        .help("Release actions").variant(.default).align(.end).id("more")
    }
    page.expect(screen: "menu more", state: 0) { more().open(false) }
    page.expect(screen: "menu more", state: 1) { more().open().active("export") }
  }

  @Test func `menu sort`() {
    page.expect(screen: "menu sort") {
      Menu(
        "Sort", icon: "list",
        items: [
          .header("Sort by"),
          MenuItem("name", label: "Name").radio("sort").checked(),
          MenuItem("deploy", label: "Last run").radio("sort").keyboardShortcut(["D"]),
          MenuItem("size", label: "Size").radio("sort"),
          .separator,
          .header("Show"),
          MenuItem("hidden", label: "Hidden hosts").checked().keyboardShortcut(
            "shift", "H"),
          MenuItem("archived", label: "Archived").checked(false),
        ]
      )
      .variant(.dense).align(.end).open().active("size").id("sort")
    }
  }

  @Test func `menu triggers`() {
    page.expect(screen: "menu triggers") {
      Menu(
        "Release", icon: "rocket",
        items: [
          MenuItem("promote", label: "Promote", icon: "rocket")
            .detail("Promote the staging build"),
          MenuItem("rollback", label: "Roll back", icon: "undo")
            .detail("Go back one release"),
          MenuItem("pause", label: "Pause canary", icon: "eye")
            .detail("Hold after 25% of hosts"),
        ]
      )
      .controlSize(.md).caret().trigger(.default).align(.start).id("release")
      Menu(
        "Run",
        items: [
          MenuItem("run-now", label: "Run now", icon: "bolt").detail("On this laptop")
            .keyboardShortcut("cmd", "enter"),
          MenuItem("schedule", label: "Schedule", icon: "history")
            .detail("Weekdays at 06:15"),
          .separator,
          MenuItem("cancel", label: "Clear queue", icon: "trash").detail("3 jobs waiting")
            .danger(),
        ]
      )
      .trigger(.primary).controlSize(.sm).variant(.dense).id("run")
      Menu(
        icon: "list",
        items: [
          MenuItem("compact", label: "Compact rows").checked(false),
          MenuItem("wrap", label: "Wrap labels").checked(),
        ]
      )
      .trigger(.quiet).help("View options").id("view")
      Menu("Pin", icon: "eye", items: []).disabled(reason: "Read-only view").id("pin")
      Menu("Archive", items: []).disabled().id("archive")
    }
  }

  @Test func `a menu's toggle event says whether it is open`() {
    let element = Menu<String>("More", items: []).onToggle { "open \($0)" }
    let event = Event.toggle(ToggleEvent(surface: "s1", id: "main.node", open: true))
    #expect(Self.action(of: element, on: event) == "open true")
  }

  /// The File menu of the strip menubar.
  static var fileMenu: MenubarMenu {
    MenubarMenu(
      "File", id: "file",
      items: [
        MenuItem("new", label: "New terminal").keyboardShortcut("cmd", "N"),
        MenuItem("open", label: "Open…").keyboardShortcut("cmd", "O"),
        .separator,
        MenuItem("close", label: "Close").keyboardShortcut("cmd", "W"),
      ])
  }

  /// The menus of the strip menubar's recording, after the File menu.
  static var otherMenus: [MenubarMenu] {
    [
      MenubarMenu(
        "Edit", id: "edit",
        items: [
          MenuItem("undo", label: "Undo").keyboardShortcut("cmd", "Z"),
          .separator,
          "copy",
          MenuItem("paste", label: "Paste").disabled(reason: "Clipboard is empty"),
        ]),
      MenubarMenu(
        "View", id: "view",
        items: [
          MenuItem("zoom-in", label: "Zoom in").keyboardShortcut("cmd", "+"),
          MenuItem("zoom-out", label: "Zoom out").keyboardShortcut("cmd", "-"),
          MenuItem("actual", label: "Reset zoom").keyboardShortcut("cmd", "0"),
          .separator,
          MenuItem("sidebar", label: "Sidebar").checked(),
          MenuItem("statusbar", label: "Footer").checked(),
        ]),
      MenubarMenu(
        "Go", id: "go",
        items: [
          .header("Go to"),
          MenuItem("deploys", label: "Deploys", icon: "rocket")
            .detail("Production and previews"),
          MenuItem("logs", label: "Logs", icon: "list"),
          .separator,
          MenuItem("quit", label: "Quit").danger(),
        ]),
      MenubarMenu(
        "Help", id: "help",
        items: [MenuItem("docs", label: "Documentation", icon: "file")]),
    ]
  }

  @Test func `menubar strip`() {
    func bar() -> Menubar<SampleAction> {
      Menubar([Self.fileMenu] + Self.otherMenus).variant(.strip).id("bar")
    }
    page.expect(screen: "menubar strip", state: 0) {
      bar().open("view").active("zoom-out")
    }
    page.expect(screen: "menubar strip", state: 1) { bar().open("file").active("open") }
  }

  @Test func `menubar pill`() {
    func bar() -> Menubar<SampleAction> {
      Menubar([
        MenubarMenu(
          "Deploys", id: "deploys",
          items: [
            MenuItem("deploy-prod", label: "Deploy to production", icon: "rocket")
              .keyboardShortcut("cmd", "D"),
            MenuItem("deploy-staging", label: "Deploy to staging", icon: "rocket"),
            .separator,
            MenuItem("rollback", label: "Roll back", icon: "undo")
              .disabled(reason: "No previous release"),
          ]),
        MenubarMenu(
          "Services", id: "services",
          items: [
            MenuItem("all", label: "Every service", icon: "list"),
            MenuItem("degraded", label: "Degraded", icon: "warning"),
            MenuItem("paused", label: "Paused", icon: "history"),
            .separator,
            MenuItem("new", label: "New host…").keyboardShortcut(["N"]),
          ]),
        MenubarMenu(
          "Logs", id: "logs", items: [MenuItem("tail", label: "Tail logs", icon: "list")]),
        MenubarMenu(
          "Settings", id: "settings",
          items: [MenuItem("prefs", label: "Preferences").keyboardShortcut("cmd", ",")]),
      ])
      .variant(.pill).icon("bolt").id("services")
    }
    page.expect(screen: "menubar pill", state: 0) { bar() }
    page.expect(screen: "menubar pill", state: 1) {
      bar().open("services").active("degraded")
    }
  }

  @Test func `menubar dock`() {
    page.expect(dock: "menubar dock") {
      Menubar([
        Self.fileMenu,
        MenubarMenu(
          "Help", id: "help",
          items: [MenuItem("docs", label: "Documentation", icon: "file")]),
      ])
      .variant(.strip).open("file").active("open").id("dock")
    }
  }

  @Test func `a menubar's toggle event names the menu`() {
    let element = Menubar<String>([Self.fileMenu]).onToggle { "\($0) \($1)" }
    let event = Event.toggle(
      ToggleEvent(surface: "s1", id: "main.node", open: false, item: "file"))
    #expect(Self.action(of: element, on: event) == "file false")
  }
}
