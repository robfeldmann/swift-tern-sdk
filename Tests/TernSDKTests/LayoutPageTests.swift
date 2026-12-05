import TernSDK
import TernWire
import Testing

extension KindCoverage {
  /// The layout page's kinds: each written kind's sample, and the kinds not written yet.
  static var layout: PageKinds {
    PageKinds(
      unwritten: ["empty", "rule", "scroll", "section", "spacer", "split"]
    ) {
      Col {}
      Row {}
      Card("Deploy") {}
    }
  }
}

/// The reference's layout page, rebuilt with the SDK's builders, against the recording of
/// the page as Tern's TypeScript SDK sent it.
@Suite(.timeLimit(.minutes(1)))
struct LayoutPageTests {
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
        Card("Services", icon: "server", meta: "18 · 3 slow") {
          Text("queue, mailer, cache and 15 more").id("list")
        } end: {
          Row(spacing: .sm) {
            Button("Refresh", icon: "repeat", action: "refresh")
              .keyboardShortcut("r").gestures(click: "refresh").id("refresh")
            Button("More").variant(.quiet).controlSize(.sm).id("more")
          }
        }
        .id("services")
        Card(
          [Span("Notes", .strong), Span("  draft", .muted)],
          meta: [
            Span("updated 5 min ago", .muted)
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

  /// One node of a screen whose `scroll` has no type yet, by its id, in the state of the
  /// screen's second frame, which adds it.
  @Test func `a line the second frame of scroll stick adds`() {
    #expect(page.states(of: "scroll stick").count == 2)
    page.expect(node: "main.scroll-stick.log.l6", state: 1) {
      Text("deploy: start").id("l6")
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
          Card(Spans(title)) { Text(body).id("body") }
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
          Card(Spans(name)) { Text("Body").id("body") }
            .tone(tone).status(status).basis(.fraction(0.48)).grow().id(name)
        }
      }
      .wrap().id("tones")
    }
  }

  /// The `card fold` screen: `preview`, which `Card` has no modifier for, is given by
  /// `prop(_:_:)`.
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
        .prop("preview", ["lines": 2]).id("preview-lines")
        Card("Collapsed, preview auto") {
          Text("line one").id("l1")
          Text("line two").id("l2")
          Text("line three").id("l3")
        }
        .collapsible().collapsed().prop("preview", "auto").id("preview-auto")
      }
      .id("folds")
    }
  }
}
