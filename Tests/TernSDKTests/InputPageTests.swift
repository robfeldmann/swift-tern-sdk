import TernCore
import TernSDK
import TernWire
import Testing

extension KindCoverage {
  /// The input page's kinds: each written kind's sample, and the kinds not written yet.
  static var input: PageKinds {
    PageKinds(unwritten: []) {
      Button("Deploy")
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
}

/// The reference's input page, rebuilt with the SDK's builders, against the recording of
/// the page as Tern's TypeScript SDK sent it.
@Suite(.timeLimit(.minutes(1)))
struct InputPageTests {
  /// The models menu of the `select` screens.
  static var models: [SelectOption] {
    [
      SelectOption(
        "sonnet", label: "Heron 4.5", detail: "$3 / $15", icon: "provider:anthropic",
        group: "Anthropic"),
      SelectOption(
        "opus", label: "Opus 4.1", detail: "$15 / $75", icon: "provider:anthropic",
        group: "Anthropic"),
      SelectOption("haiku", label: "Haiku 4.5", detail: "$1 / $5", group: "Anthropic"),
      SelectOption("legacy", label: "Sonnet 3", detail: "retired", group: "Anthropic")
        .disabled(),
      "auto",
    ]
  }

  /// The matches of the searching `select`.
  static var matches: [SelectOption] {
    [
      SelectOption(
        "sonnet", label: "Heron 4.5", detail: "200k", icon: "provider:anthropic",
        group: "Anthropic"),
      SelectOption(
        "sonnet4", label: "Sonnet 4", detail: "200k", icon: "provider:anthropic",
        group: "Anthropic"),
      SelectOption(
        "sonar", label: "Sonar Pro", detail: "200k", icon: "provider:perplexity",
        group: "Perplexity"),
    ]
  }

  /// The buttons of the dock's composer.
  static var composerButtons: [EditorButton] {
    [
      EditorButton("attach", icon: "plus").help("Attach file"),
      EditorButton("copy", icon: "copy").variant(.quiet).help("Copy draft"),
      EditorButton("stop", icon: "x").variant(.danger).help("Stop")
        .disabled(reason: "Nothing running"),
      EditorButton("run", text: "Run").variant(.primary).busy(),
      EditorButton("send", text: "Send").variant(.primary).keyboardShortcut(["enter"])
        .help("Send"),
    ]
  }

  /// The recording, replayed.
  let page: RecordedPage

  init() throws {
    page = try RecordedPage("input")
  }

  // MARK: editor

  @Test func editor() {
    page.expect(screen: "editor") {
      Col(spacing: .md) {
        Editor("Post the changelog after @review")
          .cursor(32).anchor(25).ghost(" and tag it")
          .decor([EditorDecor(from: 25, to: 32, .accent)])
          .prompt(TextSpan("› ", .muted)).maxLines(6).sendable()
          .help("Draft note").role("demo.draft").tone(.accent).grow()
          .gestures(click: "focus-draft").id("draft")
        Editor()
          .accessibilityLabel("Reply")
          .placeholder(TextSpan("Write a reply, Enter to send", .em))
          .variant(.field)
          .buttons([
            EditorButton("attach", icon: "plus").help("Attach file"),
            EditorButton("send", text: "Send").variant(.primary)
              .keyboardShortcut(["enter"]).help("Send"),
          ])
          .id("empty")
        Editor("local total = 42\nprint(total)\n")
          .language("lua").highlight(false).cursor(6)
          .decor([EditorDecor(from: 6, to: 11, .accent, effect: .pulse)])
          .gutter(["1 │ ", "2 │ ", "3 │ "]).virtualText(["  : integer", "", ""])
          .nowrap().maxLines(2).topline(1).followCursor(false).id("code")
        Editor("Ship the notes to the teamm.")
          .language("markdown").highlight(true)
          .decor([EditorDecor(from: 22, to: 27, .typo)]).id("spell")
        Editor("pnpm test")
          .accessibilityLabel("Shell input").prompt(TextSpan("$ ", .muted))
          .cursor(9).typeahead().id("shell")
        Editor("git status").mode("INSERT").cursor(3).variant(.well).id("vim")
        Editor("git status").mode("NORMAL").cursor(0).id("vim-normal")
        Editor("Two files changed, one test added.")
          .accessibilityLabel("Generated summary").readonly()
          .frame(minWidth: .characters(30), maxHeight: .lines(6)).id("summary")
        Editor("Old draft").hidden().tone(.warning).id("stale")
      }
      .id("editors")
    }
  }

  @Test func `editor dock`() {
    page.expect(dock: "editor") {
      Editor("Summarize the failing test")
        .accessibilityLabel("Message").variant(.field).cursor(26)
        .prompt(TextSpan("› ", .muted)).buttons(Self.composerButtons).id("composer")
    }
  }

  @Test func `editor typing`() {
    page.expect(screen: "editor typing", state: 0) {
      Editor("Post the changelog").accessibilityLabel("Draft").cursor(18).id("typing")
    }
    page.expect(screen: "editor typing", state: 1) {
      Editor("Post the changelog after @review")
        .accessibilityLabel("Draft").cursor(32).ghost(" and tag it").id("typing")
    }
    page.expect(screen: "editor typing", state: 2) {
      Editor("Post the changelog after @review.")
        .accessibilityLabel("Draft").cursor(33).id("typing")
    }
  }

  // MARK: input

  @Test func input() {
    page.expect(screen: "input") {
      Col(spacing: .md) {
        Input().accessibilityLabel("Filter logs").placeholder("Filter")
          .prompt(TextSpan("/", .muted)).id("filter")
        Input("worker logs").cursor(6).anchor(0).placeholder("Filter")
          .prompt(TextSpan("/", .muted)).decor([EditorDecor(from: 0, to: 6, .mark)])
          .id("query")
        Input("make test-all").help("Command").tone(.info).grow().language("bash")
          .cursor(13).id("command")
        Input("release/2.3").variant(.well).placeholder("Branch").ghost(".1")
          .id("branch")
        Input("v1.4.2").readonly().stepper().id("version")
        Input("search").mode("NORMAL").cursor(0).id("vim-line")
        Input("hel")  // codespell:ignore hel
          .placeholder("Message").cursor(3).typeahead().sendable().id("chat")
      }
      .id("fields")
    }
  }

  @Test func `input addons`() {
    page.expect(screen: "input addons") {
      Col(spacing: .md) {
        Input("alice").variant(.field).accessibilityLabel("Search rows")
          .placeholder("Search rows").icon("search").keyboardShortcut("cmd", "f")
          .clear().cursor(5).id("find")
        Input("4096").stepper().unit("bytes").id("size")
        Input("deploy.acme").mono().icon("link").prefix("https://").suffix(".com")
          .buttons([EditorButton("open", text: "Open", icon: "open").variant(.default)])
          .id("url")
        Input("sk-live-4f9a2c").accessibilityLabel("API key").secret().reveal(false)
          .buttons([EditorButton("copy", icon: "copy").help("Copy key")]).id("token")
        Input("sk-live-4f9a2c").secret().reveal(true).mono().id("revealed")
        Input("Summarize the logs").placeholder("Ask a question…").cursor(18)
          .buttons([
            EditorButton("send", text: "Send").variant(.primary)
              .keyboardShortcut(["enter"]).help("Send"),
            EditorButton("clear", icon: "x").variant(.quiet).help("Clear"),
            EditorButton("stop", text: "Stop").variant(.danger)
              .keyboardShortcut(["esc"]).help("Stop run"),
            EditorButton("save", text: "Save").disabled(reason: "Nothing to save"),
            EditorButton("mode=fast", text: "Fast"),
            EditorButton("run", text: "Run").variant(.primary).busy(),
            EditorButton("delete", icon: "trash").disabled().help("Delete"),
          ])
          .id("ask")
        Input().icon("search").placeholder("Search").keyboardShortcut("esc")
          .id("search-esc")
      }
      .id("addons")
    }
  }

  @Test func `input typing`() {
    for (state, text) in [(0, "al"), (1, "alice"), (2, "")] {
      page.expect(screen: "input typing", state: state) {
        Input(text).icon("search").clear().placeholder("Search rows")
          .cursor(text.count).id("find")
      }
    }
  }

  // MARK: otp

  @Test func otp() {
    page.expect(screen: "otp") {
      Col(spacing: .md) {
        Text("Enter the code we sent to •••• 17").id("lede")
        Otp("481", length: 6).help("Sign-in code")
          .accessibilityLabel("Verification code").group(3).cursor(3)
          .hint("Code sent to •••• 17").tone(.accent).id("cells")
        Otp("48", length: 6).variant(.joined).group(3).cursor(2)
          .hint("Resend in 0:24").id("joined")
        Otp("4819", length: 4).variant(.underline).group(0).withoutCursor()
          .id("underline")
        Otp("", length: 8).group(4).cursor(0).id("long")
        Otp("48").mask(.dot).id("masked")
        Otp("48").mask(.character("*")).id("masked-star")
        Otp("481927").state(.error).hint("Incorrect code. Request a new one.")
          .id("wrong")
        Otp("4819", length: 4).variant(.underline).group(0).state(.success)
          .hint("Verified").id("right")
        Otp("").disabled().id("off")
        Otp("").disabled(reason: "Sign in first").id("locked")
      }
      .id("codes")
    }
  }

  @Test func `otp entry`() {
    page.expect(screen: "otp entry", state: 0) {
      Otp("4819", length: 6).group(3).cursor(4).hint("Resend in 0:24").id("entry")
    }
    page.expect(screen: "otp entry", state: 1) {
      Otp("481927", length: 6).group(3).state(.error)
        .hint("Incorrect code. Request a new one.").id("entry")
    }
    page.expect(screen: "otp entry", state: 2) {
      Otp("481927", length: 6).group(3).state(.success).hint("Verified").id("entry")
    }
  }

  // MARK: select

  @Test func select() {
    page.expect(screen: "select") {
      Col(spacing: .md) {
        Select(Self.models, selection: "sonnet").help("Model").tone(.accent)
          .label("Model").variant(.field).controlSize(.md).open(false)
          .active("sonnet").id("model")
        Select(["us-east-1", "eu-west-1", "ap-south-1"]).controlSize(.sm)
          .placeholder("Select a zone…").id("region")
        Select(["haiku", "sonnet"], selection: "haiku")
          .disabled(reason: "Set by your plan").id("locked")
      }
      .id("pickers")
    }
  }

  @Test func `select menu`() {
    page.expect(screen: "select menu", state: 0) {
      Col(spacing: .md) {
        Select(Self.models, selection: "sonnet").label("Model").open(true)
          .active("opus").id("open-model")
        Select(Self.models, selection: "sonnet").variant(.quiet).label("Model")
          .open(true).active("haiku").id("quiet-model")
      }
      .id("open-pickers")
    }
    page.expect(screen: "select menu", state: 1) {
      Col(spacing: .md) {
        Select(Self.models, selection: "opus").label("Model").open(false)
          .active("opus").id("open-model")
        Select(Self.models, selection: "opus").variant(.quiet).label("Model")
          .open(false).id("quiet-model")
      }
      .id("open-pickers")
    }
  }

  @Test func `select search`() {
    page.expect(screen: "select search") {
      Col(spacing: .md) {
        Select(Self.matches, selection: "sonnet").accessibilityLabel("Model search")
          .search().query("son").cursor(3).total(24).open(true).active("sonnet")
          .placeholder("Filter models…").id("search-model")
        Select(["acme-api", "acme-web", "acme-docs"]).variant(.quiet).search()
          .label("Repo").query("").cursor(0).placeholder("Find a project…")
          .open(true).id("search-repo")
        Select([]).search().query("gpt-9").total(24).open(true)
          .emptyText("Nothing found").id("search-none")
      }
      .id("searches")
    }
  }

  @Test func `select states`() {
    let long = "feature/very-long-branch-name-for-the-release-train"
    page.expect(screen: "select states") {
      Col(spacing: .md) {
        Select([SelectOption(long), "main"], selection: long).label("Branch")
          .controlSize(.sm).id("branch")
        Select(["low", "high"], selection: "high").variant(.quiet).label("Effort")
          .controlSize(.sm).disabled(reason: "Locked by the plan").id("quiet-off")
        Select(
          [
            SelectOption("main", label: "main", icon: "branch"),
            SelectOption("dev", label: "dev", icon: "branch"),
          ], selection: "main"
        )
        .variant(.quiet).controlSize(.sm).id("branch-pick")
        Select([]).variant(.quiet).placeholder("Pick a host").id("run-where")
      }
      .id("states")
    }
  }

  // MARK: calendar and date

  @Test func `a day picker's bounds are days in either order`() {
    let calendar = CalendarView<Never>().earliest("2026-10-06").latest("2026-10-27")
    let reversed = CalendarView<Never>().latest("2026-10-27").earliest("2026-10-06")
    let date = DateView<Never>().latest("2026-10-27").earliest("2026-10-06")
    for element in [calendar, reversed] {
      let props = Page(main: element).render().regions.main?.props
      #expect(props?["min"] == "2026-10-06")
      #expect(props?["max"] == "2026-10-27")
    }
    let props = Page(main: date).render().regions.main?.props
    #expect(props?["min"] == "2026-10-06")
    #expect(props?["max"] == "2026-10-27")
  }

  /// Marked deprecated so that it may call the day pickers' deprecated `frame` under
  /// warnings as errors: a deprecated declaration's body warns of no deprecated call.
  @available(*, deprecated)
  @Test func `a size bound on a day picker is never written as min or max`() {
    let size = Extent.characters(30)
    let wide = Extent.characters(80)
    let calendar = CalendarView<Never>().earliest("2026-10-06")
      .frame(minWidth: size, maxWidth: wide)
    let reversed = CalendarView<Never>().frame(minWidth: size, maxWidth: wide)
      .earliest("2026-10-06")
    let date = DateView<Never>().latest("2026-10-27")
      .frame(minHeight: .lines(2), maxWidth: wide)
    let reversedDate = DateView<Never>().frame(minHeight: .lines(2), maxWidth: wide)
      .latest("2026-10-27")
    for element in [calendar, reversed] {
      let props = Page(main: element).render().regions.main?.props
      #expect(props?["min"] == "2026-10-06")
      #expect(props?["max"] == nil)
    }
    for element in [date, reversedDate] {
      let props = Page(main: element).render().regions.main?.props
      #expect(props?["min"] == nil)
      #expect(props?["max"] == "2026-10-27")
    }
  }

  @Test func calendar() {
    page.expect(screen: "calendar", state: 0) {
      Row(spacing: .lg) {
        CalendarView(.range("2026-10-12", "2026-10-16")).range().month("2026-10")
          .today("2026-10-30").id("trip")
        CalendarView(.day("2026-10-21")).earliest("2026-10-06").latest("2026-10-27")
          .weekStart(.sun)
          .marks(["2026-10-08", CalendarMark("2026-10-14", tone: .warning)])
          .note("Builds run Mon–Wed · 3 queued").cursor("2026-10-21").id("deploy")
      }
      .id("trips")
    }
    page.expect(screen: "calendar", state: 1) {
      Row(spacing: .lg) {
        CalendarView(.range("2026-11-02", "2026-11-06")).range().month("2026-11")
          .today("2026-10-30").id("trip")
        CalendarView(.day("2026-10-22")).earliest("2026-10-06").latest("2026-10-27")
          .weekStart(.sun)
          .marks(["2026-10-08", CalendarMark("2026-10-14", tone: .warning)])
          .note("Builds run Mon–Wed · 3 queued").id("deploy")
      }
      .id("trips")
    }
  }

  @Test func `calendar week`() {
    page.expect(screen: "calendar week") {
      Col(spacing: .md) {
        CalendarView(.range("2026-10-12", nil)).range().month("2026-10")
          .today("2026-10-12")
          .marks([CalendarMark("2026-10-19", tone: .success)]).id("waiting")
        CalendarView(.range("2026-10-24", "2026-10-30")).variant(.week).range()
          .preset("7d")
          .presets([
            CalendarPreset("today", label: "Today"),
            CalendarPreset("yesterday", label: "Yesterday"),
            CalendarPreset("7d", label: "Past week"),
            CalendarPreset("30d", label: "Past month"),
            CalendarPreset("custom", label: "Custom…"),
          ])
          .note("7 days · 1,052 runs").id("window")
        CalendarView(.day("2026-10-27")).variant(.week).today("2026-10-30")
          .presets([]).id("day-strip")
      }
      .id("calendars")
    }
  }

  @Test func date() {
    page.expect(screen: "date") {
      Col(spacing: .md) {
        DateView(.day("2026-10-30")).today("2026-10-12").id("due")
        DateView().placeholder("Start day").earliest("2026-10-06").weekStart(.sun)
          .cursor("2026-10-07").id("start")
        DateView(.range("2026-10-19", "2026-10-30")).range().id("sprint")
        DateView().range().placeholder("Choose days").id("pick")
      }
      .id("dates")
    }
  }

  @Test func `date open`() {
    let marks = ["2026-10-08", CalendarMark("2026-10-14", tone: .info)]
    page.expect(screen: "date open", state: 0) {
      Col(spacing: .md) {
        DateView(.day("2026-10-30")).open(true).month("2026-10").latest("2026-10-31")
          .marks(marks).note("Due on Friday").id("open-due")
        DateView(.range("2026-10-19", nil)).range().open(true).month("2026-10")
          .earliest("2026-10-06").latest("2026-10-27").weekStart(.mon).id("open-range")
      }
      .id("open-dates")
    }
    page.expect(screen: "date open", state: 1) {
      Col(spacing: .md) {
        DateView(.day("2026-10-30")).open(false).month("2026-10").latest("2026-10-31")
          .marks(marks).note("Due on Friday").id("open-due")
        DateView(.range("2026-10-19", "2026-10-27")).range().open(false)
          .month("2026-10").earliest("2026-10-06").latest("2026-10-27")
          .weekStart(.mon).id("open-range")
      }
      .id("open-dates")
    }
  }

  // MARK: slider

  @Test func slider() {
    page.expect(screen: "slider") {
      Col(spacing: .sm) {
        Slider("Opacity", value: 72, in: 0...100, step: 1).accessibilityLabel("Opacity")
          .unit("%").ticks(.hidden).id("opacity")
        Slider("Font size", value: 13, in: 9...24, step: 1).unit("px")
          .format(.number).id("font")
        Slider("Row spacing", value: 1.45, in: 1...2, step: 0.05).ticks(.divisions(4))
          .id("line")
        Slider("Steps", value: 0.5, in: 0...1, step: 0.25)
          .ticks(.at([0, 0.25, 0.5, 0.75, 1])).id("steps")
        Slider("Ticks", value: 3, in: 0...10, step: 1).ticks(.everyStep).id("ticked")
        Slider("Volume", value: 40).disabled(reason: "Muted by your admin").id("volume")
        Slider("Locked", value: 20).disabled().id("locked")
        Slider("Top P", value: 0.9, in: 0...1, step: 0.01).format(.percent).id("top-p")
        Slider("Latency", values: 200...1_200, in: 0...2_000, step: 50)
          .format(.duration).id("latency")
      }
      .id("sliders")
    }
  }

  @Test func `slider accent`() {
    page.expect(screen: "slider accent") {
      Col(spacing: .md) {
        Slider("Temperature", value: 0.6, in: 0...1, step: 0.1).variant(.accent)
          .tone(.accent).ticks(.everyStep).id("temperature")
        Slider("Budget", value: 0.9, in: 0...1, step: 0.01).variant(.accent)
          .format(.percent).ticks(.at([0, 0.5, 1])).id("budget")
        Slider("Window", values: 200...1_200, in: 0...2_000, step: 50).variant(.accent)
          .format(.duration).ticks(.divisions(4)).id("window")
        Slider("Fixed", value: 0.3, in: 0...1, step: 0.1).variant(.accent)
          .ticks(.hidden).disabled(reason: "Set by the model").id("fixed")
      }
      .id("accents")
    }
  }

  @Test func `slider drag`() {
    for (state, value) in [(0, 0.6), (1, 0.7), (2, 0.8)] {
      page.expect(screen: "slider drag", state: state) {
        Slider("Temperature", value: value, in: 0...1, step: 0.1).variant(.accent)
          .ticks(.everyStep).id("temperature")
      }
    }
  }

  // MARK: switch

  @Test func `switch`() {
    page.expect(screen: "switch") {
      Col(spacing: .sm) {
        Switch("Wrap text", isOn: true).help("Applies to every pane")
          .hint("Fold lines to fit the pane").id("wrap")
        Switch("Clock on lines", isOn: false).id("timestamps")
        Switch("Sync preferences", isOn: true).disabled(reason: "Managed by your team")
          .id("sync")
        Switch("Offline mode", isOn: false).disabled().id("offline")
        Switch("Auto-scroll", isOn: true).variant(.compact).id("follow")
        Switch("Show dotfiles", isOn: false).variant(.compact).id("hidden-files")
        Switch("Group by owner", isOn: true).variant(.compact).disabled(reason: "Locked")
          .id("grouped")
        Switch("Telemetry", isOn: false).variant(.segment).id("telemetry")
        Switch("Theme", isOn: true).variant(.segment).labels(off: "Light", on: "Dark")
          .tone(.accent).id("theme")
        Switch("Mode", isOn: false).variant(.segment).labels(off: "dry", on: "live")
          .disabled().id("mode")
      }
      .id("toggles")
    }
  }

  @Test func `switch flip`() {
    for (state, isOn) in [(0, false), (1, true)] {
      page.expect(screen: "switch flip", state: state) {
        Switch("Wrap text", isOn: isOn).hint("Fold lines to fit the pane").id("wrap")
      }
    }
  }

  // MARK: button and buttons

  @Test func button() {
    page.expect(screen: "button") {
      Col(spacing: .md) {
        Row(spacing: .sm) {
          Button("Deploy", action: "deploy").variant(.primary)
            .keyboardShortcut("cmd", "enter").gestures(click: "deploy").id("deploy")
          Button("Refresh", icon: "repeat", action: "refresh").keyboardShortcut(["r"])
            .gestures(click: "refresh").id("refresh")
          Button("Follow", action: "follow").variant(.quiet).pressed()
            .gestures(click: "follow").id("follow")
          Button("Delete", action: "delete").variant(.danger).help("Delete this deploy")
            .gestures(click: "delete").id("delete")
          Button("Cancel").variant(.default).disabled().id("cancel")
        }
        .id("md-row")
        Row(spacing: .sm) {
          Button("Approve", action: "approve").controlSize(.sm)
            .gestures(click: "approve").id("approve")
          Button("Retry", icon: "repeat").controlSize(.sm).id("retry")
          Button("Saving").controlSize(.sm).busy().id("saving")
          Button("Publish").controlSize(.sm).disabled(reason: "Log in to publish")
            .id("publish")
          Button(icon: "more", action: "more").controlSize(.sm).help("Other choices")
            .accessibilityLabel("Other choices")
            .gestures(click: "more", menu: ["copy", "open"]).id("more")
          Button("Filter").variant(.quiet).controlSize(.sm).pressed().tone(.accent)
            .id("filter")
        }
        .id("sm-row")
        Row(spacing: .sm) {
          Button("Deploying", icon: "rocket").variant(.primary).busy().id("busy-md")
          Button("Rerun", icon: "repeat", action: "rerun")
            .gestures(click: "rerun", doubleClick: "rerun-all").id("rerun")
        }
        .id("busy-row")
      }
      .id("buttons")
    }
  }

  @Test func `button busy`() {
    page.expect(screen: "button busy", state: 0) {
      Button("Save").variant(.primary).controlSize(.sm).id("save")
    }
    page.expect(screen: "button busy", state: 1) {
      Button("Save").variant(.primary).controlSize(.sm).busy().id("save")
    }
    page.expect(screen: "button busy", state: 2) {
      Button("Save").variant(.primary).controlSize(.sm).disabled(reason: "Already saved")
        .id("save")
    }
  }

  @Test func buttons() {
    page.expect(screen: "buttons") {
      Col(spacing: .md) {
        Row(spacing: .lg) {
          Buttons(label: "History") {
            Button("Undo", icon: "undo", action: "undo").gestures(click: "undo").id(
              "undo")
            Button("Redo", icon: "redo", action: "redo").gestures(click: "redo").id(
              "redo")
          }.variant(.joined)
            .id("history")
          Buttons(label: "Dates") {
            Button(icon: "arrow-left").help("Previous").id("prev")
            Button("Today").id("today")
            Button(icon: "arrow-right").help("Next").id("next")
          }.variant(.joined)
            .id("nav")
          Buttons {
            Button("Keep").id("keep")
            Button("Discard").variant(.danger).id("discard")
            Button("Commit").disabled().id("commit-off")
            Button("Saving").busy().id("commit-busy")
          }.variant(.joined).controlSize(.sm)
            .id("commit")
        }
        .id("joined-row")
        Row(spacing: .lg) {
          Buttons {
            Button("Deploy", icon: "rocket", action: "deploy").variant(.primary)
              .gestures(click: "deploy").id("deploy-go")
            Button(icon: "chev", action: "deploy-menu").variant(.primary)
              .help("Release options").gestures(click: "deploy-menu").id("deploy-menu")
          }.variant(.split)
            .id("deploy")
          Buttons {
            Button("Run", icon: "run").id("run-go")
            Button(icon: "chev").help("Run options").id("run-menu")
          }.variant(.split).controlSize(.sm)
            .id("run")
        }
        .id("split-row")
        Row(spacing: .lg) {
          Buttons(label: "View") {
            Button(icon: "search").help("Find").id("find")
            Button(icon: "eye").pressed().help("Preview").id("preview")
            Button(icon: "more").help("More").disabled(reason: "Nothing selected")
              .id("more")
            Button(icon: "trash").variant(.danger).help("Delete").id("trash")
          }.variant(.toolbar)
            .id("tools")
          Buttons(label: "Format") {
            Button("Bold", icon: "bold").pressed().id("bold")
            Button("Italic", icon: "italic").id("italic")
            Button("Mono", icon: "code").id("mono")
          }.controlSize(.sm)
            .id("format")
        }
        .id("tool-row")
      }
      .id("groups")
    }
  }

  // MARK: field

  @Test func field() {
    page.expect(screen: "field") {
      Col(spacing: .lg) {
        Field("App name") { Input("api-gateway").id("name") }
          .tone(.accent).hint("Lowercase letters, numbers and hyphens").required()
          .id("name-field")
        Field("Port", variant: .stacked) { Input("70000").id("port") }
          .error("Enter a valid port number").id("port-field")
        Field("Region") {
          Select(["eu-west-1", "us-east-1"], selection: "eu-west-1").id("region")
        }
        .warning("eu-west-1 is nearly at capacity").id("region-field")
        Field("Token") { Input().secret().placeholder("Required").id("token") }
          .error().id("token-field")
        Field("Sync") { Switch("Sync now", isOn: true).id("sync") }
          .warning().id("sync-field")
        Field(Spans(TextSpan("API", .strong), " key")) {
          Input("sk-live-4f9a2c").secret().id("api")
        }
        .hint(Spans("Stored in ", TextSpan("~/.config/acme", .path))).id("api-field")
      }
      .id("forms")
    }
  }

  @Test func `field row`() {
    page.expect(screen: "field row") {
      Col(spacing: .none) {
        Field("Auto-update", variant: .row) {
          Select(["never", "daily", "weekly"], selection: "daily").id("update")
        }
        .hint("Check daily, install on restart").id("auto-update")
        Field("Retries", variant: .row) { Input("3").stepper().id("retries") }
          .id("retries")
        Field("Endpoint", variant: .row) {
          Input("https://ci.example.com").id("endpoint")
        }
        .warning("Slow to respond, retrying").id("endpoint")
        Field("Open at login", variant: .row) { Switch(isOn: true).id("login") }
          .hint("Start acme-api when you sign in").id("login")
        Field("Telemetry", variant: .row) { Switch(isOn: false).id("telemetry") }
          .error("Turned off by your admin").id("telemetry")
      }
      .id("settings")
    }
  }

  @Test func `field grid`() {
    page.expect(screen: "field grid") {
      Col(spacing: .md) {
        Field("Name", variant: .grid) { Input("users").id("name") }
          .labelWidth(.characters(14)).id("name-grid")
        Field("Region", variant: .grid) {
          Select(["eu-west-1"], selection: "eu-west-1").id("region")
        }
        .labelWidth(.characters(14)).warning("Almost at its limit").id("region-grid")
        Field("Replicas", variant: .grid) { Input("3").id("replicas") }
          .labelWidth(.fraction(0.3)).error("This region allows at most 2 replicas")
          .id("replicas-grid")
        Field("Public", variant: .grid) { Switch(isOn: false).id("public") }
          .labelWidth(.characters(14)).hint("Visible to anyone with the URL")
          .id("public-grid")
        Field(variant: .grid) { Switch("Back up daily", isOn: true).id("backup") }
          .labelWidth(.characters(14)).id("backup-grid")
      }
      .id("dialog")
    }
  }

  @Test func `field validate`() {
    page.expect(screen: "field validate", state: 0) {
      Field("Port") { Input("70000").id("port") }
        .error("Enter a valid port number").id("port-field")
    }
    page.expect(screen: "field validate", state: 1) {
      Field("Port") { Input("8080").id("port") }.id("port-field")
    }
    page.expect(screen: "field validate", state: 2) {
      Field("Port") { Input("").id("port") }.error().id("port-field")
    }
  }
}

/// What the handlers of the input page's kinds answer.
private enum Reply: Equatable {
  case cell(Int)
  case cleared
  case day(CalendarValue)
  case decremented
  case edited(from: Int, to: Int, text: String, cursor: Int)
  case flipped(Bool)
  case focused
  case incremented
  case month(String)
  case moved(Double)
  case opened(Bool)
  case picked(String)
  case preset(String)
  case sent(String)
  case spanned(ClosedRange<Double>)
  case tapped
  case undone
}

/// Each handler of the input page's kinds gives its action for the event the reference
/// says the terminal sends, and none for one it does not read.
@Suite(.timeLimit(.minutes(1)))
struct InputHandlerTests {
  /// A `toggle` event with no field set.
  private static let bare = ToggleEvent(surface: "s", id: "main")

  /// The action `element`'s handler gives for `event` on the page's root, if any.
  private static func reply(_ element: some Element<Reply>, _ event: Event) -> Reply? {
    Page(main: element).render().action(
      for: RoutedEvent(surface: nil, node: "main", event: event))
  }

  private static func change(_ value: JSONValue?) -> Event {
    .change(ChangeEvent(surface: "s", id: "main", value: value))
  }

  private static func toggle(_ fields: ToggleEvent = bare) -> Event {
    .toggle(fields)
  }

  private static func opened(_ isOpen: Bool) -> Event {
    .toggle(ToggleEvent(surface: "s", id: "main", open: isOpen))
  }

  private static func collapsed(_ isCollapsed: Bool) -> Event {
    .toggle(ToggleEvent(surface: "s", id: "main", collapsed: isCollapsed))
  }

  private static func act(_ act: String, _ value: JSONValue? = nil) -> Event {
    .action(ActionEvent(surface: "s", id: "main", act: act, value: value))
  }

  @Test func `a switch gives its new state`() {
    let element = Switch("Wrap", isOn: false).onChange(Reply.flipped)
    #expect(Self.reply(element, Self.change(.bool(true))) == .flipped(true))
    #expect(Self.reply(element, Self.change(.bool(false))) == .flipped(false))
    #expect(Self.reply(element, Self.change(.string("true"))) == nil)
    #expect(Self.reply(element, Self.change(nil)) == nil)
    #expect(Self.reply(element, Self.opened(true)) == nil)
  }

  @Test func `a slider gives its one value, whole or not`() {
    let element = Slider("Temperature", value: 0.6, in: 0...1).onChange(Reply.moved)
    #expect(Self.reply(element, Self.change(.number(0.7))) == .moved(0.7))
    #expect(Self.reply(element, Self.change(.integer(1))) == .moved(1))
    #expect(Self.reply(element, Self.change(.array([.integer(1), .integer(2)]))) == nil)
    #expect(Self.reply(element, Self.change(.string("0.7"))) == nil)
  }

  @Test func `a range slider gives its two values, low to high`() {
    let element = Slider("Latency", values: 200...1_200, in: 0...2_000)
      .onRangeChange(Reply.spanned)
    #expect(
      Self.reply(element, Self.change(.array([.integer(200), .integer(1_200)])))
        == .spanned(200...1_200))
    #expect(
      Self.reply(element, Self.change(.array([.number(0.25), .number(0.5)])))
        == .spanned(0.25...0.5))
    #expect(
      Self.reply(element, Self.change(.array([.integer(1_200), .integer(200)]))) == nil)
    #expect(Self.reply(element, Self.change(.array([.integer(1)]))) == nil)
    #expect(
      Self.reply(element, Self.change(.array([.integer(1), .string("2")]))) == nil)
    #expect(Self.reply(element, Self.change(.number(0.5))) == nil)
  }

  @Test func `a select gives the option picked and whether its menu is open`() {
    let element = Select(["a", "b"], selection: "a")
      .onChange(Reply.picked).onToggle(Reply.opened)
    #expect(Self.reply(element, Self.change(.string("haiku"))) == .picked("haiku"))
    #expect(Self.reply(element, Self.change(.integer(3))) == nil)
    #expect(Self.reply(element, Self.opened(true)) == .opened(true))
    #expect(Self.reply(element, Self.opened(false)) == .opened(false))
    #expect(Self.reply(element, Self.collapsed(true)) == nil)
    #expect(Self.reply(element, Self.toggle()) == nil)
  }

  @Test func `an otp gives the cell a click put the caret in`() {
    let element = Otp("48").onFocus(Reply.cell)
    #expect(Self.reply(element, Self.act("focus", .integer(2))) == .cell(2))
    #expect(Self.reply(element, Self.act("focus", .string("2"))) == nil)
    #expect(Self.reply(element, Self.act("focus")) == nil)
    #expect(Self.reply(element, Self.act("click", .integer(2))) == nil)
  }

  @Test func `a text field gives its focus, edits, undo and sends`() {
    let editor = Editor("Draft")
      .onFocus(Reply.focused)
      .onEdit { Reply.edited(from: $0.from, to: $0.to, text: $0.text, cursor: $0.cursor) }
      .onUndo(Reply.undone).onSend(Reply.sent)
    let edit = EditEvent(
      surface: "s", id: "main", from: 5, to: 5, text: "!", cursor: 6, length: 5)
    #expect(Self.reply(editor, .focus(NodeEvent(surface: "s", id: "main"))) == .focused)
    #expect(
      Self.reply(editor, .edit(edit)) == .edited(from: 5, to: 5, text: "!", cursor: 6))
    #expect(Self.reply(editor, .undo(NodeEvent(surface: "s", id: "main"))) == .undone)
    #expect(
      Self.reply(editor, .send(SendEvent(surface: "s", id: "main", text: "go")))
        == .sent("go"))
    #expect(Self.reply(editor, Self.change(.string("x"))) == nil)
    let input = Input("a").onSend(Reply.sent).onUndo(Reply.undone)
    #expect(
      Self.reply(input, .send(SendEvent(surface: "s", id: "main", text: "q")))
        == .sent("q"))
    #expect(Self.reply(input, .edit(edit)) == nil)
  }

  @Test func `an input gives its clear and stepper clicks`() {
    let element = Input("4096").clear().stepper()
      .onClear(Reply.cleared).onIncrement(Reply.incremented).onDecrement(
        Reply.decremented)
    #expect(Self.reply(element, Self.act("clear")) == .cleared)
    #expect(Self.reply(element, Self.act("inc")) == .incremented)
    #expect(Self.reply(element, Self.act("dec")) == .decremented)
    #expect(Self.reply(element, Self.act("copy")) == nil)
    #expect(Self.reply(element, Self.change(.string("x"))) == nil)
  }

  @Test func `a calendar gives a day, a range, a month and a preset`() {
    let element = CalendarView(.day("2026-10-21"))
      .onChange(Reply.day).onMonthChange(Reply.month).onSelect(Reply.preset)
    #expect(
      Self.reply(element, Self.change(.string("2026-10-22"))) == .day(.day("2026-10-22")))
    #expect(
      Self.reply(
        element, Self.change(.array([.string("2026-10-12"), .string("2026-10-16")])))
        == .day(.range("2026-10-12", "2026-10-16")))
    #expect(
      Self.reply(element, Self.change(.array([.string("2026-10-12"), .null])))
        == .day(.range("2026-10-12", nil)))
    #expect(Self.reply(element, Self.change(.array([.string("2026-10-12")]))) == nil)
    #expect(Self.reply(element, Self.change(.integer(20_261_012))) == nil)
    #expect(
      Self.reply(element, Self.act("month", .string("2026-11"))) == .month("2026-11"))
    #expect(Self.reply(element, Self.act("month", .integer(11))) == nil)
    #expect(Self.reply(element, Self.act("month")) == nil)
    let item = ItemEvent(surface: "s", id: "main", item: .string("7d"))
    #expect(Self.reply(element, .select(item)) == .preset("7d"))
    let number = ItemEvent(surface: "s", id: "main", item: .integer(7))
    #expect(Self.reply(element, .select(number)) == nil)
  }

  @Test func `a date field gives its day, month and whether its popover is open`() {
    let element = DateView().onChange(Reply.day).onMonthChange(Reply.month)
      .onToggle(Reply.opened)
    #expect(
      Self.reply(element, Self.change(.string("2026-10-30"))) == .day(.day("2026-10-30")))
    #expect(
      Self.reply(element, Self.act("month", .string("2026-09"))) == .month("2026-09"))
    #expect(Self.reply(element, Self.collapsed(false)) == .opened(true))
    #expect(Self.reply(element, Self.collapsed(true)) == .opened(false))
    #expect(Self.reply(element, Self.opened(true)) == nil)
    #expect(Self.reply(element, Self.toggle()) == nil)
  }

  @Test func `a button gives its action for a click`() {
    let titled = Button("Deploy", icon: "rocket", action: Reply.tapped)
    let iconOnly = Button(icon: "more", action: Reply.tapped)
    for element in [titled, iconOnly] {
      #expect(Self.reply(element, Self.act("click")) == .tapped)
      #expect(Self.reply(element, Self.act("dblclick")) == nil)
      #expect(Self.reply(element, Self.change(.bool(true))) == nil)
    }
  }
}
