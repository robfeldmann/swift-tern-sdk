import CustomDump
import Foundation
import TernCore
import TernSDK
import TernWire
import Testing

/// Every public kind of the nine pages, written by the name a program writes it by, in
/// one file that imports `Foundation`, `TernSDK` and `TernWire` together: a name that
/// two pages, `Foundation` or the wire both declare is ambiguous here and fails to
/// build, so no kind takes a name another module has (`CalendarView`, `DateView` and
/// `ProgressView` are suffixed for `Foundation`'s `Calendar`, `Date` and `Progress`).
struct KindNamesTests {
  /// What the page sends.
  enum AppAction: Equatable {
    case save
  }

  /// The layout page's kinds.
  private static func layoutKinds() -> some Element<AppAction> {
    Col {
      Row { Spacer() }
      Card("Deploy") { Rule() }
      Section("Env") {}
      Split {}
      Scroll {}
      Empty()
    }
  }

  /// The text page's kinds.
  private static func textKinds() -> some Element<AppAction> {
    Col {
      Text("Saved")
      Md("## Release")
      Math("e^{i\\pi} + 1 = 0")
      Ansi("\u{1b}[32mok\u{1b}[0m")
      Rows(["name  size"])
      Diff("@@ -1 +1 @@\n-a\n+b\n")
      Code("let x = 1")
    }
  }

  /// The data page's kinds.
  private static func dataKinds() -> some Element<AppAction> {
    Col {
      Attachment("report.pdf")
      Avatar("Ada")
      Avatars([AvatarsItem("Ada")])
      Badge("passed")
      Carousel { Image(builtin: .omp) }
      Icon("branch")
      Image(blob: "0")
      JSON(.null)
      Kbd("cmd", "p")
      KV([KVItem("branch", "main")])
      Media("shots/home.png")
      Stats([StatsItem("Services", value: "24")])
      Table(columns: [TableColumn("name")], rows: [TableRow("api")])
      Tree([TreeNode("src", id: "src")])
    }
  }

  /// The lists page's kinds.
  private static func listsKinds() -> some Element<AppAction> {
    Col {
      Tabs([TabsItem("Logs", id: "logs")], selection: "logs")
      Breadcrumb([BreadcrumbItem("acme", id: "acme")])
      Pager(page: 1, total: 30, size: 10)
      Nav([NavItem("Overview", id: "overview")], active: "overview")
      List { Item("Logs") }
      Menu("More", items: ["copy"])
      Menubar([MenubarMenu("File", id: "file", items: ["new"])])
      Picker(items: [PickerItem("Sonnet", id: "sonnet")], selection: "sonnet")
    }
  }

  /// The motion page's kinds.
  private static func motionKinds() -> some Element<AppAction> {
    Col {
      Chart(bars: [ChartBar(1)])
      Effort(.high)
      Elapsed(age: 1_000)
      Meter(0.5)
      ProgressView(0.5)
      Rate(1, unit: "tok/s")
      Shimmer("Thinking…")
      Skeleton(.rows)
      Spinner("Fetching", style: .dots)
    }
  }

  /// The input page's kinds.
  private static func inputKinds() -> some Element<AppAction> {
    Col {
      Button("Deploy", action: .save)
      Buttons {}
      CalendarView()
      DateView()
      Editor()
      Field {}
      Input()
      Otp()
      Select([])
      Slider(value: 0)
      Switch(isOn: false)
    }
  }

  /// The chrome page's kinds.
  private static func chromeKinds() -> some Element<AppAction> {
    Col {
      Status { Seg("main") }
      Toast("Saved")
      Overlay("Inspector", side: .right, size: .fraction(0.4)) {}
    }
  }

  /// The work page's kinds.
  private static func workKinds() -> some Element<AppAction> {
    Col {
      Checklist(phases: [])
      Suggestions([])
      Block("ls") {}
      Agent("runner")
      Message {}
      Stacktrace()
      Trace()
      Questions()
      Prefs()
      Tool("bash", title: "Run")
    }
  }

  /// The el page's kinds: the tags that share a name with a global or a keyword of
  /// another module.
  private static func elKinds() -> some Element<AppAction> {
    Col {
      div { p { "Saved" } }
      span { code { "x" } }
      section { nav { main { kbd { mark { "k" } } } } }
      table { tr { td { label { "a" } } } }
      form { input(type: .checkbox) }
      button { "Go" }
    }
  }

  /// The kinds of `node` and everything under it.
  private static func kinds(of node: Node) -> Set<Kind> {
    var kinds: Set<Kind> = []
    var pending = [node]
    while let node = pending.popLast() {
      kinds.insert(node.kind)
      pending.append(contentsOf: node.children)
    }
    return kinds
  }

  @Test func `every kind of the nine pages draws on one page whose imports share names`()
  {
    let page = Page(
      main: Col {
        Self.layoutKinds()
        Self.textKinds()
        Self.dataKinds()
        Self.listsKinds()
        Self.motionKinds()
        Self.inputKinds()
        Self.chromeKinds()
        Self.workKinds()
        Self.elKinds()
      })
    let drawn = page.render().regions.main.map { Self.kinds(of: $0) } ?? []

    expectNoDifference(
      drawn.map(\.rawValue).sorted(), Kind.reference.map(\.rawValue).sorted())
  }
}
