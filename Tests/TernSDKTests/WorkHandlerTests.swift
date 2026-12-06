import TernCore
import TernSDK
import TernWire
import Testing

@Suite struct WorkHandlerTests {
  /// The action `element`, the only node of a page's `main`, gives for `event`.
  static func answer(_ element: some Element<String>, _ event: Event) -> String? {
    Page(main: element).render().action(
      for: RoutedEvent(surface: nil, node: "main", event: event))
  }

  static func item(_ kind: (ItemEvent) -> Event, _ item: JSONValue) -> Event {
    kind(ItemEvent(surface: "s1", id: "main", item: item))
  }

  static func act(_ act: String, value: JSONValue? = nil, item: String? = nil) -> Event {
    .action(ActionEvent(surface: "s1", id: "main", act: act, value: value, item: item))
  }

  // swiftlint:disable discouraged_optional_boolean
  static func change(
    _ value: JSONValue?, item: String? = nil, on: Bool? = nil
  ) -> Event {
    .change(ChangeEvent(surface: "s1", id: "main", value: value, item: item, on: on))
  }

  static func toggle(
    collapsed: Bool? = nil, open: Bool? = nil, item: String? = nil
  ) -> Event {
    .toggle(
      ToggleEvent(surface: "s1", id: "main", collapsed: collapsed, open: open, item: item)
    )
  }

  // swiftlint:enable discouraged_optional_boolean

  @Test func `a checklist sends its action when the hud pill is clicked`() {
    let checklist = Checklist<String>(phases: []).onActivate("open")

    #expect(Self.answer(checklist, Self.item(Event.activate, "hud")) == "open")
    #expect(Self.answer(checklist, Self.item(Event.select, "hud")) == nil)
    #expect(Self.answer(checklist, Self.toggle(collapsed: true)) == nil)
  }

  @Test func `suggestions send the id of the item clicked`() {
    let suggestions = Suggestions<String>([]).onActivate { "ask \($0)" }

    #expect(Self.answer(suggestions, Self.item(Event.activate, "lint")) == "ask lint")
    #expect(Self.answer(suggestions, Self.item(Event.activate, 3)) == nil)
    #expect(Self.answer(suggestions, Self.item(Event.select, "lint")) == nil)
  }

  @Test func `a block answers no event, as the reference lists none`() {
    let block = Block<String>("ls") {}

    #expect(Self.answer(block, Self.item(Event.activate, "x")) == nil)
    #expect(Self.answer(block, Self.toggle(collapsed: true)) == nil)
    #expect(Self.answer(block, Self.act("copy")) == nil)
  }

  @Test func `a tool sends its fold and the approval it was given`() {
    let tool = Tool<String>("bash", title: "Run")
      .onToggle { "fold \($0)" }
      .onAllow { "allow \($0 ?? "-")" }.onDeny { "deny \($0 ?? "-")" }
      .onAlways { "always \($0 ?? "-")" }
      .onAction("edit", action: "edit")

    #expect(Self.answer(tool, Self.toggle(collapsed: true)) == "fold true")
    #expect(Self.answer(tool, Self.toggle(collapsed: false)) == "fold false")
    #expect(Self.answer(tool, Self.toggle(open: true)) == nil)
    #expect(Self.answer(tool, Self.act("allow", value: "session")) == "allow session")
    #expect(Self.answer(tool, Self.act("allow")) == "allow -")
    #expect(Self.answer(tool, Self.act("deny", value: "once")) == "deny once")
    #expect(Self.answer(tool, Self.act("always", value: "project")) == "always project")
    #expect(Self.answer(tool, Self.act("always")) == "always -")
    #expect(Self.answer(tool, Self.act("edit")) == "edit")
    #expect(Self.answer(tool, Self.act("other")) == nil)
  }

  @Test func `an agent sends its fold`() {
    let agent = Agent<String>("runner").onToggle { "fold \($0)" }

    #expect(Self.answer(agent, Self.toggle(collapsed: true)) == "fold true")
    #expect(Self.answer(agent, Self.toggle(open: false)) == nil)
  }

  @Test func `a message sends the reaction text and whether it is now on`() {
    let message = Message<String> {}.onChange { "\($0) \($1)" }

    #expect(Self.answer(message, Self.change("♥", on: true)) == "♥ true")
    #expect(Self.answer(message, Self.change("👍", on: false)) == "👍 false")
    #expect(Self.answer(message, Self.change("♥")) == nil)
    #expect(Self.answer(message, Self.change(true, on: true)) == nil)
  }

  @Test func `a stack trace sends the index of the frame selected or opened`() {
    let trace = Stacktrace<String>().onSelect { "select \($0)" }.onActivate {
      "open \($0)"
    }

    #expect(Self.answer(trace, Self.item(Event.select, 2)) == "select 2")
    #expect(Self.answer(trace, Self.item(Event.activate, 0)) == "open 0")
    #expect(Self.answer(trace, Self.item(Event.select, "2")) == nil)
    #expect(Self.answer(trace, Self.item(Event.activate, 1.5)) == nil)
  }

  @Test func `a trace sends the head as nil, a line by its id, and whether it is open`() {
    let trace = Trace<String>().onToggle { "\($0 ?? "head") \($1)" }

    #expect(Self.answer(trace, Self.toggle(open: true)) == "head true")
    #expect(Self.answer(trace, Self.toggle(open: false)) == "head false")
    #expect(Self.answer(trace, Self.toggle(open: true, item: "diff")) == "diff true")
    #expect(Self.answer(trace, Self.toggle(open: false, item: "diff")) == "diff false")
    #expect(Self.answer(trace, Self.toggle(collapsed: true)) == nil)
  }

  @Test func `questions send a single, a multi and an other answer`() {
    let questions = Questions<String>().onChange { "\($0) \($1)" }

    #expect(
      Self.answer(questions, Self.change("deleg", item: "dir")) == "dir one(\"deleg\")")
    #expect(
      Self.answer(questions, Self.change(["sdk", "book"], item: "scope"))
        == "scope many([\"sdk\", \"book\"])")
    #expect(Self.answer(questions, Self.change([], item: "scope")) == "scope many([])")
    #expect(
      Self.answer(questions, Self.change("Sidebar mockup", item: "detail"))
        == "detail one(\"Sidebar mockup\")")
    #expect(Self.answer(questions, Self.change("deleg")) == nil)
    #expect(Self.answer(questions, Self.change(4, item: "dir")) == nil)
    #expect(Self.answer(questions, Self.change(["a", 1], item: "dir")) == nil)
  }

  @Test func `questions send the question left by Next, Back and Skip`() {
    let questions = Questions<String>()
      .onNext { "next \($0)" }.onBack { "back \($0)" }.onSkip { "skip \($0)" }

    #expect(Self.answer(questions, Self.act("next", item: "dir")) == "next dir")
    #expect(Self.answer(questions, Self.act("back", item: "detail")) == "back detail")
    #expect(Self.answer(questions, Self.act("skip", item: "scope")) == "skip scope")
    #expect(Self.answer(questions, Self.act("next")) == nil)
    #expect(Self.answer(questions, Self.act("submit", item: "dir")) == nil)
  }

  @Test func `questions send every answer on Submit`() {
    let questions = Questions<String>().onSubmit { answers in
      answers.keys.sorted().map { "\($0)=\(answers[$0].map { "\($0)" } ?? "")" }
        .joined(separator: ";")
    }
    let all: JSONValue = [
      "dir": "deleg", "scope": ["sdk", "book"], "detail": "Sidebar mockup",
    ]

    #expect(
      Self.answer(questions, Self.act("submit", value: all))
        == "detail=one(\"Sidebar mockup\");dir=one(\"deleg\");"
        + "scope=many([\"sdk\", \"book\"])"
    )
    #expect(Self.answer(questions, Self.act("submit", value: .object([:]))) == .some(""))
    #expect(Self.answer(questions, Self.act("submit", value: "deleg")) == nil)
    #expect(Self.answer(questions, Self.act("submit")) == nil)
    #expect(Self.answer(questions, Self.act("next", value: all)) == nil)
  }

  @Test func `questions send the folded question a list click opened`() {
    let questions = Questions<String>().onSelect { "open \($0)" }

    #expect(Self.answer(questions, Self.item(Event.select, "scope")) == "open scope")
    #expect(Self.answer(questions, Self.item(Event.select, 1)) == nil)
    #expect(Self.answer(questions, Self.item(Event.activate, "scope")) == nil)
  }

  @Test func `a settings page sends the page opened and what closed it`() {
    let prefs = Prefs<String>().onPage { "page \($0)" }.onClose { "close \($0 ?? "-")" }

    #expect(Self.answer(prefs, Self.act("page", value: "targets")) == "page targets")
    #expect(Self.answer(prefs, Self.act("page")) == nil)
    #expect(Self.answer(prefs, Self.act("page", value: 3)) == nil)
    #expect(Self.answer(prefs, Self.act("close")) == "close -")
    #expect(Self.answer(prefs, Self.act("close", value: "region")) == "close region")
  }

  @Test func `a settings page sends each control's value and Reset`() {
    let prefs = Prefs<String>().onChange { "\($0) \($1)" }

    #expect(Self.answer(prefs, Self.change(true, item: "auto")) == "auto on(true)")
    #expect(Self.answer(prefs, Self.change(false, item: "auto")) == "auto on(false)")
    #expect(
      Self.answer(prefs, Self.change("prod", item: "env")) == "env choice(\"prod\")")
    #expect(Self.answer(prefs, Self.change(5, item: "jobs")) == "jobs number(5.0)")
    #expect(Self.answer(prefs, Self.change(2.5, item: "jobs")) == "jobs number(2.5)")
    #expect(
      Self.answer(prefs, Self.change(["email", "slack"], item: "notify"))
        == "notify values([\"email\", \"slack\"])")
    #expect(Self.answer(prefs, Self.change(.null, item: "env")) == "env reset")
    #expect(Self.answer(prefs, Self.change(nil, item: "env")) == nil)
    #expect(Self.answer(prefs, Self.change(["x": 1], item: "env")) == nil)
    #expect(Self.answer(prefs, Self.change("prod")) == nil)
  }

  @Test func `a settings page sends the row of a clicked popup or text field`() {
    let prefs = Prefs<String>().onActivate { "activate \($0)" }

    #expect(Self.answer(prefs, Self.item(Event.activate, "host")) == "activate host")
    #expect(Self.answer(prefs, Self.item(Event.activate, 2)) == nil)
    #expect(Self.answer(prefs, Self.item(Event.select, "host")) == nil)
  }

  @Test func `a settings page tells a row clicked from an option pointed at`() {
    let prefs = Prefs<String>().onSelect { "\($0)" }

    #expect(Self.answer(prefs, Self.item(Event.select, "env")) == "row(\"env\")")
    #expect(
      Self.answer(prefs, Self.item(Event.select, "region=eu-west-1"))
        == "option(row: \"region\", value: \"eu-west-1\")")
    #expect(
      Self.answer(prefs, Self.item(Event.select, "filter=a=b"))
        == "option(row: \"filter\", value: \"a=b\")")
    #expect(
      Self.answer(prefs, Self.item(Event.select, "region="))
        == "option(row: \"region\", value: \"\")")
    #expect(Self.answer(prefs, Self.item(Event.select, 3)) == nil)
  }
}
