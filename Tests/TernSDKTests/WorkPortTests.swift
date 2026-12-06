import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// What the ports' tests of the work page's kinds assert, as the SDK's builders write them.
///
/// The SDK takes a name, a title or a label by its parameter, so a port's call that left
/// it out names it here; the prop a test is about is the one compared.
struct WorkPortTests {
  /// Follows the Rust and Go tests that an agent's status is its own word and a word the
  /// reference does not list goes out as given.
  @Test
  func `an agent goes out in each status, and in one the reference has not named`() {
    let statuses: [(AgentStatus, String)] = [
      (.pending, "pending"), (.running, "running"), (.done, "done"), (.failed, "failed"),
      (.aborted, "aborted"), (.idle, "idle"), (.parked, "parked"),
      (AgentStatus(rawValue: "future"), "future"),
    ]
    for (status, word) in statuses {
      expectNoDifference(
        Port.props(Agent<SampleAction>("worker", status: status))["status"], .string(word)
      )
    }
  }

  /// Follows the Rust, Python and TypeScript tests that a kind's own title, max and actions
  /// replace the common ones: a tool's and a picker's title as spans, a picker's actions
  /// with a primary one and a reason, a prefs' title, a list's max in lines or as a
  /// fraction (the last one given wins), and every status of an agent.
  @Test
  func `a kind's own title, max and actions go out in place of the common ones`() {
    let title = [TextSpan("Heading", .strong)]
    let styled: JSONValue = [["t": "Heading", "s": "strong"]]
    expectNoDifference(
      Port.props(Tool<SampleAction>("read", title: title))["title"], styled)

    let actions = [
      PickerAction(nil, id: "open").primary(),
      PickerAction("Go", id: "go").disabled(reason: "Offline"),
    ]
    expectNoDifference(
      Port.props(Picker<SampleAction>().title(title).actions(actions)),
      [
        "title": styled,
        "actions": [
          ["id": "open", "primary": true],
          ["id": "go", "label": "Go", "disabled": "Offline"],
        ],
      ])
    expectNoDifference(
      Port.props(Prefs<SampleAction>(title: "Settings"))["title"], "Settings")

    func list(_ max: ListMax) -> JSONValue? {
      Port.props(List<SampleAction> { Item("a") }.max(max))["max"]
    }
    expectNoDifference(list(.lines(4)), ["lines": 4])
    expectNoDifference(list(.fraction(0.5)), 0.5)
    expectNoDifference(
      Port.props(List<SampleAction> { Item("a") }.max(.fraction(0.5)).max(.lines(4)))[
        "max"],
      ["lines": 4])
    expectNoDifference(
      Port.props(List<SampleAction> { Item("a") }.max(.lines(4)).max(.fraction(0.5)))[
        "max"], 0.5)

    for status in [
      AgentStatus.pending, .running, .done, .failed, .aborted, .idle, .parked,
    ] {
      expectNoDifference(
        Port.props(Agent<SampleAction>("worker", status: status))["status"],
        .string(status.rawValue))
    }
  }

  /// Follows the Go test that a kind's own title or max stays beside the common props, and
  /// that a prop set by name replaces it: a tool's click and key, a prefs' title replaced by
  /// a prop, a list's tooltip beside its max, a picker's max height and a prop that
  /// replaces its actions or removes them.
  @Test
  func
    `a kind's own title and max sit beside the common props and a named prop replaces them`()
  {
    let tool = Tool<SampleAction>("read", title: "Deploy").id("tool").onClick("clicked")
    expectNoDifference(
      Port.props(tool),
      ["name": "read", "title": "Deploy", "key": "tool", "actions": ["click": "click"]])
    #expect(Port.answer(tool) == "clicked")
    // Go's tool also names its click act, which the handler then answers.
    let named = Tool<SampleAction>("read", title: "Deploy").id("tool")
      .gestures(click: "open").onClick("clicked")
    expectNoDifference(
      Port.props(named),
      ["name": "read", "title": "Deploy", "key": "tool", "actions": ["click": "open"]])
    #expect(Port.answer(named, "open") == "clicked")
    let prefs = Prefs<SampleAction>(title: "Settings").id("prefs").onClick("clicked")
      .prop("title", "Override")
    expectNoDifference(
      Port.props(prefs),
      ["key": "prefs", "title": "Override", "actions": ["click": "click"]])
    #expect(Port.answer(prefs) == "clicked")
    let list = List<SampleAction> { Item("a") }.id("list").help("Tooltip").max(.lines(3))
      .onClick("clicked")
    expectNoDifference(
      Port.props(list),
      [
        "key": "list", "title": "Tooltip", "max": ["lines": 3],
        "actions": ["click": "click"],
      ])
    #expect(Port.answer(list) == "clicked")
    let picker = Picker<SampleAction>().title("Choose").actions([
      PickerAction(nil, id: "open")
    ])
    .id("picker").frame(maxHeight: .fraction(0.5)).onClick("clicked")
    expectNoDifference(
      Port.props(picker),
      [
        "title": "Choose", "actions": [["id": "open"]], "key": "picker",
        "max": ["h": 0.5],
      ])
    #expect(Port.answer(picker) == "clicked")

    let original = [PickerAction(nil, id: "original")]
    expectNoDifference(
      Port.props(
        Picker<SampleAction>().actions(original).prop(
          "actions", [["id": "override"]]))["actions"],
      [["id": "override"]])
    expectNoDifference(
      Port.props(Picker<SampleAction>().actions(original).prop("actions", .null))[
        "actions"],
      nil)
  }

  /// Follows the Rust test that a trace's lines, a stack trace's frames, a questionnaire's
  /// choices and a message's reactions and avatar serialize as the reference lists them. A
  /// choice that is only a value goes out as the bare string the reference takes for it.
  @Test
  func
    `a trace, a stack trace, questions and a message go out as the reference lists them`()
  {
    let trace = Trace<SampleAction>(
      status: .running,
      lines: [
        TraceLine(id: "s1", title: "Searched", target: "tern tsp").status(.done).took(
          1_200
        )
        .sources([TraceSource(href: "https://x.dev", site: "x")])
      ])
    expectNoDifference(
      Port.props(trace),
      [
        "status": "running",
        "lines": [
          [
            "id": "s1", "title": "Searched", "target": "tern tsp", "status": "done",
            "took": 1_200, "sources": [["href": "https://x.dev", "site": "x"]],
          ]
        ],
      ])

    let stack = Stacktrace<SampleAction>(
      error: StackError(type: "TypeError", message: "x is undefined"),
      frames: [StackFrame(fn: "main", file: "src/a.ts", line: 3, col: 7).app(false)])
    expectNoDifference(
      Port.props(stack),
      [
        "error": ["type": "TypeError", "message": "x is undefined"],
        "frames": [
          ["fn": "main", "file": "src/a.ts", "line": 3, "col": 7, "app": false]
        ],
      ])

    let questions = Questions<SampleAction>(
      items: [
        Question(
          id: "db", prompt: "Which database?",
          choices: ["postgres", QuestionChoice(value: "sqlite", label: "SQLite")]
        ).other(.placeholder("Something else"))
      ], answers: ["db": "postgres"])
    expectNoDifference(
      Port.props(questions),
      [
        "items": [
          [
            "id": "db", "prompt": "Which database?",
            "choices": ["postgres", ["value": "sqlite", "label": "SQLite"]],
            "other": ["placeholder": "Something else"],
          ]
        ],
        "answers": ["db": "postgres"],
      ])

    let message = Message<SampleAction>(
      side: .end, author: "Cara",
      content: { Md("hi") }, avatar: { Avatar("Cara") }
    ).reactions([MessageReaction("👍", count: 2).on()])
    let node = Port.node(message)
    expectNoDifference(
      node.props["reactions"], [["text": "👍", "count": 2, "on": true]])
    #expect(node.children.map(\.kind.rawValue) == ["md", "avatar"])
    #expect(node.children[1].props["key"] == "avatar")
  }

  /// Follows the Python test of the work kinds and their slots: a message's avatar named by
  /// the derived id of its slot, a trace holding the content of a line, a stack trace's
  /// error, frames and selection, suggestions as rows, and questions holding the node of an
  /// answer.
  @Test
  func
    `a message's avatar slot, a trace's content and a questionnaire's other node go out`()
  {
    let message = Message<SampleAction>(
      side: .end, author: "Ann", content: { Md("hi") }, avatar: { Avatar("Ann") }
    ).reactions([MessageReaction("👍", count: 2)]).id("m")
    expectNoDifference(
      Port.json(of: Port.node(message), ids: true),
      [
        "id": "main", "k": "message",
        "p": [
          "author": "Ann", "side": "end", "reactions": [["text": "👍", "count": 2]],
          "avatar": "main.avatar", "key": "m",
        ],
        "c": [
          ["id": "main.0", "k": "md", "p": ["text": "hi"]],
          ["id": "main.avatar", "k": "avatar", "p": ["text": "Ann", "key": "avatar"]],
        ],
      ])
    let inList = Port.node(Col<SampleAction> { message })
    #expect(inList.children[0].props["avatar"] == "main.m.avatar")

    let lines = [TraceLine(id: "s1", title: "Searched").status(.done)]
    let trace = Trace<SampleAction>(status: .running, lines: lines) {
      Text("3 hits").id("s1")
    }
    expectNoDifference(
      Port.props(trace),
      [
        "lines": [["id": "s1", "title": "Searched", "status": "done"]],
        "status": "running",
      ])
    #expect(Port.node(trace).children.count == 1)

    let frames = [StackFrame(fn: "main", file: "a.py", line: 3)]
    expectNoDifference(
      Port.props(
        Stacktrace<SampleAction>(
          error: StackError(type: "KeyError", message: "'x'"), frames: frames, selected: 0
        )),
      [
        "frames": [["fn": "main", "file": "a.py", "line": 3]],
        "error": ["type": "KeyError", "message": "'x'"], "selected": 0,
      ])

    expectNoDifference(
      Port.props(
        Suggestions<SampleAction>([SuggestionsItem("Fix the tests")], variant: .rows)),
      ["items": [["text": "Fix the tests"]], "variant": "rows"])

    let asked = [
      Question(
        id: "size", prompt: "Which size?",
        choices: ["s", QuestionChoice(value: "m")])
    ]
    let questions = Questions<SampleAction>(
      items: asked, step: 0, answers: ["size": "m"]
    ) { Input("").id("size.other") }
    expectNoDifference(
      Port.props(questions),
      [
        "items": [
          ["id": "size", "prompt": "Which size?", "choices": ["s", ["value": "m"]]]
        ],
        "step": 0, "answers": ["size": "m"],
      ])
    #expect(Port.node(questions).children.count == 1)
  }

  /// Follows the Go test of the work kinds: a message with a side, a reveal, a pending
  /// flag, reactions and a button; a trace's card with its fold shut; a stack trace with the
  /// code of a frame; suggestions with no keys; a questionnaire with an empty hint and an
  /// open answer; a doc with its flags, a comment and a jump; a tool asking with scopes and
  /// an approval, and a message's act answered.
  @Test
  func
    `a message, a trace, a stack trace, suggestions, questions and a tool go out as written`()
  {
    let retry = Message<SampleAction>(side: .end, author: "Sam") {}
      .pending().reactions([MessageReaction("♥", count: 2).on()])
      .actions([IconAct("retry", help: "Regenerate")], reveal: .always)
      .onAction("retry", action: "retried")
    expectNoDifference(
      Port.props(retry),
      [
        "actions": [["act": "retry", "title": "Regenerate"]], "author": "Sam",
        "pending": true,
        "reactions": [["count": 2, "on": true, "text": "♥"]], "reveal": "always",
        "side": "end",
      ])
    #expect(Port.answer(retry, "retry") == "retried")

    expectNoDifference(
      Port.props(
        Trace<SampleAction>(
          variant: .card, title: "Reasoning", status: .running,
          lines: [
            TraceLine(id: "s1", title: "Search").status(.done).took(1_200)
              .sources([TraceSource(href: "https://go.dev")])
          ]
        ).open(false)),
      [
        "lines": [
          [
            "id": "s1", "sources": [["href": "https://go.dev"]], "status": "done",
            "title": "Search", "took": 1_200,
          ]
        ],
        "open": false, "status": "running", "title": "Reasoning", "variant": "card",
      ])

    expectNoDifference(
      Port.props(
        Stacktrace<SampleAction>(
          error: StackError(type: "TypeError", message: "x is undefined"),
          frames: [
            StackFrame(fn: "main", file: "a.ts", line: 3).app(false)
              .code(StackCode(lines: ["x()"]))
          ], selected: 0)),
      [
        "error": ["message": "x is undefined", "type": "TypeError"],
        "frames": [
          [
            "app": false, "code": ["lines": ["x()"]], "file": "a.ts", "fn": "main",
            "line": 3,
          ]
        ],
        "selected": 0,
      ])

    expectNoDifference(
      Port.props(
        Suggestions<SampleAction>(
          [SuggestionsItem("Fix the test").keyboardShortcut([])], variant: .rows)),
      ["items": [["keys": [], "text": "Fix the test"]], "variant": "rows"])

    expectNoDifference(
      Port.props(
        Questions<SampleAction>(
          items: [
            Question(
              id: "db", prompt: "Which DB?",
              choices: [QuestionChoice(value: "pg", label: "Postgres")]
            ).other(.enabled)
          ], answers: ["db": "pg"], hint: "")),
      [
        "answers": ["db": "pg"], "hint": "",
        "items": [
          [
            "choices": [["label": "Postgres", "value": "pg"]], "id": "db", "other": true,
            "prompt": "Which DB?",
          ]
        ],
      ])

    expectNoDifference(
      Port.props(
        Doc<SampleAction>("# A").edit().comment()
          .comments([DocMarginComment(id: "c1", quote: "A", at: 2, note: "why?")])
          .jump(DocHeadingJump(heading: 0, n: 1))),
      [
        "comment": true,
        "comments": [["at": 2, "id": "c1", "note": "why?", "quote": "A"]],
        "edit": true, "jump": ["heading": 0, "n": 1], "text": "# A",
      ])

    expectNoDifference(
      Port.props(
        Tool<SampleAction>("bash", status: .ask).confirm(.scopes).approved(.session)
          .ask(ToolAsk(scopes: [ToolScope("once")], scope: "once").withoutAlways())),
      [
        "approved": "session",
        "ask": ["always": false, "scope": "once", "scopes": [["id": "once"]]],
        "confirm": "scopes", "name": "bash", "status": "ask",
      ])
  }
}
