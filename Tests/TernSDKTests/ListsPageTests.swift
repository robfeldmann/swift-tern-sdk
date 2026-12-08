import TernCore
import TernSDK
import TernWire
import Testing

extension KindCoverage {
  /// The lists page's kinds: each written kind's sample, and the kinds not written yet.
  static var lists: PageKinds {
    PageKinds(
      unwritten: []
    ) {
      Tabs([TabsItem("Logs", id: "logs")], selection: "logs")
      Breadcrumb([BreadcrumbItem("acme", id: "acme")])
      Pager(page: 1, total: 30, size: 10)
      Nav([NavItem("Overview", id: "overview")], active: "overview")
      List {
        Item("Logs")
      }
      Item("Logs")
      Menu("More", items: ["copy"])
      Menubar([MenubarMenu("File", id: "file", items: ["new"])])
      Picker(items: [PickerItem("Sonnet", id: "sonnet")], selection: "sonnet")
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

  @Test func `tabs segmented`() {
    page.expect(screen: "tabs segmented") {
      Tabs(
        [
          TabsItem("All", id: "all"), TabsItem("Failed", id: "failed"),
          TabsItem("Running", id: "running"),
        ], selection: "failed"
      )
      .variant(.segmented).id("filter")
    }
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
          NavItem("Issues", id: "issues").icon(IconName(rawValue: "warning")).count(3),
          NavItem("Settings", id: "settings").icon(IconName(rawValue: "jobs")),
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
          Item(tone.rawValue).icon(.file).tone(tone).id(tone.rawValue)
        }
        Item(Spans("deploy ", TextSpan("staging", .strong)))
          .detail(TextSpan("3 hosts", .muted)).value(TextSpan("↓5", .warning)).id("spans")
      }
      .id("tones")
      Item("Deploy").detail("production").icon(IconName(rawValue: "jobs")).hint(
        "cmd", "enter"
      ).tone(.accent)
        .id("deploy")
      Item("Stop").icon(.trash).hint("cmd", ".").disabled().id("stop")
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

  @Test func `menu more`() {
    func more() -> Menu<SampleAction> {
      Menu("More", icon: .list, items: Self.releaseRows)
        .help("Release actions").variant(.default).align(.end).id("more")
    }
    page.expect(screen: "menu more", state: 0) { more().open(false) }
    page.expect(screen: "menu more", state: 1) { more().open().active("export") }
  }

  @Test func `menu sort`() {
    page.expect(screen: "menu sort") {
      Menu(
        "Sort", icon: .list,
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
        "Release", icon: .rocket,
        items: [
          MenuItem("promote", label: "Promote", icon: .rocket)
            .detail("Promote the staging build"),
          MenuItem("rollback", label: "Roll back", icon: .undo)
            .detail("Go back one release"),
          MenuItem("pause", label: "Pause canary", icon: .eye)
            .detail("Hold after 25% of hosts"),
        ]
      )
      .controlSize(.md).caret().trigger(.default).align(.start).id("release")
      Menu(
        "Run",
        items: [
          MenuItem("run-now", label: "Run now", icon: .bolt).detail("On this laptop")
            .keyboardShortcut("cmd", "enter"),
          MenuItem("schedule", label: "Schedule", icon: .history)
            .detail("Weekdays at 06:15"),
          .separator,
          MenuItem("cancel", label: "Clear queue", icon: .trash).detail("3 jobs waiting")
            .danger(),
        ]
      )
      .trigger(.primary).controlSize(.sm).variant(.dense).id("run")
      Menu(
        icon: .list,
        items: [
          MenuItem("compact", label: "Compact rows").checked(false),
          MenuItem("wrap", label: "Wrap labels").checked(),
        ]
      )
      .trigger(.quiet).help("View options").id("view")
      Menu("Pin", icon: .eye, items: []).disabled(reason: "Read-only view").id("pin")
      Menu("Archive", items: []).disabled().id("archive")
    }
  }

  @Test func `a menu's toggle event says whether it is open`() {
    let element = Menu<String>("More", items: []).onToggle { "open \($0)" }
    let event = Event.toggle(ToggleEvent(surface: "s1", id: "main.node", open: true))
    #expect(Self.action(of: element, on: event) == "open true")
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
            MenuItem("deploy-prod", label: "Deploy to production", icon: .rocket)
              .keyboardShortcut("cmd", "D"),
            MenuItem("deploy-staging", label: "Deploy to staging", icon: .rocket),
            .separator,
            MenuItem("rollback", label: "Roll back", icon: .undo)
              .disabled(reason: "No previous release"),
          ]),
        MenubarMenu(
          "Services", id: "services",
          items: [
            MenuItem("all", label: "Every service", icon: .list),
            MenuItem("degraded", label: "Degraded", icon: IconName(rawValue: "warning")),
            MenuItem("paused", label: "Paused", icon: .history),
            .separator,
            MenuItem("new", label: "New host…").keyboardShortcut(["N"]),
          ]),
        MenubarMenu(
          "Logs", id: "logs",
          items: [MenuItem("tail", label: "Tail logs", icon: .list)]),
        MenubarMenu(
          "Settings", id: "settings",
          items: [MenuItem("prefs", label: "Preferences").keyboardShortcut("cmd", ",")]),
      ])
      .variant(.pill).icon(.bolt).id("services")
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
          items: [MenuItem("docs", label: "Documentation", icon: .file)]),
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

  @Test func `picker models`() {
    page.expect(layer: "picker models", state: 0) { Self.modelsPicker() }
    page.expect(layer: "picker models", state: 1) {
      Picker(selection: "gpt-4o")
        .size(.md).layout(.rows).preview(.none).title("Model")
        .subtitle("Used for this session").icon(IconName(rawValue: "model")).query("cl")
        .cursor(2)
        .placeholder("Filter models…").noun("models").focus(.list).state(.ready)
        .empty("No models yet").total(141)
        .itemsAdd([
          PickerItem("openai/gpt-4o", id: "gpt-4o").mono()
            .mark(PickerMark("OpenAI", seed: "openai")).hits([PickerHit(0, 2)])
            .facts(["ctx": 128_000, "price": "$5"])
        ])
        .itemsDel(["local-llama"])
        .order([
          .group("anthropic", label: "Anthropic", count: 3), "sonnet", "opus", "haiku",
          .group("openai", label: "OpenAI", count: 1), "gpt-4o",
        ])
        .current(["opus"]).hits(["sonnet": [PickerHit(0, 2)], "opus": [PickerHit(0, 2)]])
        .columns([
          PickerColumn(id: "ctx", head: "Context", format: .num),
          PickerColumn(id: "price", head: "$/M", format: .price, priority: 50, min: 6),
        ])
        .actions([
          PickerAction("Cancel", id: "close").keyboardShortcut(["esc"]),
          PickerAction("Use", id: "use").keyboardShortcut(["enter"]).primary(),
        ])
        .id("models")
    }
  }

  @Test func `picker sessions`() {
    page.expect(layer: "picker sessions", state: 0) {
      Self.sessionsPicker(focus: .scopes, preview: "Select a session to see its turns.")
    }
    page.expect(layer: "picker sessions", state: 1) {
      Self.sessionsPicker(
        focus: .preview, preview: "fix-login: 6 turns, last one ran the tests.")
    }
  }

  @Test func `picker screen`() {
    page.expect(layer: "picker screen") {
      Picker(
        items: [
          PickerItem("Anthropic", id: "anthropic").detail("API key set, 3 models")
            .mark(PickerMark("Anthropic", icon: .provider("anthropic"))).dot(.success),
          PickerItem("OpenAI", id: "openai").detail("No key yet")
            .mark(PickerMark("OpenAI", seed: "openai")).dot(.warning),
          PickerItem("Ollama", id: "ollama").detail("localhost:11434, not running")
            .mark(PickerMark("Ollama")).dot(.muted)
            .disabled(reason: "ollama is not running"),
        ],
        selection: "anthropic"
      ) {
        Text("Anthropic: 3 models, key kept in the keychain.").id("pv")
      }
      .size(.screen).layout(.cards).preview(.below).title("Providers")
      .subtitle("Logins and keys").icon(IconName(rawValue: "model")).query("o")
      .placeholder("Search providers…").noun("providers").focus(.list).state(.ready)
      .total(6).hits(["openai": [PickerHit(0, 1)]])
      .actions([PickerAction("Close", id: "close").keyboardShortcut(["esc"])])
      .id("providers")
    }
  }

  @Test func `picker timeline`() {
    page.expect(layer: "picker timeline") {
      Picker(
        items: [
          PickerItem("Fix the login redirect", id: "t1").node(.user).detail("09:12"),
          PickerItem("bash: run tests", id: "t2").node(.tool).icon(.bolt)
            .detail("3 failed").tone(.error),
          PickerItem("Patched the redirect", id: "t3").node(.assistant).detail("09:14"),
          PickerItem("bash: run tests again", id: "t4").node(.tool).icon(.bolt)
            .detail("all passed").tone(.success),
        ],
        selection: "t2"
      )
      .size(.lg).layout(.timeline).preview(.none).title("Turns").query("")
      .placeholder("Search turns…").noun("turns").focus(.list).total(9).id("turns")
    }
  }

  @Test func `picker tree`() {
    page.expect(layer: "picker tree") {
      Picker(
        items: [
          PickerItem("src", id: "src").depth(0).open().icon(.folder),
          PickerItem("lib", id: "lib").depth(1).open().icon(.folder).dot(.accent),
          PickerItem("main.rs", id: "main").mono().depth(2).dot(.accent)
            .hits([PickerHit(0, 4)]),
          PickerItem("util.rs", id: "util").mono().depth(2),
          PickerItem("docs", id: "docs").depth(0).open(false).icon(.folder),
        ],
        selection: "main"
      )
      .size(.lg).layout(.tree).preview(.none).title("Files").query("main").cursor(4)
      .placeholder("Search files…").noun("files").focus(.tabs)
      .tabs([PickerTab("Changed", id: "changed", count: 2), PickerTab("All", id: "all")])
      .tab("all").id("tree")
    }
  }

  @Test func `picker states`() {
    func services() -> Picker<SampleAction> {
      Picker(items: []).size(.md).title("Services").noun("services").id("services")
    }
    page.expect(layer: "picker states", state: 0) { services().state(.loading) }
    page.expect(layer: "picker states", state: 1) {
      services().state(.error)
        .message([TextSpan("Could not load services: "), TextSpan("timeout", .error)])
        .actions([
          PickerAction("Retry", id: "retry").keyboardShortcut(["enter"]).primary(),
          PickerAction("Close", id: "close").keyboardShortcut(["esc"]),
        ])
    }
    page.expect(layer: "picker states", state: 2) {
      services().state(.ready).query("").empty("No services yet").total(0)
        .actions([
          PickerAction("New host", id: "new").keyboardShortcut(["tab"]),
          PickerAction("Close", id: "close").keyboardShortcut(["esc"]),
        ])
    }
  }

  @Test func `picker columns`() {
    page.expect(layer: "picker columns") {
      Picker(
        items: [
          PickerItem("api", id: "api").detail("acme-api")
            .facts([
              "owner": "Ada", "runs": 272_000, "cost": "$12", "health": 0.82,
              "seen": "09:14", "uptime": 7_560_000, "share": "46%",
            ]),
          PickerItem("web", id: "web").detail("acme-web").tone(.warning)
            .facts([
              "owner": "Grace", "runs": 14_500, "cost": "$3", "health": 0.4,
              "seen": "09:02", "uptime": 120_000, "share": "24%",
            ]),
          PickerItem("cron", id: "cron").detail("acme-jobs")
            .facts([
              "owner": "Ada", "runs": 3, "cost": "$0", "health": 1, "seen": "08:45",
              "uptime": 90_061_000, "share": "3%",
            ]),
        ],
        selection: "api"
      ) {
        Text("api: 272k runs today, health 82%.").id("pv")
      }
      .size(.lg).layout(.rows).preview(.side).title("Fleet").query("")
      .placeholder("Search services…").noun("services").focus(.list)
      .columns([
        PickerColumn(id: "owner", head: "Owner", format: .text, priority: 80, min: 12),
        PickerColumn(id: "runs", head: "Runs", format: .num, priority: 100),
        PickerColumn(id: "cost", head: "$/day", format: .price, priority: 50),
        PickerColumn(id: "health", head: "Health", format: .bar, priority: 90),
        PickerColumn(id: "seen", head: "Seen", format: .time, priority: 60),
        PickerColumn(id: "uptime", head: "Uptime", format: .elapsed, priority: 70),
        PickerColumn(id: "share", head: "Share", format: .dim, priority: 30),
      ])
      .order([
        .group("running", label: "Running", count: 1_234), "api", "web",
        .group("stopped", label: "Stopped", count: 2), "cron",
      ])
      .id("fleet")
    }
  }

  @Test func `picker actions`() {
    page.expect(layer: "picker actions") {
      Picker(
        items: [
          PickerItem("build", id: "job-1").detail("12s").icon(IconName(rawValue: "jobs"))
            .tone(.success),
          PickerItem("deploy", id: "job-2").detail("staging").icon(.rocket).tone(.error)
            .badges([Chip("failed", tone: .error)]),
          PickerItem("migrate", id: "job-3").detail("locked").icon(
            IconName(rawValue: "jobs")
          ).disabled(),
        ],
        selection: "job-2"
      )
      .size(.lg).layout(.rows).preview(.none).title("Jobs").subtitle("acme-api")
      .icon(IconName(rawValue: "jobs")).query("job").cursor(3).placeholder("Search jobs…")
      .noun("jobs")
      .focus(.strip).total(14)
      .confirm(
        PickerConfirm("Delete 2 jobs?", act: Act(rawValue: "delete"), label: "Remove")
      )
      .strip(
        PickerStrip(
          label: "Show",
          items: [
            PickerStripItem("All", id: "all").on(),
            PickerStripItem("Failed", id: "failed").dot(.error),
          ], selection: "failed")
      )
      .actions([
        PickerAction("Close", id: "close").keyboardShortcut(["esc"]),
        PickerAction("Pause", id: "pause").keyboardShortcut(["P"]).on(),
        PickerAction("Retry", id: "retry").disabled(reason: "Nothing failed"),
        PickerAction("Delete", id: "delete").danger().end(),
        PickerAction("Run", id: "run").keyboardShortcut(["enter"]).primary(),
      ])
      .id("jobs")
    }
  }

  @Test func `a picker's events name the row`() {
    let element = Picker<String>().onSelect { "select \($0)" }.onActivate { "go \($0)" }
    let select = Event.select(
      ItemEvent(surface: "s1", id: "main.node", item: .string("opus")))
    let activate = Event.activate(
      ItemEvent(surface: "s1", id: "main.node", item: .string("opus")))
    #expect(Self.action(of: element, on: select) == "select opus")
    #expect(Self.action(of: element, on: activate) == "go opus")
  }
}

extension ListsPageTests {
  /// The three levels of folders and the two leaves the breadcrumb screens share.
  static var folders: [BreadcrumbItem] {
    [
      BreadcrumbItem("acme", id: "acme", icon: .folder),
      BreadcrumbItem("infra", id: "infra", icon: .folder),
      BreadcrumbItem("k8s", id: "k8s", icon: .folder),
    ]
  }

  /// The nav's items, which both looks share.
  static var sections: [NavItem] {
    [
      NavItem("Overview", id: "overview").icon(.eye),
      NavItem("Deploys", id: "deploys").items([
        NavSubitem("Production", id: "production").detail("Live in each region")
          .icon(.rocket),
        NavSubitem("History", id: "history").detail("Full history, undos").icon(
          .history),
        NavSubitem("Previews", id: "previews").detail(12).icon(.eye),
        NavSubitem("Hooks", id: "hooks").detail("Smoke tests before a push").icon(.bolt),
      ]),
    ]
  }

  /// The files screen's five items.
  static var files: [Item<SampleAction>] {
    [
      Item("session-log").detail("logs/session.log").value("2.1k").icon(.file).id("f1"),
      Item("fix-login").detail("origin/fix-login").value("↑2").icon(
        IconName(rawValue: "git-branch")
      )
      .tone(.warning).id("f2"),
      Item("catalog").detail("no remote").icon(.folder).disabled().id("f3"),
      Item("release-log").detail("tags/v2.3.1").icon(.history).hint("cmd", "enter")
        .gestures(click: "open", doubleClick: "run").id("f4"),
      Item("deploy-notes").detail("docs/deploy.md").icon(.file)
        .gestures(menu: [
          MenuItem("open", label: "Open", icon: .file).keyboardShortcut("enter"),
          MenuItem("reveal", label: "Open folder", icon: .folder)
            .keyboardShortcut("cmd", "alt", "R"),
          .separator,
          MenuItem("trash", label: "Delete file", icon: .trash).danger(),
        ])
        .id("f5"),
    ]
  }

  /// The rows of the `more` menu.
  static var releaseRows: [MenuItem] {
    [
      .header("Deployment"),
      MenuItem("logs", label: "Open logs", icon: .list).keyboardShortcut("cmd", "L"),
      MenuItem("follow", label: "Tail output", icon: .history).checked(),
      .separator,
      MenuItem("copy", label: "Copy URL", icon: .file)
        .keyboardShortcut("cmd", "shift", "C"),
      MenuItem("share", label: "Send preview", icon: .download)
        .detail("Expires in 7 days"),
      MenuItem("pin", label: "Bookmark service").disabled(reason: "Needs a sidebar"),
      MenuItem("export", label: "Export", icon: .download)
        .submenu([
          MenuItem("json", label: "JSON"),
          MenuItem("csv", label: "CSV").detail("Spreadsheet"),
          "logs-text",
        ]),
      .separator,
      MenuItem("mute", label: "Mute alerts").disabled(),
      MenuItem("delete", label: "Delete…", icon: .trash).danger(),
      "open-file",
    ]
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
          MenuItem("deploys", label: "Deploys", icon: .rocket)
            .detail("Production and previews"),
          MenuItem("logs", label: "Logs", icon: .list),
          .separator,
          MenuItem("quit", label: "Quit").danger(),
        ]),
      MenubarMenu(
        "Help", id: "help",
        items: [MenuItem("docs", label: "Documentation", icon: .file)]),
    ]
  }

  // MARK: Picker

  /// What `element`, as the only node of a page's `main`, makes of `event`, sent to it.
  static func action<Action>(
    of element: some Element<Action>, on event: Event
  ) -> Action? {
    let render = Page(main: Col { element.id("node") }).render()
    return render.action(for: RoutedEvent(surface: nil, node: "main.node", event: event))
  }

  /// The model picker of the `picker models` screen, before its update.
  static func modelsPicker() -> Picker<SampleAction> {
    Picker(
      items: [
        PickerItem("anthropic/claude-sonnet", id: "sonnet").mono()
          .mark(PickerMark("Anthropic", seed: "anthropic", icon: .provider("anthropic")))
          .detail("balanced").facts(["ctx": 200_000, "price": "$3"])
          .badges([Chip("new", tone: .accent, help: "Released this month")]),
        PickerItem("anthropic/claude-opus", id: "opus").mono().icon(
          IconName(rawValue: "model")
        )
        .help("Most capable").facts(["ctx": 200_000, "price": "$15"])
        .chips([PickerChip("current").on().dot(.success)]),
        PickerItem("anthropic/claude-haiku", id: "haiku").mono().icon(
          IconName(rawValue: "model")
        )
        .facts(["ctx": 200_000, "price": "$1"]).dot(.warning)
        .disabled(reason: "Not on this plan"),
        PickerItem("ollama/llama3", id: "local-llama").mono().role("model")
          .facts(["ctx": 8_192, "price": "free"]).dot(.muted).tone(.muted)
          .disabled(reason: "ollama is not running"),
      ],
      selection: "sonnet"
    )
    .size(.md).layout(.rows).preview(.none).title("Model").subtitle(
      "Used for this session"
    )
    .icon(IconName(rawValue: "model")).query("cl").cursor(2).placeholder("Filter models…")
    .noun("models")
    .focus(.list).state(.ready).empty("No models yet").total(140)
    .order([
      .group("anthropic", label: "Anthropic", count: 3), "sonnet", "opus", "haiku",
      .group("local", label: "Local", count: 1), "local-llama",
    ])
    .current(["opus"]).hits(["sonnet": [PickerHit(0, 2)], "opus": [PickerHit(0, 2)]])
    .columns([
      PickerColumn(id: "ctx", head: "Context", format: .num),
      PickerColumn(id: "price", head: "$/M", format: .price, priority: 50, min: 6),
    ])
    .actions([
      PickerAction("Cancel", id: "close").keyboardShortcut(["esc"]),
      PickerAction("Use", id: "use").keyboardShortcut(["enter"]).primary(),
    ])
    .id("models")
  }

  /// The sessions picker of the `picker sessions` screen, its preview `preview`.
  static func sessionsPicker(
    focus: TernSDK.PickerFocus, preview: String
  ) -> Picker<SampleAction> {
    Picker(
      items: [
        PickerItem("Release review", id: "s-1").detail("acme-api · 14 turns").icon(
          IconName(rawValue: "jobs")
        )
        .facts(["turns": 14, "age": 754_000]),
        PickerItem("fix-login", id: "s-2").detail("acme-web").icon(
          IconName(rawValue: "git-branch")
        )
        .hits([PickerHit(0, 3)]).facts(["turns": 6, "age": 320_000]),
        PickerItem("retry-queue", id: "s-3").detail("acme-worker").icon(.list)
          .tone(.warning).facts(["turns": 31, "age": 5_400_000])
          .badges([
            Chip("slow", tone: .warning),
            Chip("error", tone: .error, help: "Errors in the last hour"),
            Chip("beta", tone: .info),
            Chip("eu", tone: .muted, help: "Region eu-west-1"),
          ]),
        PickerItem("docs/preview", id: "s-4").mono().detail("acme-docs")
          .disabled(reason: "Preview is still building")
          .facts(["turns": 2, "age": 90_000]),
        PickerItem("scratch", id: "s-5").detail("no repo").role("session")
          .help("Local only")
          .chips([PickerChip("local").on(), PickerChip("auto").auto().dot(.accent)]),
      ],
      selection: "s-2"
    ) {
      Text(preview).id("pv")
    }
    .size(.lg).layout(.rows).preview(.side).query("").placeholder("Search sessions…")
    .noun("sessions").focus(focus).total(140)
    .scopes([
      PickerScope("Today", id: "today").group("Time").count(4),
      PickerScope("This week", id: "week").group("Time").count(12).dot(.accent),
      PickerScope("Mine", id: "mine").group("Owner")
        .mark(PickerMark("Ada", seed: "Ada")),
      PickerScope("Team", id: "team").group("Owner").icon(.folder)
        .disabled(reason: "Needs a team plan"),
      PickerScope("Archived", id: "archive").icon(.history),
    ])
    .scope("week")
    .tabs([
      PickerTab("Recent", id: "recent", count: 12), PickerTab("Starred", id: "starred"),
      PickerTab("Failed", id: "failed", count: 2),
      PickerTab("All", id: "all", count: 140),
      PickerTab("Archive", id: "archive"),
    ])
    .tab("recent")
    .strip(
      PickerStrip(
        label: "Filters",
        items: [
          PickerStripItem("Errors", id: "errors").on().dot(.error),
          PickerStripItem("Slow", id: "slow").dot(.warning),
        ], selection: "slow")
    )
    .columns([
      PickerColumn(id: "turns", head: "Turns", format: .num, priority: 90),
      PickerColumn(id: "age", head: "Age", format: .elapsed, priority: 40),
    ])
    .id("sessions")
  }
}

/// What each handler of the lists page makes of the payloads the reference gives its
/// kind, and of one it must decline.
struct ListsHandlerTests {
  /// What `element`, as the node `node` of a page's `main`, makes of `event`.
  static func action(
    of element: some Element<String>, on event: Event, node: String = "main.node"
  ) -> String? {
    let render = Page(main: Col { element.id("node") }).render()
    return render.action(for: RoutedEvent(surface: nil, node: node, event: event))
  }

  static func select(_ item: JSONValue, on id: String = "main.node") -> Event {
    .select(ItemEvent(surface: "s1", id: id, item: item))
  }

  static func activate(_ item: JSONValue, on id: String = "main.node") -> Event {
    .activate(ItemEvent(surface: "s1", id: id, item: item))
  }

  static func act(
    _ act: String, value: JSONValue? = nil, item: String? = nil,
    on id: String = "main.node"
  ) -> Event {
    .action(ActionEvent(surface: "s1", id: id, act: act, value: value, item: item))
  }

  @Test func `tabs answer a select naming a tab and decline the rest`() {
    let tabs = Tabs<String>([TabsItem("Logs", id: "logs")], selection: "logs")
      .onSelect { "tab \($0)" }
    #expect(Self.action(of: tabs, on: Self.select("logs")) == "tab logs")
    #expect(Self.action(of: tabs, on: Self.select(.integer(1))) == nil)
    #expect(Self.action(of: tabs, on: Self.activate("logs")) == nil)
  }

  @Test func `a breadcrumb answers a select naming a crumb as it was written`() {
    let trail = Breadcrumb<String>([BreadcrumbItem("src", id: "src")])
      .onSelect { "go \($0)" }
    #expect(Self.action(of: trail, on: Self.select("src")) == "go string(\"src\")")
    #expect(Self.action(of: trail, on: Self.select(.integer(3))) == "go number(3)")
    #expect(Self.action(of: trail, on: Self.select(.bool(true))) == nil)
    #expect(Self.action(of: trail, on: Self.activate("src")) == nil)
  }

  @Test func `a pager answers a change naming a page and its more row an action`() {
    let pager = Pager<String>(page: 1, pages: 3)
      .onChange { "page \($0)" }
      .onAction(Act(rawValue: "more"), action: "more")
    let change = { (value: JSONValue) in
      Event.change(ChangeEvent(surface: "s1", id: "main.node", value: value))
    }
    #expect(Self.action(of: pager, on: change(.integer(2))) == "page 2")
    #expect(Self.action(of: pager, on: change("2")) == nil)
    #expect(Self.action(of: pager, on: Self.act("more")) == "more")
    #expect(Self.action(of: pager, on: Self.act("other")) == nil)
  }

  @Test func `a nav answers a select naming an item or a sub-item`() {
    let nav = Nav<String>([NavItem("Overview", id: "overview")]).onSelect { "go \($0)" }
    #expect(Self.action(of: nav, on: Self.select("overview")) == "go overview")
    #expect(Self.action(of: nav, on: Self.select(.integer(0))) == nil)
    #expect(Self.action(of: nav, on: Self.activate("overview")) == nil)
  }

  @Test func `a list answers a select or an activate naming an item`() {
    let list = List<String> {
      Item("Logs").id("logs")
    }
    .onSelect { "select \($0)" }.onActivate { "activate \($0)" }
    let page = Page<String>(main: Col { list.id("list") }).render()
    func answer(_ event: Event) -> String? {
      page.action(for: RoutedEvent(surface: nil, node: "main.list", event: event))
    }
    #expect(
      answer(Self.select("main.list.logs", on: "main.list"))
        == "select main.list.logs")
    #expect(
      answer(Self.activate("main.list.logs", on: "main.list"))
        == "activate main.list.logs")
    #expect(answer(Self.select(.integer(1), on: "main.list")) == nil)
    #expect(answer(Self.act("logs")) == nil)
  }

  @Test func `an item in a list answers through the list and not on its own node`() {
    let list = List<String> {
      Item("Logs").id("logs").onSelect("item select").onActivate("item activate")
    }
    .onSelect { "list select \($0)" }
    let rendering = Page<String>(main: Col { list.id("list") }).render()
    func answer(_ node: String, _ event: Event) -> String? {
      rendering.action(for: RoutedEvent(surface: nil, node: node, event: event))
    }
    // The terminal sends the list's id with the item's node id as the `item`; the
    // item's own handlers never fire for it.
    #expect(
      answer("main.list", Self.select("main.list.logs"))
        == "list select main.list.logs")
    #expect(answer("main.list", Self.activate("main.list.logs")) == nil)
  }

  @Test func `an item outside a list answers its own select and activate`() {
    let item = Item<String>("Logs").onSelect("select").onActivate("activate")
    // Outside a list, `id` and `item` are both the item's own id.
    #expect(Self.action(of: item, on: Self.select("main.node")) == "select")
    #expect(Self.action(of: item, on: Self.activate("main.node")) == "activate")
    #expect(Self.action(of: item, on: Self.act("select")) == nil)
    #expect(
      Self.action(of: item, on: Self.select("main.other"), node: "main.other") == nil)
  }

  @Test func `a menu answers a toggle with its state and a row run through onAction`() {
    let menu = Menu<String>("More", items: ["copy"])
      .onToggle { "open \($0)" }
      .onAction(Act(rawValue: "copy"), action: "copy")
    // swiftlint:disable:next discouraged_optional_boolean
    func toggle(_ open: Bool?) -> Event {
      .toggle(ToggleEvent(surface: "s1", id: "main.node", open: open))
    }
    #expect(Self.action(of: menu, on: toggle(true)) == "open true")
    #expect(Self.action(of: menu, on: toggle(false)) == "open false")
    #expect(Self.action(of: menu, on: toggle(nil)) == nil)
    #expect(Self.action(of: menu, on: Self.act("copy")) == "copy")
    #expect(Self.action(of: menu, on: Self.act("paste")) == nil)
  }

  @Test func `a menubar answers a toggle naming a menu and a row run through onAction`() {
    let bar = Menubar<String>([MenubarMenu("File", id: "file", items: ["new"])])
      .onToggle { "\($0) \($1)" }
      .onAction(Act(rawValue: "new"), action: "new")
    // swiftlint:disable:next discouraged_optional_boolean
    func toggle(_ item: String?, _ open: Bool?) -> Event {
      .toggle(ToggleEvent(surface: "s1", id: "main.node", open: open, item: item))
    }
    #expect(Self.action(of: bar, on: toggle("file", true)) == "file true")
    #expect(Self.action(of: bar, on: toggle("file", false)) == "file false")
    #expect(Self.action(of: bar, on: toggle(nil, true)) == nil)
    #expect(Self.action(of: bar, on: toggle("file", nil)) == nil)
    #expect(Self.action(of: bar, on: Self.act("new", item: "file")) == "new")
    #expect(Self.action(of: bar, on: Self.act("open", item: "file")) == nil)
  }

  @Test func `a picker answers a select and an activate naming a row`() {
    let picker = Picker<String>()
      .onSelect { "select \($0)" }.onActivate { "activate \($0)" }
    #expect(Self.action(of: picker, on: Self.select("opus")) == "select opus")
    #expect(Self.action(of: picker, on: Self.activate("opus")) == "activate opus")
    #expect(Self.action(of: picker, on: Self.select(.integer(1))) == nil)
    #expect(Self.action(of: picker, on: Self.activate(.null)) == nil)
  }

  @Test func `a picker's action bar is an action`() {
    let picker = Picker<String>().onAction(Act(rawValue: "use"), action: "use")
    #expect(Self.action(of: picker, on: Self.act("use")) == "use")
    #expect(Self.action(of: picker, on: Self.act("close")) == nil)
  }

  @Test func `a picker answers a scope, a tab and a strip chip with their id`() {
    let picker = Picker<String>()
      .onScope { "scope \($0)" }
      .onTab { "tab \($0)" }
      .onStrip { "strip \($0)" }
    #expect(Self.action(of: picker, on: Self.act("scope", value: "week")) == "scope week")
    #expect(Self.action(of: picker, on: Self.act("tab", value: "recent")) == "tab recent")
    #expect(Self.action(of: picker, on: Self.act("strip", value: "slow")) == "strip slow")
    #expect(Self.action(of: picker, on: Self.act("scope", value: .integer(1))) == nil)
    #expect(Self.action(of: picker, on: Self.act("tab")) == nil)
    #expect(Self.action(of: picker, on: Self.act("strip", value: .bool(true))) == nil)
    #expect(Self.action(of: picker, on: Self.act("close", value: "week")) == nil)
  }
}

/// The wire forms of the lists page's values that no recording pins.
struct ListsValueTests {
  @Test func `a picker's scope, tab and strip labels go out as written`() {
    let muted = TextSpan("3", .muted)
    let props = Page<String>(
      main: Picker<String>()
        .scopes([PickerScope("Week", id: "w"), PickerScope(["Week ", muted], id: "x")])
        .tabs([PickerTab("Recent", id: "r"), PickerTab([muted], id: "s")])
        .strip(
          PickerStrip(items: [
            PickerStripItem("Slow", id: "a"), PickerStripItem([muted], id: "b"),
          ]))
    ).render().regions.main?.props
    #expect(
      props?["scopes"]
        == [
          ["id": "w", "label": "Week"],
          ["id": "x", "label": ["Week ", ["t": "3", "s": "muted"]]],
        ])
    #expect(
      props?["tabs"]
        == [
          ["id": "r", "label": "Recent"],
          ["id": "s", "label": [["t": "3", "s": "muted"]]],
        ])
    #expect(
      props?["strip"]
        == [
          "items": [
            ["id": "a", "label": "Slow"],
            ["id": "b", "label": [["t": "3", "s": "muted"]]],
          ]
        ])
  }

  @Test func `an integer fact goes out as an integer and a fraction as a number`() {
    let props = Page<String>(
      main: Picker<String>(items: [
        PickerItem("Opus", id: "opus").facts(["ctx": 200_000, "share": 0.5])
      ])
    ).render().regions.main?.props
    guard case .array(let items)? = props?["items"],
      case .object(let item)? = items.first,
      case .object(let facts)? = item["facts"]
    else {
      Issue.record("no facts")
      return
    }
    #expect(facts["ctx"] == .integer(200_000))
    #expect(facts["share"] == .number(0.5))
  }

  @Test func `a menubar's menus compare and hash`() {
    let one = MenubarMenu("File", id: "file", items: ["new"])
    #expect(Set([one, MenubarMenu("File", id: "file", items: ["new"])]).count == 1)
  }
}
