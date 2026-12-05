import TernWire
import Testing

@testable import TernSDK

extension KindCoverage {
  /// The data page's kinds: each written kind's sample, and the kinds not written yet.
  static var data: PageKinds {
    PageKinds(unwritten: []) {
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
}

/// A `md` node, a kind of the text page, as a slide of a carousel.
private struct MarkdownSlide<Action>: Element {
  var anyElement: AnyElement<Action>

  init(_ text: String) {
    anyElement = AnyElement(kind: "md")
    anyElement.set("text", text)
  }
}

/// The sample blobs the recording sends before its frames, by name.
private enum Blob {
  static let photo = "4997455740e2d08e30bedd110a63c52c2fdd9ddbaf841a104c1ed84241edb94f"
  static let chart = "19ead0d752422f35248109d02b335efd2359e39eeee6eb842ee39365c9bfc63a"
  static let face = "dc9f48b21d26b5afbda10c60832eeb24b4953b9d2bf07a8171313d1b44bf2feb"
}

private let iconNames = [
  "app-btop", "app-bun", "app-claude", "app-codex", "app-deno", "app-docker",
  "app-go", "app-hammer", "app-helix", "app-hermes", "app-htop", "app-java",
  "app-node", "app-omp", "app-python", "app-ruby", "app-rust", "app-vim", "logo",
  "tern", "pi-mark", "arrow-up", "arrow-down", "arrow-left", "arrow-right", "back",
  "forward", "chev", "chev-r", "chev-up", "corner-down-right", "expand", "shrink",
  "minimize", "fit", "zoom-in", "zoom-out", "more", "grip", "compass", "check", "x",
  "x-circle", "warn", "info", "help", "bell", "shield", "shield-alert", "slash",
  "slash-circle", "lock", "key", "key-round", "plus", "minus", "clock", "timer",
  "doc", "file", "file-code", "file-image", "file-pdf", "file-plus", "files",
  "folder", "folder-go", "folder-minus", "folder-open", "folder-plus", "markdown",
  "note", "clipboard", "save", "inbox", "image", "newspaper", "trash", "branch",
  "commit", "merge", "rebase", "pull", "push", "fetch", "stash", "cherry", "diff",
  "unified", "split", "split-down", "revert", "history", "play", "pause", "stop",
  "rewind", "fast-forward", "frame-next", "frame-prev", "repeat", "redo", "undo",
  "run", "reel", "mic", "wave", "vibrate", "power", "send", "share", "open",
  "download", "copy", "scissors", "bold", "italic", "underline", "type", "align-left",
  "align-center", "align-right", "align-justify", "pen", "eraser", "wand", "cursor",
  "selection", "path-insert", "prompt", "vector", "blur", "ink", "palette", "columns",
  "grid", "sidebar", "tabs-h", "tabs-v", "dock-up", "dock-down", "dock-left",
  "dock-right", "pip", "pip-tl", "pip-tr", "pip-bl", "pip-exit", "layers", "stack",
  "kanban", "canvas", "diagram", "flow", "peek", "tree", "box", "eye", "eye-off",
  "terminal", "code", "braces", "binary", "bug", "cpu", "database", "server",
  "laptop", "monitor", "gauge", "activity", "chart", "plug", "puzzle", "wrench",
  "gear", "sliders", "stethoscope", "hash", "tag", "link", "globe", "broadcast",
  "search", "funnel", "funnel-x", "sort-x", "swap", "list", "list-checks", "pin",
  "keyboard", "user", "users", "message", "brain", "sparkle", "lightbulb", "bolt",
  "flame", "rocket", "moon", "sun", "cart", "footprints", "scale", "log-in",
  "log-out",
]

private func row(
  _ key: String, alignment: Alignment? = nil,
  @ElementBuilder<SampleAction> content: () -> [AnyElement<SampleAction>]
) -> some Element<SampleAction> {
  Row(alignment: alignment, spacing: .sm, content: content).id(key)
}

@Suite(.timeLimit(.minutes(1)))
struct DataPageTests {
  let page: RecordedPage

  init() throws {
    page = try RecordedPage("data")
  }

  @Test func `kv`() {
    page.expect(screen: "kv") {
      KV([
        KVItem("context", [TextSpan("prod", .error, .strong)]),
        KVItem("namespace", "default"),
        KVItem("pods", [TextSpan("9 running", .success)]),
        KVItem([TextSpan("region", .muted)], [TextSpan("eu-west-1", .mono)]),
      ])
      .id("grid")
      KV(
        [KVItem("branch", "main"), KVItem("ahead", "2"), KVItem("dirty", "yes")],
        layout: .inline
      )
      .id("inline")
    }
  }

  @Test func `stats`() {
    let milliseconds: [TextSpan] = [TextSpan("182", .mono), " ms"]
    page.expect(screen: "stats") {
      Stats([
        StatsItem("Services", value: "24", sub: "2 lagging"),
        StatsItem(
          "Failure rate", value: "0.42%", sub: "last quarter hour", tone: .warning,
          help: "Errors over 15 minutes"),
        StatsItem("Response time", value: milliseconds),
        StatsItem(
          [TextSpan("Deploys this week", .muted)], value: "7",
          sub: [TextSpan("1 reverted", .error)]),
      ])
      .id("overview")
      Stats([
        StatsItem("Open alerts", value: "3", sub: "1 paging", tone: .error),
        StatsItem("Queue", value: "0", tone: .success),
      ])
      .id("alerts")
    }
  }

  @Test func `a table of meters`() {
    let thresholds = Thresholds(warn: 0.7, bad: 0.9)
    page.expect(screen: "table pods") {
      Table(
        columns: [
          TableColumn("name", head: "Pod", truncation: .middle, priority: 3, grow: 1),
          TableColumn(
            "cpu", head: "CPU", alignment: .end, priority: 1, monospaced: true,
            sortable: true),
          TableColumn("mem", head: "Memory", priority: 2, grow: 1),
        ],
        rows: [
          TableRow(
            "api-7d9f8c6b5-x2kqp",
            cells: [
              "name": "api-7d9f8c6b5-x2kqp", "cpu": "120m",
              "mem": .meter(0.42, thresholds: thresholds, help: "42% of 2Gi"),
            ]),
          TableRow(
            "worker-5c8d7f9b4-m7lzt",
            cells: [
              "name": "worker-5c8d7f9b4-m7lzt", "cpu": "860m",
              "mem": .meter(0.76, thresholds: thresholds),
            ], help: "The worker pod"),
          TableRow(
            "scheduler-6b9c4d8f7-qq8rn",
            cells: [
              "name": "scheduler-6b9c4d8f7-qq8rn", "cpu": "35m",
              "mem": .meter(0.93, thresholds: thresholds),
            ]),
        ]
      )
      .sort(TableSort("cpu"))
      .id("pods")
    }
  }

  @Test func `a cell takes a literal, an interpolation, a variable and spans`() {
    let cpu = 250
    let pod = "api"
    let styled = TextSpan("x", .strong)
    let row = TableRow(
      "r",
      cells: [
        "a": "literal", "b": "\(cpu)m", "c": TableCell(pod), "d": TableCell(pod[...]),
        "e": [styled],
        "f": TableCell(styled), "g": TableCell(Spans([styled])), "h": .badge("up"),
        "i": .text("t", dot: .success),
      ])

    guard case .object(let fields) = row.json, case .object(let cells) = fields["cells"]
    else {
      Issue.record("the row has no cells")
      return
    }
    #expect(cells["a"] == .string("literal"))
    #expect(cells["b"] == .string("250m"))
    #expect(cells["c"] == .string("api"))
    #expect(cells["d"] == .string("api"))
    #expect(cells["e"] == TableCell([styled]).json)
    #expect(cells["f"] == cells["e"])
    #expect(cells["g"] == cells["e"])
    #expect(cells["h"] == TableCell.badge("up").json)
    #expect(cells["i"] == TableCell.text("t", dot: .success).json)
  }

  @Test func `a table of cells`() {
    page.expect(screen: "table text") {
      Table(
        columns: [
          TableColumn("name", head: "Service", truncation: .start, priority: 9, grow: 1),
          TableColumn("state", head: "State", alignment: .center, priority: 6),
          TableColumn("act", head: "Action", alignment: .end, priority: 8),
          TableColumn("trend", head: "Latency", priority: 1),
          TableColumn("usage", head: "Usage", priority: 2),
        ],
        rows: [
          TableRow(
            "api",
            cells: [
              "name": .text("api", dot: .success, help: "Live"),
              "state": .badge("live", tone: .success, help: "Serving traffic"),
              "act": .button(
                TableButton("Restart", act: "restart", icon: "repeat")
                  .keyboardShortcut(["r"]).variant(.primary)),
              "trend": .spark(
                [4, 5, 3, 6, 4], tone: .success, min: 0, max: 10, help: "last hour"),
              "usage": .meter(
                parts: [
                  MeterPart(0.5, token: "toolDiffAdded", label: "used"),
                  MeterPart(0.2, token: "error", label: "cache", hatch: true),
                ], tone: .info, thresholds: Thresholds(warn: 0.7, bad: 0.9),
                help: "used 50% and cache 20%"),
            ]),
          TableRow(
            "worker",
            cells: [
              "name": .text("worker", icon: "cpu", tone: .warning),
              "state": .badge("degraded", tone: .warning),
              "act": .button(
                TableButton("Promote", act: "promote").variant(.quiet).disabled()),
              "trend": .spark([9, 7, 8, 6, 7]),
              "usage": .meter(0.8, tone: .warning),
            ]
          )
          .disabled(),
          TableRow(
            "scheduler",
            cells: [
              "name": TableCell([TextSpan("scheduler", .strong)]),
              "state": .badge("down", tone: .error),
              "act": .button(TableButton("Delete", act: "delete").variant(.danger)),
              "trend": "flat",
              "usage": .meter(),
            ], menu: ["logs", "restart"]),
        ]
      )
      .id("cells")
    }
  }

  @Test func `a table to pick from`() {
    page.expect(screen: "table pick") {
      Table(
        columns: [
          TableColumn("name", head: "Service", truncation: .middle, priority: 9, grow: 1),
          TableColumn("state", head: "State", priority: 6),
          TableColumn("version", head: "Version", priority: 2, monospaced: true),
          TableColumn(
            "p95", head: "p95", alignment: .end, priority: 7, monospaced: true),
          TableColumn("trend", head: "Latency", priority: 1),
          TableColumn("act", alignment: .end, priority: 8),
        ],
        rows: [
          TableRow(
            "api-gateway",
            cells: [
              "name": .text("api-gateway", dot: .success),
              "state": .badge("live", tone: .success), "version": "1.4.2",
              "p95": "182 ms", "trend": .spark([3, 4, 4, 5, 4], min: 0), "act": "",
            ], menu: ["logs", "restart"]),
          TableRow(
            "billing",
            cells: [
              "name": .text("billing", dot: .pending),
              "state": .badge("waiting", tone: .pending), "version": "2.0.0",
              "p95": "96 ms", "trend": .spark([2, 2, 3, 2, 4], tone: .pending),
              "act": .button(
                TableButton("Promote", act: "promote").variant(.primary)
                  .keyboardShortcut(["p"])),
            ], help: "Owned by the billing team", menu: ["logs", "restart"]),
          TableRow(
            "legacy",
            cells: [
              "name": .text("legacy", dot: .muted, icon: "box"),
              "state": .badge("waiting", tone: .pending), "version": "0.9.8",
              "p95": "340 ms",
              "trend": .spark([5, 5, 5, 5, 5], tone: .muted, min: 0, max: 10),
              "act": .button(TableButton("Promote", act: "promote")),
            ], menu: ["logs"]),
          TableRow(
            "worker",
            cells: [
              "name": .text("worker", dot: .error),
              "state": .badge("down", tone: .error), "version": "1.4.2", "p95": "-",
              "trend": .spark([0, 0, 0, 0, 0], tone: .error), "act": "",
            ]
          )
          .disabled(reason: "Restarting"),
        ]
      )
      .selectable()
      .selected("billing")
      .empty("No hosts yet")
      .id("services")
    }
  }

  @Test func `an empty table`() {
    page.expect(screen: "table empty") {
      Table(columns: [TableColumn("name", head: "Service", grow: 1)], rows: [])
        .empty("No services match this filter")
        .id("empty")
    }
  }

  @Test func `a table of picks and a bar`() {
    let picksHint: [TextSpan] = [
      TextSpan("Space", .key), " picks, ", TextSpan("cmd+a", .key), " all",
    ]
    page.expect(screen: "table bulk") {
      Table(
        columns: [
          TableColumn(
            "name", head: "Service", priority: 9, grow: 1, monospaced: true,
            sortable: true),
          TableColumn("status", head: "Status", priority: 5, sortable: true),
          TableColumn(
            "age", head: "Updated", alignment: .end, priority: 7, monospaced: true,
            sortable: true),
        ],
        rows: [
          TableRow(
            "billing",
            cells: [
              "name": "billing", "status": .text("live", dot: .success), "age": "4m 12s",
            ]),
          TableRow(
            "web",
            cells: [
              "name": "web", "status": .text("degraded", dot: .warning), "age": "18m",
            ]),
          TableRow(
            "api",
            cells: [
              "name": "api", "status": .text("live", dot: .success), "age": "1h 2m",
            ]),
          TableRow(
            "worker",
            cells: ["name": "worker", "status": .text("down", dot: .error), "age": "3d"]
          )
          .disabled(reason: "locked by a rollout"),
        ]
      )
      .multi()
      .variant(.check)
      .picked(["billing", "web"])
      .sort(TableSort("name", .descending))
      .bar([
        TableButton("Restart", act: "restart", icon: "repeat"),
        TableButton("Delete", act: "delete").variant(.danger)
          .help("Delete the picked services"),
        TableButton("Hold", act: "hold").variant(.quiet).disabled(),
      ])
      .hint(picksHint)
      .id("services")
    }
  }

  @Test func `a table with a bar variant`() {
    let openHint: [TextSpan] = [TextSpan("Enter", .key), " opens the chosen row"]
    page.expect(screen: "table bar") {
      Table(
        columns: [
          TableColumn(
            "branch", head: "Branch", truncation: .start, priority: 9, grow: 1,
            monospaced: true),
          TableColumn("status", head: "Status", priority: 5),
          TableColumn(
            "age", head: "Updated", alignment: .end, priority: 7, monospaced: true,
            sortable: true),
        ],
        rows: [
          TableRow(
            "main",
            cells: [
              "branch": "main",
              "status": .text("protected", icon: "lock", tone: .muted), "age": "2d",
            ]
          )
          .disabled(),
          TableRow(
            "feature-cache-warmup-for-large-monorepos",
            cells: [
              "branch": "feature/cache-warmup-for-large-monorepos",
              "status": .text("ahead 3", dot: .info), "age": "12m",
            ]),
          TableRow(
            "fix-login-redirect",
            cells: [
              "branch": "fix/login-redirect", "status": .text("merged", dot: .success),
              "age": "1h",
            ]),
          TableRow(
            "chore-bump-deps",
            cells: [
              "branch": "chore/bump-deps", "status": .text("behind 1", dot: .warning),
              "age": "3h",
            ]),
        ]
      )
      .multi()
      .variant(.bar)
      .picked(["chore-bump-deps"])
      .sort(TableSort("age", .descending))
      .hint(openHint)
      .bar([
        TableButton("Merge", act: "merge", icon: "merge"),
        TableButton("Delete", act: "delete").variant(.danger).keyboardShortcut(["delete"]
        ),
        TableButton("Rebase", act: "rebase").variant(.quiet).disabled()
          .help("Nothing to rebase"),
      ])
      .id("branches")
    }
  }

  @Test func `a tree`() {
    page.expect(screen: "tree") {
      Tree([
        TreeNode(
          "src", id: "src", icon: "folder",
          children: [
            TreeNode("main.rs", id: "src/main.rs", icon: "file-code"),
            TreeNode([TextSpan("lib.rs", .muted)], id: "src/lib.rs", icon: "file-code"),
            TreeNode(
              "kinds", id: "src/kinds", icon: "folder",
              children: [TreeNode("data.rs", id: "src/kinds/data.rs", icon: "file-code")]
            )
            .open(false),
          ]
        )
        .open(),
        TreeNode("docs", id: "docs", icon: "folder", children: []).open(),
        TreeNode("Cargo.toml", id: "Cargo.toml", icon: "file"),
      ])
      .id("files")
    }
  }

  @Test func `json`() {
    page.expect(screen: "json") {
      JSON(
        .object([
          "name": "highlight_batch", "ts": 62_213.5,
          "args": .object(["stream": 0, "lines": 70]),
        ]), open: 1
      )
      .id("object")
      JSON(
        .array([
          .array([3, "vt"]), 98, .object(["ok": true, "note": .null]),
        ]), open: 0
      )
      .id("array")
      JSON(
        .object([
          "lines": "first\nsecond", "tags": .array(["a", "b"]),
          "nested": .object(["deep": .object(["deeper": 1])]),
        ]), open: 2
      )
      .id("nested")
      JSON("ready").id("scalar")
    }
  }

  @Test func `badges`() {
    page.expect(screen: "badge") {
      Row(spacing: .sm) {
        Badge("untoned").id("untoned")
        Badge("neutral").tone(.neutral).id("neutral")
        Badge("accent").tone(.accent).id("accent")
        Badge("info").tone(.info).id("info")
        Badge("passed").tone(.success).id("success")
        Badge("warning").tone(.warning).id("warning")
        Badge("failed").tone(.error).id("error")
        Badge("pending").tone(.pending).id("pending")
        Badge("muted").tone(.muted).id("muted")
        Badge("user").tone(.user).id("user")
      }
      .wrap()
      .id("tones")
    }
  }

  @Test func `keycaps`() {
    page.expect(screen: "kbd") {
      row("palette", alignment: .center) {
        Kbd("cmd", "shift", "p").id("combo")
        Text([TextSpan("quick switcher", .muted)]).id("label")
      }
      Kbd(
        "ctrl", "control", "alt", "option", "opt", "shift", "cmd", "command", "meta",
        "super", "win"
      )
      .id("modifiers")
      Kbd(
        "enter", "return", "esc", "escape", "tab", "backspace", "delete", "del", "space",
        "up", "down", "left", "right", "pageup", "pagedown", "home", "end"
      )
      .id("named")
      Kbd("o", "/", "f1", "f5", "f24", "fn", "\u{2318}").id("letters")
      Kbd("ctrl", "o").accessibilityLabel("Control O").id("aria")
    }
  }

  @Test func `icon glyphs`() {
    page.expect(screen: "icon glyphs") {
      Row(spacing: .sm) {
        for name in iconNames {
          Icon(IconName(rawValue: name)).id(name)
        }
      }
      .wrap()
      .id("names")
    }
  }

  @Test func `icon extras`() {
    page.expect(screen: "icon extras") {
      Row(alignment: .center, spacing: .sm) {
        Icon("branch").tone(.accent).id("toned")
        Icon("warn").accessibilityLabel("Warning").id("labelled")
        Icon("icon.folder").id("dotted")
        Icon("success").id("success")
        Icon("error").id("error")
        Icon("warning").id("warning")
        Icon("pending").id("pending")
        Icon("git").id("git")
        Icon("omp").id("omp")
        Icon("path").id("path")
        Icon("provider-anthropic").id("provider-anthropic")
        Icon("provider:openai").id("provider-openai")
        Icon("provider:llama.cpp").id("provider-llama")
        Icon("mi-rust").id("mi-rust")
        Icon("mi-folder-src-open").id("mi-folder-src-open")
      }
      .wrap()
      .id("extras")
    }
  }

  @Test func `avatar sizes`() {
    page.expect(screen: "avatar sizes") {
      row("circles", alignment: .center) {
        Avatar("Ada", seed: "ada@example.com").size(.xs).id("xs")
        Avatar("Ada", seed: "ada@example.com").size(.sm).id("sm")
        Avatar("Ada", seed: "ada@example.com").size(.md).id("md")
        Avatar("Ada", seed: "ada@example.com").size(.lg).id("lg")
      }
      row("squares", alignment: .center) {
        for (key, size) in [
          ("xs", AvatarSize.xs), ("sm", .sm), ("md", .md), ("lg", .lg),
        ] {
          Avatar("ci", seed: "acme/ci").variant(.square).help("acme/ci").size(size)
            .id(key)
        }
      }
    }
  }

  @Test func `avatar statuses`() {
    page.expect(screen: "avatar status") {
      row("statuses", alignment: .center) {
        for (key, tone) in [
          ("neutral", Tone.neutral), ("accent", .accent), ("info", .info),
          ("success", .success), ("warning", .warning), ("error", .error),
          ("pending", .pending), ("muted", .muted), ("user", .user),
        ] {
          Avatar("Grace", seed: "grace").status(tone).id(key)
        }
      }
      row("squares-status", alignment: .center) {
        Avatar("ci", seed: "acme/ci").variant(.square).status(.success).help("CI bot")
          .id("bot")
        Avatar("k8", seed: "acme/k8").variant(.square).status(.error).size(.lg)
          .id("repo")
      }
    }
  }

  @Test func `avatar sources`() {
    page.expect(screen: "avatar sources") {
      row("sources", alignment: .center) {
        Avatar(icon: "provider:anthropic").help("Anthropic").size(.lg).id("provider")
        Avatar(icon: "provider:openai").help("OpenAI").size(.md).id("openai")
        Avatar("main", icon: "branch").variant(.square).size(.md).id("square-icon")
        Avatar("Ben", seed: "ben@example.com", blob: Blob.face).id("picture")
        Avatar("ci", blob: Blob.face).variant(.square).id("square-picture")
        Avatar("Eve", icon: "not-an-icon").id("unknown-icon")
        Avatar().id("blank")
      }
    }
  }

  @Test func `avatar stacks`() {
    page.expect(screen: "avatars") {
      Avatars(
        [
          AvatarsItem("Ada", seed: "ada@example.com", status: .success),
          AvatarsItem("Grace", seed: "grace@example.com"), AvatarsItem("Linus"),
          AvatarsItem("Eve"), AvatarsItem("Ben"),
        ], max: 4, size: .md, label: "5 reviewers"
      )
      .id("reviewers")
      Avatars(
        [
          AvatarsItem(icon: "provider:anthropic", help: "Anthropic"),
          AvatarsItem(icon: "provider:openai", help: "OpenAI"),
          AvatarsItem(icon: "provider:llama.cpp", help: "llama.cpp"),
        ], size: .lg
      )
      .id("providers")
      Avatars(
        ["infra", "web", "api", "ops", "ml"].map {
          AvatarsItem($0, seed: "acme/" + $0, variant: .square, help: "acme/" + $0)
        }, max: 3, size: .sm, label: "acme/infra - 5 repos"
      )
      .id("repos")
      Avatars(
        [
          AvatarsItem("Ada", blob: Blob.face), AvatarsItem("Eve"), AvatarsItem("Ben"),
          AvatarsItem("Cara"),
        ], max: 2, size: .xs, label: "9 watching"
      )
      .id("watchers")
    }
  }

  @Test func `images`() {
    page.expect(screen: "image") {
      Image(blob: Blob.photo, alt: "Mountain at dawn")
        .naturalSize(width: 480, height: 240).help("Mountain at dawn")
        .frame(maxHeight: .lines(10)).id("photo")
      Image(blob: Blob.chart, alt: "Test trend chart").frame(maxWidth: .characters(40))
        .id("chart")
      Image(builtin: .omp, alt: "omp mark").naturalSize(width: 96, height: 96).id("omp")
      Image(blob: "not-sent", alt: "Pipeline graph").id("missing")
      Image(blob: Blob.photo, alt: "Release shot").link("https://example.com/shot")
        .path("shots/home.png").help("shots/home.png").frame(maxHeight: .lines(6))
        .gestures(click: "preview").id("linked")
      Image(blob: Blob.photo, alt: "Meadow") {
        Col {}.grow().id("fill")
        Row {
          Image(builtin: .omp, alt: "Sprite").role("sprite")
            .naturalSize(width: 96, height: 96).id("sprite")
        }
        .justify(.end).id("foot")
      }
      .role("meadow").naturalSize(width: 480, height: 240).id("meadow")
    }
  }

  @Test func `carousels`() {
    page.expect(screen: "carousel") {
      Carousel(index: 1) {
        Image(blob: Blob.photo, alt: "Mountain").help("screenshot-1.png").id("slide-1")
        Image(blob: Blob.chart, alt: "Chart").help("screenshot-2.png").id("slide-2")
        MarkdownSlide("## Release notes\n\n- faster sync").id("slide-3")
      }
      .help("Screenshots").variant(.peek).slideHeight(.pixels(200)).id("shots")
      Carousel(index: 2) {
        Image(blob: Blob.photo, alt: "Mountain").help("frame-1.png").id("slide-1")
        Image(blob: Blob.chart, alt: "Chart").help("frame-2.png").id("slide-2")
        MarkdownSlide("## Release notes\n\n- faster sync").id("slide-3")
      }
      .variant(.arrows).loop().slideHeight(.lines(10)).id("gallery")
      Carousel {
        Image(blob: Blob.photo, alt: "Mountain").help("frame-1.png").id("slide-1")
        MarkdownSlide("## Release notes\n\n- faster sync").id("slide-2")
      }
      .variant(.strip).slideHeight(.characters(40)).loop(false).id("filmstrip")
    }
  }

  @Test func `media`() {
    page.expect(screen: "media") {
      Media("shots/home.png").frame(maxHeight: .lines(10)).id("shot")
      row("pair") {
        Media("assets/logo.png", rev: "HEAD", compare: "logo").id("before")
        Media("assets/logo.png", compare: "logo").id("after")
      }
      Media("/home/dev/acme/docs/spec.pdf")
        .frame(maxWidth: .characters(60), maxHeight: .lines(8)).id("doc")
    }
  }

  @Test func `attachment chips`() {
    page.expect(screen: "attachment chips") {
      Attachment("homepage-feedback.pdf", size: 2_400_000).variant(.chip)
        .path("/tmp/homepage-feedback.pdf")
        .actions([IconAct("download", icon: "download", help: "Download")]).id("pdf")
      Attachment("shot-1.png", size: 183_000, mime: "image/png").blob(Blob.photo)
        .meta("PNG - 183 KB").id("image")
      Attachment("runs-2026-10.csv", size: 4_200).state(.uploading).progress(0.62)
        .removable().id("uploading")
      Attachment("export", size: 88_000).fileExtension("json").state(.processing)
        .id("processing")
      Attachment("export.parquet").state(.error).error("Upload failed - network lost")
        .removable().actions([IconAct("open", icon: "open", help: "Open")]).id("error")
      Attachment("notes.md", size: 1_500, mime: "text/markdown").state(.done)
        .link("https://example.com/notes").id("done")
      Attachment("clip", size: 3_100_000, mime: "audio/mpeg").fileExtension("mp3")
        .state(.idle).id("audio")
    }
  }

  @Test func `attachment tiles`() {
    page.expect(screen: "attachment tiles") {
      Row(spacing: .sm) {
        Attachment("shot-1.png").variant(.tile).blob(Blob.photo).removable().id("thumb")
        Attachment("runs.csv", size: 4_200).variant(.tile).id("csv")
        Attachment("Keynote-presentation-final-v3.key", size: 9_800_000).variant(.tile)
          .id("long")
        Attachment("upload.zip").variant(.tile).state(.uploading).progress(0.4).id("zip")
        Attachment("frame.png").variant(.tile).blob(Blob.chart).state(.processing)
          .id("frame")
        Attachment("spec.pdf").variant(.tile).state(.error).error("Too large")
          .removable().id("spec")
        Attachment("main.rs").variant(.tile).state(.done).id("main-rs")
      }
      .wrap()
      .id("tray")
    }
  }

  @Test func `attachment pills`() {
    page.expect(screen: "attachment pills") {
      Row(spacing: .sm) {
        Attachment("report.pdf").variant(.pill).removable().id("report")
        Attachment("shot.png", mime: "image/png").variant(.pill).id("shot")
        Attachment("app/server/src/routes/users-controller-handlers.ts").variant(.pill)
          .path("app/server/src/routes/users-controller-handlers.ts").id("long-path")
        Attachment("video.mov").variant(.pill).state(.uploading).progress(0.3).id("video")
        Attachment("big.zip").variant(.pill).state(.error).error("Too large").removable()
          .id("big")
      }
      .wrap()
      .id("tray")
    }
  }
}
