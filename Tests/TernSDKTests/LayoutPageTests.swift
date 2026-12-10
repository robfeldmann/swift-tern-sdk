import TernCore
import TernSDK
import TernWire
import Testing

// snippet.kind-coverage
extension KindCoverage {
  /// The layout page's kinds: each written kind's sample, and the kinds not written yet.
  static var layout: PageKinds {
    PageKinds(unwritten: []) {
      Col {}
      Row {}
      Card("Deploy") {}
      Section("Env") {}
      Split {}
      Scroll {}
      Empty()
      Rule()
      Spacer()
    }
  }
}
// snippet.end

/// The reference's layout page, rebuilt with the SDK's builders, against the recording of
/// the page as Tern's TypeScript SDK sent it.
@Suite(.timeLimit(.minutes(1)))
struct LayoutPageTests {
  /// The text of the source pane of the `split` screens, a Lua call.
  static let source = "print(\"hello\")"  // swiftlint:disable:this no_print

  /// The recording, replayed.
  let page: RecordedPage

  init() throws {
    page = try RecordedPage("layout")
  }

  /// A `col` of two texts keyed `a` and `b`.
  static func pair(
    _ key: String, spacing: Spacing, alignment: Alignment? = nil, _ first: String,
    _ second: String
  ) -> Col<SampleAction> {
    Col(alignment: alignment, spacing: spacing) {
      Text(first).id("a")
      Text(second).id("b")
    }
    .id(key)
  }

  /// A `row` of the label `label`, a pair of files and a badge, aligned by `alignment`.
  static func aligned(_ key: String, _ alignment: Alignment) -> Row<SampleAction> {
    Row(alignment: alignment, spacing: .md) {
      Text(key).id("label")
      pair("pair", spacing: .none, "main.rs", "lib.rs")
      Text("2 files").id("badge")
    }
    .id(key)
  }

  /// A `col` keyed `key` of one text keyed `a`.
  static func pane(_ key: String, _ text: String) -> Col<SampleAction> {
    Col(spacing: .none) { Text(text).id("a") }.id(key)
  }

  /// The `min` the wire carries for `split`, `nil` when it sends none.
  static func min(of split: Split<String>) -> JSONValue? {
    Page(main: split).render().regions.main?.props["min"]
  }

  /// The page whose handlers the next test asks: a section, a card and a split.
  static func handlerPage() -> Page<String> {
    Page(
      main: Col {
        Section("S") {}.onToggle { $0 ? "folded" : "unfolded" }.id("section")
        Card("C") {}.onToggle { $0 ? "folded" : "unfolded" }.id("card")
        Split(.row) {}.onChange { shares in
          shares.map { String($0) }.joined(separator: ",")
        }
        .id("split")
      })
  }

  /// A `toggle` event on `node` carrying `payload`.
  static func toggle(on node: String, _ payload: ToggleEvent) -> RoutedEvent {
    RoutedEvent(surface: nil, node: node, event: .toggle(payload))
  }

  /// A `change` event on the split carrying `value`.
  static func change(_ value: JSONValue?) -> RoutedEvent {
    RoutedEvent(
      surface: nil, node: "main.split",
      event: .change(ChangeEvent(surface: "s1", id: "main.split", value: value)))
  }

  @Test func `col and row`() {
    page.expect(screen: "col and row") {
      Col(spacing: .md) {
        Row(alignment: .start, spacing: .lg) {
          Self.pair("gap-none", spacing: .none, "none", "another line")
          Self.pair("gap-xs", spacing: .xs, "xs", "another line")
          Self.pair("gap-sm", spacing: .sm, "sm", "another line")
          Self.pair("gap-md", spacing: .md, "md", "another line")
          Self.pair("gap-lg", spacing: .lg, "lg", "another line")
        }
        .id("gaps")
        Col(spacing: .sm) {
          Self.aligned("start", .start)
          Self.aligned("center", .center)
          Self.aligned("end", .end)
          Self.aligned("baseline", .baseline)
          Self.aligned("stretch", .stretch)
        }
        .id("aligns")
        Row(spacing: .sm) {
          Text("justify between: left").id("a")
          Text("right").id("b")
        }
        .justify(.between).id("between")
        Row(spacing: .sm) {
          Text("justify end: left").id("a")
          Text("right").id("b")
        }
        .justify(.end).id("end-just")
        Row(spacing: .sm) {
          Text("justify start").id("a")
          Text("next").id("b")
        }
        .justify(Justification(rawValue: "start")).id("start-just")
        Self.pair(
          "col-justify", spacing: .xs, alignment: .end, "col align end, justify between",
          "another line"
        )
        .justify(.between)
        Row(spacing: .none) {
          Row(spacing: .none) {
            Text("row gap none").id("a")
            Text("second").id("b")
          }
          .id("none")
          Row(spacing: .xs) {
            Text("row gap xs").id("a")
            Text("second").id("b")
          }
          .id("xs")
        }
        .id("row-gaps")
        Row(alignment: .start, spacing: .lg) {
          Self.pair("start", spacing: .xs, alignment: .start, "col align start", "wide")
          Self.pair(
            "center", spacing: .xs, alignment: .center, "col align center", "wide")
          Self.pair("end", spacing: .xs, alignment: .end, "col align end", "wide")
          Self.pair(
            "baseline", spacing: .xs, alignment: .baseline, "col align baseline", "wide")
          Self.pair(
            "stretch", spacing: .xs, alignment: .stretch, "col stretch, justify end",
            "wide"
          )
          .justify(.end)
        }
        .id("col-aligns")
        Row(spacing: .sm) {
          for (key, word) in zip(
            "abcdef", ["one", "two", "three", "four", "five", "six"])
          {
            Text(word).id(String(key))
          }
        }
        .wrap().id("wrapping")
      }
      .wrap().id("stacks")
    }
  }

  @Test func card() {
    page.expect(screen: "card") {
      Col(spacing: .md) {
        Card("Services", icon: .server, meta: "18 · 3 slow") {
          Text("queue, mailer, cache and 15 more").id("list")
        } end: {
          Row(spacing: .sm) {
            Button("Refresh", icon: .repeat, action: "refresh")
              .keyboardShortcut(["r"]).gestures(click: "refresh").id("refresh")
            Button("More").variant(.quiet).controlSize(.sm).id("more")
          }
        }
        .id("services")
        Card(
          [TextSpan("Notes", .strong), TextSpan("  draft", .muted)],
          meta: [
            TextSpan("updated 5 min ago", .muted)
          ]
        ) {
          Text("Body text sits beneath the head text.").id("body")
        }
        .id("notes")
        Card("git log") {
          Text("role lens.git.log implies a branch icon").id("body")
        }
        .role("lens.git.log").help("Tooltip on the card").accessibilityLabel(
          "Git log card"
        )
        .link("https://example.com/acme-api/log").mark(.pick).id("git")
        Card {
          Text("the head child is a node, not text").id("body")
        } header: {
          Text("Head as a node")
        }
        .id("head-node")
        Card("selected") { Text("an accent ring and halo").id("body") }
          .selected().id("selected")
        Card("inset") { Text("the body is flush with the edges").id("body") }
          .inset().id("inset")
        Card("the bare variant") {
          Text("a plain head row over an indented body").id("body")
        }
        .variant(.bare).status(.done).collapsible().id("bare")
        Card {
          Text("No head: nothing above the body.").id("body")
        } header: {
        }
        .id("nohead")
      }
      .id("cards")
    }
  }

  @Test func `flex sizing`() {
    page.expect(screen: "flex sizing") {
      Col(spacing: .md) {
        Row(spacing: .sm) {
          Text("grow 1, shrink 0").grow().shrink(0).id("grow")
          Text("shrink 1").shrink().id("shrink")
          Row {}.grow().id("push")
          Text("pushed to the far end").id("end")
        }
        .id("grow-shrink")
        Row(spacing: .sm) {
          Text("basis 0.5").basis(.fraction(0.5)).id("half")
          Text("basis content").basis(.content).id("content")
          Text("basis 0.25").basis(.fraction(0.25)).id("quarter")
        }
        .id("basis")
        Row(spacing: .sm) {
          Text("min w 40ch").frame(minWidth: .characters(40)).id("min-w")
          Text("min h 10lines").frame(minHeight: .lines(10)).id("min-h")
          Text("min w 0.25").frame(minWidth: .fraction(0.25)).id("min-frac")
        }
        .id("min")
        Row(alignment: .start, spacing: .sm) {
          Text("max w 20ch, long text").frame(maxWidth: .characters(20)).id("max-w")
          Col(spacing: .none) {
            for (key, word) in zip("abcde", ["one", "two", "three", "four", "five"]) {
              Text("clipped line \(word)").id(String(key))
            }
          }
          .frame(maxHeight: .lines(3)).id("max-h")
          Text("max w 0.5").frame(maxWidth: .fraction(0.5)).id("max-frac")
        }
        .id("max")
        Text("hidden: not laid out").hidden().id("hidden")
        Text("the sibling after a hidden node").id("visible")
      }
      .id("flex")
    }
  }

  @Test func `card status`() {
    let statuses: [(String, String, WorkStatus)] = [
      ("pending", "Pending", .pending), ("running", "Running", .running),
      ("done", "Done", .done), ("error", "Failed", .error),
      ("cancelled", "Canceled", .cancelled),
    ]
    let bodies = ["queued", "building now", "finished", "exit 2", "stopped by the user"]
    page.expect(screen: "card status") {
      Col(spacing: .sm) {
        for ((key, title, status), body) in zip(statuses, bodies) {
          Card(title) { Text(body).id("body") }
            .status(status).tone(status == .error ? .error : nil).id(key)
        }
      }
      .id("statuses")
    }
  }

  @Test func `card tones`() {
    let tones: [(Tone?, WorkStatus?)] = [
      (nil, .running), (.neutral, nil), (.accent, nil), (.info, nil), (.success, .done),
      (.warning, nil), (.error, .error), (.pending, .pending), (.muted, .cancelled),
      (.user, nil),
    ]
    page.expect(screen: "card tones") {
      Row(spacing: .sm) {
        for (tone, status) in tones {
          let name = tone?.rawValue ?? "untoned"
          Card(name) { Text("Body").id("body") }
            .tone(tone).status(status).basis(.fraction(0.48)).grow().id(name)
        }
      }
      .wrap().id("tones")
    }
  }

  /// The `card fold` screen.
  @Test func `card fold`() {
    page.expect(screen: "card fold") {
      Col(spacing: .md) {
        Card("Open") {
          for line in 1...5 { Text("check \(line): ok").id("l\(line)") }
        }
        .status(.done).role("lens.build").collapsible().id("open")
        Card("Collapsed") {
          for line in 1...2 { Text("check \(line): ok").id("l\(line)") }
        }
        .status(.done).collapsible().collapsed().id("collapsed")
        Card("Collapsed, showing 2 lines") {
          Text("check 1: ok").id("l1")
          Text("check 2: ok").id("l2")
          Text("step 3: failed").id("l3")
          Text("step 4: skipped").id("l4")
          Text("step 5: skipped").id("l5")
        }
        .status(.error).tone(.error).collapsible().collapsed()
        .preview(.lines(2)).id("preview-lines")
        Card("Collapsed, preview auto") {
          Text("line one").id("l1")
          Text("line two").id("l2")
          Text("line three").id("l3")
        }
        .collapsible().collapsed().preview(.auto).id("preview-auto")
      }
      .id("folds")
    }
  }

  @Test func section() {
    page.expect(screen: "section") {
      Col(spacing: .md) {
        Section([TextSpan("Environment", .strong), TextSpan(" 2", .muted)]) {
          Text("PATH /usr/bin").id("path")
          Text("HOME /Users/dev").id("home")
        }
        .collapsible().collapsed(false).id("env")
        Section("Collapsed section") {
          Text("hidden while collapsed").id("hidden-body")
        }
        .collapsible().collapsed().id("env2")
        Section {
          Text("the head child is a node").id("body")
        } header: {
          Text("Head as a node")
        }
        .collapsible().id("node-head")
        Section("Plain section") {
          Text("a section with no fold").id("body")
        }
        .id("plain")
      }
      .id("sections")
    }
  }

  @Test func split() {
    page.expect(screen: "split") {
      Col(spacing: .md) {
        Split(.row, sizes: [0.36, 0.64]) {
          Col(spacing: .none) {
            Text("server.lua").id("a")
            Text("client.lua").id("b")
          }
          .id("files")
          Self.pane("source", Self.source)
        }
        .variant(.hairline).minimums([.characters(18), .characters(30)]).id("browser")
        Split(.col, sizes: [0.6, 0.4]) {
          Self.pane("top", "build facts")
          Self.pane("bottom", "the second card")
        }
        .variant(.gutter).height(.lines(11)).active(0).id("gutter")
        Split(.row, sizes: [0.5, 0.25, 0.25]) {
          Self.pane("one", "pane one")
          Self.pane("two", "pane two")
          Self.pane("three", "pane three")
        }
        .variant(.tiles).minimum(.characters(18)).id("tiles")
        Split(sizes: [0.5, 0.5]) {
          Self.pane("left", "no minimum")
          Self.pane("right", "a fifth of the split")
        }
        .minimums([nil, .fraction(0.2)]).frame(maxHeight: .lines(12)).id("null-min")
        Split(.row) {
          Self.pane("only", "the split keeps 30 cells")
        }
        .frame(minWidth: .characters(30)).grow().id("bounded")
      }
      .id("splits")
    }
  }

  @Test func `split drag`() {
    #expect(page.states(of: "split drag").count == 2)
    for (state, sizes, active) in [(0, [0.36, 0.64], nil), (1, [0.3, 0.7], 0)] {
      page.expect(screen: "split drag", state: state) {
        Split(.row, sizes: sizes) {
          Self.pane("files", "server.lua")
          Self.pane("source", Self.source)
        }
        .variant(.hairline).active(active).id("browser")
      }
    }
  }

  @Test func scroll() {
    page.expect(screen: "scroll") {
      Col(spacing: .md) {
        Scroll {
          Text("build 1: start").id("l1")
          Text("build 1: compile").id("l2")
          Text("build 1: link").id("l3")
          Text("build 1: test").id("l4")
          Text("build 1: done").id("l5")
          Text("build 2: start").id("l6")
        }
        .stick(.end).bar(.auto).frame(maxHeight: .lines(14)).id("log")
        Scroll {
          for (key, word) in zip(
            1...,
            ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine"])
          {
            Text("change \(word)").id("c\(key)")
          }
        }
        .variant(.fade).noun("change").frame(maxHeight: .lines(8)).id("notes")
        Scroll(spacing: .sm) {
          Text("Ada: the build is green").id("m1")
          Text("Grace: deploying now").id("m2")
          Text("Ada: thanks").id("m3")
          Text("Grace: done").id("m4")
        }
        .stick(.end).noun("message", plural: "messages")
        .frame(maxHeight: .lines(20)).id("chat")
        Scroll {
          for (key, word) in zip(
            "abcdef", ["one", "two", "three", "four", "five", "six"])
          {
            Text("line \(word)").id(String(key))
          }
        }
        .variant(.bar).bar(.always).noun("line").frame(maxHeight: .lines(4))
        .id("always-bar")
        Scroll {
          Text("opens at its start").id("a")
          Text("line two").id("b")
          Text("line three").id("c")
          Text("line four").id("d")
        }
        .stick(.end).pinned(false).frame(maxHeight: .lines(4)).id("unpinned")
        for (key, gap) in [("none", Spacing.none), ("xs", .xs), ("md", .md), ("lg", .lg)]
        {
          Scroll(spacing: gap) {
            Text("gap \(key)").id("a")
            Text("second").id("b")
            Text("third").id("c")
          }
          .frame(maxHeight: .lines(3)).id("gap-\(key)")
        }
      }
      .id("scrolls")
    }
  }

  @Test func `scroll stick`() {
    #expect(page.states(of: "scroll stick").count == 2)
    let words = ["start", "compile", "link", "test", "done", "deploy: start"]
    for (state, count) in [(0, 5), (1, 6)] {
      page.expect(screen: "scroll stick", state: state) {
        Scroll {
          for (index, line) in words.prefix(count).enumerated() {
            Text(index == 5 ? line : "build: \(line)").id("l\(index + 1)")
          }
        }
        .stick(.end).frame(maxHeight: .lines(4)).id("log")
      }
    }
  }

  @Test func empty() {
    page.expect(screen: "empty") {
      Col(spacing: .md) {
        Empty(
          "No releases yet", icon: .inbox, text: "Push to main or run make ship."
        ) {
          Button("New release", icon: .rocket).variant(.primary)
            .gestures(click: "deploy").id("new")
        }
        .variant(.center).id("deploys")
        Empty(icon: .search, text: "Nothing matches “acme”") {
          Button("Clear").variant(.quiet).controlSize(.sm).keyboardShortcut(["esc"])
            .gestures(click: "clear").id("clear")
        }
        .variant(.inline).framed().id("issues")
        Empty(
          [TextSpan("Offline", .strong)], icon: .warn, text: "Could not reach acme-api"
        ) {
          Button("Retry", icon: .repeat).variant(.default).controlSize(.sm)
            .gestures(click: "retry").id("retry")
        }
        .variant(.inline).tone(.error).id("offline")
        Empty(
          "Nothing indexed", icon: IconName(rawValue: ""), text: "Run the indexer first."
        )
        .tone(.warning).id("indexing")
      }
      .id("empties")
    }
  }

  @Test func `empty drop`() {
    for (state, text, over) in [
      (0, "Drop a .toml file here, or", false), (1, "Let go to import", true),
    ] {
      page.expect(screen: "empty drop", state: state) {
        Empty("No config yet", icon: .filePlus, text: text) {
          Button("Create").variant(.primary).keyboardShortcut(["n"])
            .gestures(click: "create").id("create")
        }
        .variant(.drop).over(over).id("env")
      }
    }
  }

  @Test func `blank pane`() {
    page.expect(screen: "blank pane") {
      Empty(
        "Could not load releases", icon: .warn,
        text: "The API said 503 Service Unavailable"
      ) {
        Button("Try again").variant(.primary).gestures(click: "retry").id("retry")
        Button("Open logs").variant(.quiet).gestures(click: "logs").id("logs")
      }
      .variant(.center).tone(.error).grow().id("pane")
    }
  }

  @Test func rule() {
    page.expect(screen: "rule") {
      Col(spacing: .sm) {
        Text("today").id("today")
        Rule().id("bare")
        Rule("Yesterday").id("yesterday")
        Rule([TextSpan("Yesterday", .strong), TextSpan("  12 files", .muted)])
          .id("counted")
        Rule("Save point 3", icon: .history, time: "14:02").id("checkpoint")
        Rule("History trimmed · 96k → 22k", icon: .warn).tone(.warning).id("compacted")
        Rule("Checkpoint 4", time: "14:10") {
          Button("Open").variant(.quiet).controlSize(.sm).gestures(click: "open:4")
        }
        .id("line-end")
        Rule("Ben joined the session", icon: .user, time: "14:01").variant(.note)
          .id("joined")
        Rule("Save point 3", icon: .history, time: "14:02") {
          Button("Restore").variant(.quiet).controlSize(.sm).gestures(click: "restore:3")
        }
        .variant(.note).id("note-restore")
        Rule("Save point 3", icon: .history, time: "14:02").variant(.pin).id("pin")
        Rule("Joined", icon: .user, time: "14:05") {
          Button("Restore", icon: .undo).variant(.quiet).controlSize(.sm)
            .gestures(click: "restore:4")
        }
        .variant(.pin).tone(.success).id("pin-restore")
      }
      .id("rules")
    }
  }

  @Test func spacer() {
    let sizes: [(String, Spacing?)] = [
      ("none", Spacing.none), ("xs", .xs), ("sm", .sm), ("md", .md), ("lg", .lg),
      ("default", nil),
    ]
    page.expect(screen: "spacer") {
      Row(alignment: .start, spacing: .lg) {
        for (key, size) in sizes {
          Col(spacing: .none) {
            Text(key).id("a")
            Spacer(size).id("space")
            Text(key).id("b")
          }
          .id(key)
        }
      }
      .id("sizes")
    }
  }

  @Test func `an empty list of minimums sends no min`() {
    let split = Split<String>(.row) {}
    #expect(Self.min(of: split.minimums([])) == nil)
    #expect(Self.min(of: split.minimums([.characters(8)]).minimums([])) == nil)
    #expect(Self.min(of: split.minimums([.characters(8)])) == ["8ch"])
  }

  @Test func `each handler gives its action for its event`() {
    let rendering = Self.handlerPage().render()

    for node in ["main.section", "main.card"] {
      let folded = ToggleEvent(surface: "s1", id: node, collapsed: true)
      let unfolded = ToggleEvent(surface: "s1", id: node, collapsed: false)
      let bare = ToggleEvent(surface: "s1", id: node)
      #expect(rendering.action(for: Self.toggle(on: node, folded)) == "folded")
      #expect(rendering.action(for: Self.toggle(on: node, unfolded)) == "unfolded")
      #expect(rendering.action(for: Self.toggle(on: node, bare)) == nil)
    }
    #expect(rendering.action(for: Self.change([0.3, 0.7])) == "0.3,0.7")
    #expect(rendering.action(for: Self.change([1, 0])) == "1.0,0.0")
    #expect(rendering.action(for: Self.change([]))?.isEmpty == true)
    #expect(rendering.action(for: Self.change([0.3, "x"])) == nil)
    #expect(rendering.action(for: Self.change(0.5)) == nil)
    #expect(rendering.action(for: Self.change(nil)) == nil)
  }
}
