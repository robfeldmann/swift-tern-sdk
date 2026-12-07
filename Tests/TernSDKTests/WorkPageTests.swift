import TernCore
import TernWire
import Testing

@testable import TernSDK

extension KindCoverage {
  /// The work page's kinds: each written kind's sample, and the kinds not written yet.
  static var work: PageKinds {
    PageKinds(
      unwritten: []
    ) {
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
}

/// A node of a kind another page writes, which this page's trees hold.
struct Foreign<Action>: Element {
  var anyElement: AnyElement<Action>

  init(_ kind: Kind, _ props: KeyValuePairs<String, JSONValue> = [:]) {
    anyElement = AnyElement(kind: kind)
    for (name, value) in props {
      anyElement.set(name, value)
    }
  }
}

@Suite struct WorkPageTests {
  static let typeError = StackError(
    type: "TypeError", message: "Cannot read properties of undefined (reading 'id')")

  static let pnpm = TraceSource(
    title: "pnpm CLI reference", href: "https://pnpm.io/cli/install", site: "pnpm.io")

  static let direction = Question(
    id: "dir", prompt: "Direction",
    choices: [
      QuestionChoice(value: "deleg", label: "Delegation"),
      QuestionChoice(value: "ask", label: "Typed answer"),
    ])

  static let general = PrefsPage(
    "general", label: "General", group: "Deploy", icon: "sliders")
  static let targets = PrefsPage(
    "targets", label: "Targets", group: "Deploy", icon: "server")

  /// The action the first child of a column holding `element` sends for `event`.
  static func action(_ element: some Element<String>, _ event: Event) -> String? {
    Page(main: Col { element }).render().action(
      for: RoutedEvent(surface: nil, node: "main.0", event: event))
  }

  @Test func `a checklist in its three modes`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "checklist", state: 0) {
      Checklist(
        mode: .full,
        phases: [
          ChecklistPhase(
            "build", title: "Build",
            items: [
              ChecklistItem("Compile", id: "b1", status: .done),
              ChecklistItem("Test", id: "b2", status: .done),
            ]
          ).collapsed(),
          ChecklistPhase(
            "ship", title: "Ship",
            items: [
              ChecklistItem("Write the migration notes", id: "s1", status: .done),
              ChecklistItem("Tag the build", id: "s2", status: .active),
              ChecklistItem(
                "Publish", id: "s3", status: .blocked, note: "waiting on review"),
              ChecklistItem("Announce", id: "s4", status: .pending),
              ChecklistItem("Retire the old guide", id: "s5", status: .dropped),
            ]),
        ]
      ).id("full")
      Checklist(
        mode: .hud,
        phases: [
          ChecklistPhase(
            "hud",
            items: [
              ChecklistItem("Tag the build", id: "h1", status: .active),
              ChecklistItem("Announce", id: "h2", status: .pending),
            ])
        ]
      ).id("hud")
      Checklist(
        mode: .reminder,
        phases: [
          ChecklistPhase(
            "rem", title: "Open",
            items: [
              ChecklistItem(
                "Publish", id: "r1", status: .blocked, note: "waiting on review"),
              ChecklistItem("Announce", id: "r2", status: .pending),
            ])
        ]
      ).note("reminder 2/3").id("reminder")
    }
    page.expect(screen: "checklist", state: 1) {
      Checklist(
        mode: .full,
        phases: [
          ChecklistPhase(
            "ship", title: "Ship",
            items: [
              ChecklistItem("Tag the build", id: "s2", status: .done),
              ChecklistItem("Publish", id: "s3", status: .active),
            ])
        ]
      ).id("full")
    }
  }

  @Test func `suggestions as chips, rows and cards`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "suggestions") {
      Col(spacing: .md) {
        Suggestions(
          [
            SuggestionsItem(
              "Explain this failure", id: "explain", detail: "Reads the stack trace"),
            SuggestionsItem("Add a unit test", id: "test", icon: "check"),
            SuggestionsItem("Fix lint", id: "lint"),
          ], variant: .chips
        ).id("chips")
        Suggestions(
          [
            SuggestionsItem("Explain this failure", id: "explain-r"),
            SuggestionsItem("Add a test for resolveUser", id: "test-r")
              .keyboardShortcut("cmd", "t"),
            SuggestionsItem("Fix the 2 lint errors", id: "lint-r", detail: "src/user.ts")
              .keyboardShortcut([]),
            SuggestionsItem(
              "Run the suite", id: "run-r", detail: "pnpm test", icon: "run"),
          ], variant: .rows
        ).id("rows")
        Suggestions(
          [
            SuggestionsItem(
              "Explain the crash", id: "explain-c",
              detail: "The lookup returned nothing"),
            SuggestionsItem(
              "Open a PR", id: "branch-c", detail: "The branch is ahead by 2",
              icon: "branch"),
            SuggestionsItem(
              "Summarize", id: "plain-c", detail: "Short recap of the change"),
          ], variant: .cards
        ).id("cards")
      }.id("suggest")
    }
  }

  @Test func `a block around a lens view and the raw output`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "block", state: 0) {
      Block(
        "kubectl get pods --all-namespaces", line: "kubectl get pods --all-namespaces",
        cwd: "/home/dev/acme", lens: "plugin.k8s.get", state: .done, exit: 1, took: 2_400,
        age: 2_400
      ) {
        Col(spacing: .sm) {
          Text("api-gateway: 2 of 3 ready").tone(.warning).id("n-head")
        }.id("native")
        Foreign(
          "ansi",
          [
            "text":
              """
            NAMESPACE  NAME       READY\nacme       api-1      1/1\
            \nacme       api-2      0/1
            """,
            "cols": 80,
          ]
        ).id("raw")
      }.role("lens.plugin.k8s.get").id("kubectl")
      Block(
        "git log --oneline", line: "git log --oneline", lens: "git.log", state: .running
      ) {
        Foreign("ansi", ["text": "a1b2c3 Fix rollback", "follow": true]).id("raw")
      }.id("git")
    }
    page.expect(screen: "block", state: 1) {
      Block(
        "kubectl get pods --all-namespaces", line: "kubectl get pods --all-namespaces",
        lens: "plugin.k8s.get", state: .done, exit: 0, took: 2_400
      ) {
        Foreign("ansi", ["text": "acme  api-1  1/1"]).id("raw")
      }.id("kubectl")
    }
  }

  @Test func `tools in each status, with output`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "tool statuses") {
      Col(spacing: .sm) {
        Tool(
          "bash", title: "Deploy", status: .pending,
          target: "kubectl apply -f k8s/acme-api.yaml", targetKind: .command
        )
        .badges([Chip("prod", tone: .info, help: "Production cluster")]).age(0)
        .id("pending")
        Tool(
          "bash", title: "Build", status: .running,
          target: "cargo build --release 2>&1 | tee acme-build.log", targetKind: .command
        ) {
          Foreign("ansi", ["text": "Compiling acme-api v0.4.2\n…"]).id("log")
        }.age(4_200).id("running")
        Tool(
          "edit", title: "Edit", status: .done, target: "src/deploy/plan.rs:13-36",
          targetKind: .path
        ).took(640).meta(["+8 −1"]).id("done")
        Tool(
          "bash", title: "Test", status: .error, target: "cargo test -p acme-api",
          targetKind: .command
        ) {
          Foreign(
            "ansi", ["text": "test plan::rollback ... \u{1b}[31mFAILED\u{1b}[0m\n…"]
          )
          .id("out")
        }.took(3_100).exit(101).note("2 failed").id("error")
        Tool(
          "web", title: "Fetch", status: .cancelled,
          target: "https://example.com/changelog", targetKind: .text
        ).href("https://example.com/changelog").note("stopped").id("cancelled")
        Tool(
          "ls", title: "List", status: .done, target: "src/deploy", targetKind: .path
        ) {
          Text("plan.rs  rollback.rs  mod.rs").id("list")
        }.framed(.inline).took(120).id("inline")
      }.id("steps")
    }
  }

  @Test func `tool targets drawn as a command, a path, a pattern, a query and spans`()
    throws
  {
    let page = try RecordedPage("work")

    page.expect(screen: "tool targets") {
      Col(spacing: .sm) {
        Tool(
          "bash", title: "Run", status: .done,
          target: "git log --oneline -n 5 | grep \"fix\"", targetKind: .command
        ).took(900).command("git log --oneline -n 5")
          .intent("Show the last five commits")
          .tools([ToolButton("copy", label: "Copy").keyboardShortcut("cmd", "c")])
          .id("cmd")
        Tool(
          "read", title: "Read", status: .done, target: "src/deploy/plan.rs:12",
          targetKind: .path
        ).took(40).href("file:///home/dev/acme/src/deploy/plan.rs").id("path")
        Tool(
          "grep", title: "Search", status: .done, target: "rollback", targetKind: .pattern
        ).took(75).meta(["12 matches", "3 files"]).id("pattern")
        Tool(
          "web", title: "Query", status: .running, target: "release notes",
          targetKind: .query
        ).age(1_500).id("query")
        Tool(
          "task", title: "Task", status: .pending,
          target: [TextSpan("Fix ", .strong), TextSpan("the build file", .accent)],
          targetKind: .text
        ).note("queued").id("text")
        Tool(
          "edit", title: "Edit", status: .done, target: "package.json", targetKind: .path
        ).took(300).meta(["+1 −1", "json"]).framed(.inline).id("meta")
      }.id("targets")
    }
  }

  @Test func `a tool waiting for approval in each look, and once answered`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "tool approval") {
      Col(spacing: .sm) {
        Tool(
          "bash", title: "Deploy", status: .ask, target: "kubectl delete ns staging",
          targetKind: .command
        ).confirm(.card)
          .ask(
            ToolAsk(
              "Delete the staging namespace?", allow: "Allow", deny: "Deny",
              always: "Always")
          ).id("card")
        Tool(
          "bash", title: "Push", status: .ask, target: "git push --force origin main",
          targetKind: .command
        ).confirm(.card)
          .ask(ToolAsk("Force push to main?", deny: "Deny").withoutAlways())
          .id("card-no-always")
        Tool(
          "bash", title: "Run", status: .ask, target: "npm publish", targetKind: .command
        ).confirm(.strip)
          .ask(ToolAsk("Run this command?", allow: "Allow", deny: "Deny")).id("strip")
        Tool(
          "bash", title: "Run", status: .ask, target: "rm -rf dist coverage",
          targetKind: .command
        ).confirm(.scopes)
          .ask(
            ToolAsk(
              "Let bash clear build output?",
              scopes: [
                ToolScope("once", label: "Just this once"),
                ToolScope("session", label: "Until the session ends"),
                ToolScope("repo", label: "Every time, in this repo"),
              ], scope: "session")
          ).id("scopes")
      }.id("asks")
    }
    page.expect(screen: "tool answers", state: 0) {
      Col(spacing: .sm) {
        Tool(
          "bash", title: "Run", status: .done, target: "rm -rf dist coverage",
          targetKind: .command
        ).approved(.once).took(840).id("once")
        Tool(
          "bash", title: "Run", status: .running, target: "npm test", targetKind: .command
        ).approved(.session).age(900).id("session")
        Tool(
          "bash", title: "Run", status: .done, target: "pnpm lint", targetKind: .command
        ).approved(.always).took(2_100).id("always")
        Tool(
          "bash", title: "Run", status: .cancelled, target: "rm -rf /",
          targetKind: .command
        ).approved(.denied).id("denied")
      }.id("answers")
    }
    page.expect(screen: "tool answers", state: 1) {
      Tool(
        "bash", title: "Deploy", status: .done, target: "kubectl delete ns staging",
        targetKind: .command
      ).approved(.once).took(5_400).id("card")
    }
  }

  @Test func `tools that fold, with their previews`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "tool collapse") {
      Col(spacing: .sm) {
        Tool(
          "bash", title: "Logs", status: .done, target: "kubectl logs deploy/web",
          targetKind: .command
        ) {
          Foreign("ansi", ["text": "line 1\nline 2\nline 3\nline 4\nline 5"]).id("log")
        }.took(12_400).collapsible().collapsed().preview(.lines(2))
          .tools([ToolButton("rerun", label: "Rerun")]).id("lines")
        Tool(
          "bash", title: "Rollout", status: .done,
          target: "kubectl rollout status deploy/api", targetKind: .command
        ) {
          Foreign("ansi", ["text": "waiting 1\nwaiting 2\nwaiting 3\nwaiting 4\nready"])
            .id("log")
        }.took(12_400).collapsible().collapsed().preview(.tail(3))
          .tools([ToolButton("copy", label: "Copy"), ToolButton("rerun", label: "Rerun")])
          .id("tail")
        Tool(
          "read", title: "Read", status: .done, target: "src/deploy/plan.rs",
          targetKind: .path
        ) {
          Foreign(
            "code",
            ["lang": "rust", "numbers": true, "text": "fn plan() {}\nfn run() {}"]
          ).id("src")
        }.took(300).collapsible().preview(.children).id("children")
        Tool(
          "bash", title: "Check", status: .done, target: "true", targetKind: .command
        ) {
          Text("no output").id("quiet")
        }.took(200).collapsible().collapsed().id("hidden")
      }.id("folds")
    }
  }

  @Test func `a tool sends its fold and the scope its buttons name`() {
    let fold = Event.toggle(ToggleEvent(surface: "s1", id: "main.0", collapsed: true))
    let allow = Event.action(
      ActionEvent(surface: "s1", id: "main.0", act: "allow", value: "session"))
    let deny = Event.action(ActionEvent(surface: "s1", id: "main.0", act: "deny"))
    let tool = Tool<String>("bash", title: "Run")
      .onToggle { "folded \($0)" }
      .onAllow { "allow \($0 ?? "-")" }
      .onDeny { "deny \($0 ?? "-")" }

    #expect(Self.action(tool, fold) == "folded true")
    #expect(Self.action(tool, allow) == "allow session")
    #expect(Self.action(tool, deny) == "deny -")
  }

  @Test func `agents in each status`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "agent statuses") {
      Col(spacing: .xs) {
        Agent("runner-1", task: "Wait for a slot", status: .pending).id("pending")
        Agent(
          "runner-2", agent: "linux", task: "Build and test the api", status: .running
        ) {
          Foreign("md", ["text": "Runs the unit tests first."]).id("summary")
        }.model("anthropic/opus", thinking: "thinkingHigh")
          .stats(AgentStats(tools: 14, done: 0.4, context: 0.78, cost: 0.42, age: 72_000))
          .tool(AgentTool("bash", intent: "Running the integration suite", age: 8_000))
          .id("running")
        Agent("runner-3", task: "Lint the api package", status: .done)
          .stats(AgentStats(tools: 6, tokens: 19_400, cost: 0.08, took: 41_000))
          .id("done")
        Agent(
          "runner-4", agent: "macos", task: "Sign the release binary", status: .failed
        )
        .badges([Chip("flaky", tone: .warning)])
        .stats(AgentStats(tools: 3, took: 12_000)).id("failed")
        Agent("runner-5", task: "Sync the mirror", status: .aborted)
          .stats(AgentStats(took: 3_000)).id("aborted")
        Agent("runner-6", task: "Standing by", status: .idle).id("idle")
        Agent("runner-7", task: "Paused by the user", status: .parked).id("parked")
      }.id("workers")
    }
  }

  @Test func `agents with a context meter, a retry, a depth and a fold`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "agent stats") {
      Col(spacing: .xs) {
        Agent("runner-8", task: "Summarize the logs", status: .running)
          .stats(
            AgentStats(
              requests: 9, context: 0.78, contextLabel: "78% of 200k", age: 30_000)
          ).id("context")
        Agent("runner-9", task: "Index the docs", status: .done)
          .stats(AgentStats(tokens: 1_200_000, cost: 0.004, took: 9_000)).id("tokens")
        Agent("runner-10", task: "Rewrite the spec", status: .running)
          .stats(AgentStats(context: 0.93, cost: 0.001, age: 2_000)).id("context-warn")
        Agent("crawler-1", task: "Fetch the status page", status: .running)
          .depth(1).stats(AgentStats(requests: 2, age: 5_000))
          .retry(
            AgentRetry(
              attempt: 2, max: 5, delay: 30_000, age: 12_000,
              error: "503 Service Unavailable")
          ).id("retry")
        Agent("crawler-2", task: "Follow links", status: .running)
          .depth(6).stats(AgentStats(requests: 1)).id("deep")
        Agent("runner-11", task: "Assignment with a log", status: .done) {
          Foreign("md", ["text": "Summarized **twelve** pull requests."]).id("log")
        }.collapsible().collapsed().badges([Chip("queue-a", tone: .accent)])
          .hovercard(
            Foreign<Never>(
              "md", ["text": "Build the release notes from the merged pull requests."])
          ).id("fold")
      }.id("stats")
    }
  }

  @Test func `messages in the auto look`() throws {
    let page = try RecordedPage("work")
    let omp = Foreign<SampleAction>(
      "avatar", ["text": "omp", "size": "sm", "variant": "square"])

    page.expect(screen: "message auto") {
      Col(spacing: .none) {
        Message(variant: .auto, side: .end, author: "Ada", time: "14:01") {
          Foreign("md", ["text": "Why does the deploy fail on staging?"]).id("q-body")
        }.status("Read 14:02").actions([], reveal: .hover).id("question")
        Message(variant: .auto, side: .start, author: "omp", time: "14:02") {
          Foreign("md", ["text": "The rollout needs the **staging** secret."]).id(
            "a-body")
          Foreign("code", ["lang": "bash", "text": "kubectl get secret -n staging"])
            .id("a-code")
        } avatar: {
          omp
        }.reactions([MessageReaction("♥", count: 2).on()])
          .actions(
            [
              IconAct(.copy), IconAct("retry", help: "Regenerate"),
              IconAct("edit", icon: "pen"),
            ], reveal: .always
          ).id("answer")
        Message(variant: .auto, side: .start, author: "omp", time: "14:03") {
          Text("Then re-run the apply.").id("c-body")
        } avatar: {
          omp
        }.continued().actions([IconAct("more", icon: "more", help: "More")])
          .id("continued")
        Message(variant: .auto, side: .end, author: "Ada", time: "14:04") {
          Text("Thanks, trying it now.").id("s-body")
        }.pending().status("Sending…").id("sending")
      }.id("chat")
    }
  }

  @Test func `messages in the bubble look`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "message bubbles") {
      Col(spacing: .none) {
        Message(variant: .bubble, side: .start, author: "Omar", time: "14:01") {
          Text("Ship it after the review?").id("b1-body")
        } avatar: {
          Foreign("avatar", ["text": "Omar", "size": "md", "status": "success"])
        }.reactions([MessageReaction("♥", count: 2)]).id("omar-1")
        Message(variant: .bubble, side: .start, author: "Omar", time: "14:01") {
          Text("Also add the changelog.").id("b2-body")
        }.continued()
          .reactions([
            MessageReaction("👍", count: 1), MessageReaction("🎉", count: 1).on(),
          ]).id("omar-2")
        Message(variant: .bubble, side: .end, author: "Ada", time: "14:03") {
          Text("Yes, after the review.").id("m1-body")
        }.status("Read 14:05").id("me-1")
        Message(variant: .bubble, side: .end, author: "Ada", time: "14:04") {
          Text("Merging now.").id("m2-body")
        }.continued().pending()
          .actions([IconAct("edit", icon: "pen", help: "Edit")], reveal: .always)
          .id("me-2")
      }.id("messenger")
    }
  }

  @Test func `messages in the flat look`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "message flat") {
      Col(spacing: .none) {
        Message(variant: .flat, side: .start, author: "Lin", time: "09:12") {
          Text("The lockfile is out of date.").id("f1-body")
        } avatar: {
          Foreign("avatar", ["text": "Lin", "size": "lg"])
        }.actions([
          IconAct("reply", icon: "corner-down-right", help: "Reply"), IconAct(.copy),
        ]).id("flat-1")
        Message(variant: .flat, side: .start, author: "omp", time: "09:14") {
          Foreign("md", ["text": "Regenerated `pnpm-lock.yaml`."]).id("f2-body")
          Foreign("code", ["lang": "bash", "text": "pnpm install --lockfile-only"])
            .id("f2-code")
        } avatar: {
          Foreign(
            "avatar", ["text": "omp", "variant": "square", "size": "lg", "icon": "tern"])
        }.reactions([MessageReaction("✅", count: 1).on(), MessageReaction("👀", count: 0)])
          .actions([], reveal: .hover).id("flat-2")
        Message(variant: .flat, side: .end, author: "Ada", time: "09:20") {
          Text("Thanks, merging.").id("f3-body")
        }.continued().status("Edited").id("flat-3")
      }.id("thread")
    }
  }

  @Test func `a message sends the reaction the user flipped`() {
    let flipped = Event.change(
      ChangeEvent(surface: "s1", id: "main.0", value: "♥", on: false))
    let message = Message<String> {}.onChange { "\($0) \($1)" }

    #expect(Self.action(message, flipped) == "♥ false")
  }

  @Test func `a message keeps its buttons whichever side gestures are given`() throws {
    let buttons = [IconAct(.copy)]
    let after = Message<String> {}.actions(buttons).gestures(click: "open")
    let before = Message<String> {}.gestures(click: "open").actions(buttons)
    for message in [after, before] {
      let rendering = Page(main: message).render()
      let node = try #require(try ReconciledDocument(rendering.regions).regions.main)
      #expect(node.props["actions"] == .array([.object(["act": "copy"])]))
    }
  }

  @Test func `stack traces as frames, selected, with library runs`() throws {
    let page = try RecordedPage("work")
    let layer = StackFrame(
      fn: "Layer.handle", file: "node_modules/express/lib/router/layer.js", line: 95,
      col: 5
    ).app(false)
    let resolve = StackFrame(
      fn: "resolveUser", file: "src/auth/session.ts", line: 42, col: 13
    ).app(true)
    let main = StackFrame(fn: "main", file: "src/index.ts", line: 8, col: 3).app(true)

    page.expect(screen: "stacktrace frames", state: 0) {
      Stacktrace(
        variant: .frames, error: Self.typeError,
        frames: [
          resolve, layer,
          StackFrame(
            fn: "dispatch", file: "node_modules/express/lib/router/route.js", line: 137,
            col: 3
          ).app(false),
          main, StackFrame(file: "src/anon.ts", line: 1),
        ], selected: 0
      ).id("crash")
    }
    page.expect(screen: "stacktrace frames", state: 1) {
      Stacktrace(
        variant: .frames, error: Self.typeError, frames: [resolve, layer, main],
        selected: 3
      ).id("crash")
    }
  }

  @Test func `stack traces beside their code`() throws {
    let page = try RecordedPage("work")
    let error = StackError(type: "TypeError", message: "Cannot read properties of null")

    page.expect(screen: "stacktrace split") {
      Stacktrace(
        variant: .split, error: error,
        frames: [
          StackFrame(fn: "resolveUser", file: "src/auth/session.ts", line: 42, col: 13)
            .code(
              StackCode(
                start: 40,
                lines: [
                  "  const session = await load(token);",
                  "  if (!session) return null;",
                  "  return cache.get(session.account.id);", "}",
                ], line: 42)),
          StackFrame(
            fn: "Layer.handle", file: "node_modules/express/lib/router/layer.js",
            line: 95,
            col: 5
          ).app(false),
          StackFrame(fn: "main", file: "src/index.ts", line: 8, col: 3).app(true),
        ], selected: 0, language: "typescript"
      ).id("split")
      Stacktrace(
        variant: .split, error: StackError(type: "panic", message: "index out of bounds"),
        frames: [
          StackFrame(fn: "rollback", file: "src/deploy/plan.rs", line: 21, col: 9)
            .code(StackCode(start: 20, lines: ["let x = steps[i];", "x.undo();"]))
        ], language: "rust"
      ).id("split-numbered")
    }
  }

  @Test func `stack traces as a mono well`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "stacktrace mono") {
      Stacktrace(
        variant: .mono,
        error: StackError(type: "TypeError", message: "Cannot read properties of null"),
        frames: [
          StackFrame(fn: "resolveUser", file: "src/auth/session.ts", line: 42, col: 13)
            .app(true),
          StackFrame(
            fn: "Layer.handle", file: "node_modules/express/lib/router/layer.js",
            line: 95,
            col: 5
          ).app(false),
        ], selected: 0
      ).id("mono")
      Stacktrace(
        variant: .mono,
        frames: [StackFrame(fn: "", file: "src/index.ts", line: 3).app(true)]
      ).id("mono-no-error")
    }
  }

  @Test func `a stack trace sends the index of the frame clicked or opened`() {
    let click = Event.select(ItemEvent(surface: "s1", id: "main.0", item: .integer(2)))
    let open = Event.activate(ItemEvent(surface: "s1", id: "main.0", item: .integer(3)))
    let trace = Stacktrace<String>().onSelect { "select \($0)" }.onActivate {
      "open \($0)"
    }

    #expect(Self.action(trace, click) == "select 2")
    #expect(Self.action(trace, open) == "open 3")
  }

  @Test func `a trace on a rail, with content under a line`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "trace timeline") {
      Trace(
        variant: .rail, title: "Fixing the manifest", status: .running,
        lines: [
          TraceLine(id: "think", title: "Weighed the options").icon("clock").status(.done)
            .took(5_000),
          TraceLine(id: "v", title: "Ran", target: "node --version").icon("terminal")
            .status(.done).took(420),
          TraceLine(id: "diff", title: "Ran", target: "git show --stat HEAD")
            .icon("terminal").status(.done).took(180).open(),
          TraceLine(id: "inst", title: "Failed", target: "pnpm install --filter acme-api")
            .icon("terminal").status(.error).took(3_100).detail(
              "ERR_PNPM_STALE_LOCKFILE"),
          TraceLine(id: "search", title: "Searching").icon("search").status(.running)
            .age(1_200),
          TraceLine(id: "src", title: "Checked 2 pages").icon("globe").status(.done)
            .sources([
              Self.pnpm,
              TraceSource(
                title: "Pinning dependencies in CI",
                href: "https://github.com/pnpm/pnpm/issues/1890", site: "github.com"),
            ]),
          TraceLine(id: "queued", title: "Queued step").status(.pending),
        ]
      ) {
        Foreign(
          "code", ["lang": "text", "text": "docs/setup.md | 3 ++-\n1 file changed"]
        ).id("diff")
        Text("Opening the diff in place.").id("prose")
      }.age(4_000).id("rail")
    }
  }

  @Test func `a trace as a summary, folded, failed, live, and unfolded`() throws {
    let page = try RecordedPage("work")
    let searched = TraceLine(id: "a", title: "Searched").icon("search").status(.done)
      .took(300)
    let read = TraceLine(id: "b", title: "Read", target: "docs/rollback.md").icon("globe")
      .status(.done)

    page.expect(screen: "trace summary", state: 0) {
      Trace(variant: .summary, status: .done, lines: [searched, read]).took(12_000)
        .open(false).id("folded")
      Trace(
        variant: .summary, status: .error,
        lines: [
          TraceLine(id: "cmd", title: "Failed", target: "cargo nextest run")
            .icon("terminal").status(.error).took(1_200).detail("exit 101")
            .sources([
              TraceSource(
                title: "Cargo test", href: "https://doc.rust-lang.org/cargo/",
                site: "doc.rust-lang.org")
            ])
        ]
      ).summary("Stopped after 12s · 5 steps").took(12_000).open().id("failed")
      Trace(
        variant: .summary, status: .running,
        lines: [TraceLine(id: "live-step", title: "Planning").status(.pending)]
      ).summary("Working").age(2_000).open().id("live")
    }
    page.expect(screen: "trace summary", state: 1) {
      Trace(variant: .summary, status: .done, lines: [searched, read]).took(12_000)
        .open().id("folded")
    }
  }

  @Test func `a trace as a card, running, settled, failed and queued`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "trace card") {
      Trace(variant: .card, status: .running) {
        Text("The frozen install fails because the lockfile was not updated.").id("prose")
      }.age(4_000).icon("lightbulb").open().sources([Self.pnpm]).id("reasoning")
      Trace(variant: .card, title: "Compared two fixes", status: .done) {
        Text("Pinned the version.").id("settled-prose")
      }.took(4_000).open().id("settled")
      Trace(variant: .card, title: "Reasoning", status: .error) {
        Text("Stopped early.").id("hidden-prose")
      }.open(false).sources([]).id("error-card")
      Trace(variant: .card, status: .pending).summary("Queued").open(false)
        .id("pending-card")
    }
  }

  @Test func `a trace sends the line the user flipped, or the head`() {
    let line = Event.toggle(
      ToggleEvent(surface: "s1", id: "main.0", open: true, item: "diff"))
    let head = Event.toggle(ToggleEvent(surface: "s1", id: "main.0", open: false))
    let trace = Trace<String>().onToggle { "\($0 ?? "head") \($1)" }

    #expect(Self.action(trace, line) == "diff true")
    #expect(Self.action(trace, head) == "head false")
  }

  @Test func `questions as steps, mid-way and on the last step`() throws {
    let page = try RecordedPage("work")
    let environments: [QuestionChoice] = [
      QuestionChoice(value: "deleg", label: "Delegation"),
      QuestionChoice(value: "ask", label: "Typed answer"),
    ]

    page.expect(screen: "questions steps", state: 0) {
      Questions(
        variant: .steps,
        items: [
          Self.direction.required(),
          Question(
            id: "detail", prompt: "What should we try first?",
            choices: [
              QuestionChoice(
                value: "deleg", label: "Delegation", detail: "Hand it to a specialist"),
              QuestionChoice(
                value: "ask", label: "Typed answer", detail: "Shown while the agent waits"
              ),
            ]
          ).description("Choose one, or type your own.")
            .other(.placeholder("Something else…")),
          Question(
            id: "scope", prompt: "Scope",
            choices: [
              QuestionChoice(value: "sdk", label: "SDK API", detail: "Typed builders"),
              QuestionChoice(value: "book", label: "Book page", detail: "Reference docs"),
              "Lua helpers",
            ]
          ).multi().other(.enabled),
        ], step: 1, answers: ["dir": "deleg"], submit: "Submit"
      ) {
        Foreign("input", ["placeholder": "Something else…"]).id("detail.other")
      }.id("plan")
    }
    page.expect(screen: "questions steps", state: 1) {
      Questions(
        variant: .steps,
        items: [
          Self.direction.required(),
          Question(
            id: "detail", prompt: "What should we try first?", choices: environments
          ).other(.placeholder("Something else…")),
          Question(
            id: "scope", prompt: "Scope",
            choices: [
              QuestionChoice(value: "sdk", label: "SDK API"),
              QuestionChoice(value: "book", label: "Book page"), "Lua helpers",
            ]
          ).multi().required(),
        ], step: 2,
        answers: ["dir": "deleg", "detail": "Sidebar mockup", "scope": ["sdk", "book"]],
        submit: "Submit"
      ) {
        Foreign("input", ["text": "Sidebar mockup", "cursor": 14]).id("detail.other")
      }.id("plan")
    }
  }

  @Test func `questions inline, a pick and a required multi pick`() throws {
    let page = try RecordedPage("work")
    let pick = Question(
      id: "pick", prompt: "Which environment?",
      choices: [
        QuestionChoice(value: "dev", label: "Dev"),
        QuestionChoice(value: "prod", label: "Prod"),
      ]
    ).other(.placeholder("Other…"))

    page.expect(screen: "questions inline", state: 0) {
      Questions(
        variant: .inline, items: [pick], answers: ["pick": "dev"],
        hint: "Pick one, or type an answer"
      ) {
        Foreign("input", ["placeholder": "Other…"]).id("pick.other")
      }.id("quick")
      Questions(
        variant: .inline,
        items: [
          Question(
            id: "checks", prompt: "Which checks?", choices: ["lint", "test", "build"]
          )
          .multi().required()
        ], answers: ["checks": ["lint", "build"]]
      ).id("multi")
    }
    page.expect(screen: "questions inline", state: 1) {
      Questions(variant: .inline, items: [pick], answers: ["pick": "prod"]) {
        Foreign("input", ["placeholder": "Other…"]).id("pick.other")
      }.id("quick")
    }
  }

  @Test func `questions as a list, answered ones folded`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "questions list") {
      Questions(
        variant: .list,
        items: [
          Question(
            id: "direction", prompt: "Direction",
            choices: [
              QuestionChoice(value: "deleg", label: "Delegation"),
              QuestionChoice(value: "ask", label: "Typed answer"),
            ]),
          Question(
            id: "detail", prompt: "How long should it be?",
            choices: [
              QuestionChoice(value: "flow", label: "Full walkthrough"),
              QuestionChoice(value: "sketch", label: "Sketch"),
            ]
          ).description("Choose one, or type your own.")
            .other(.placeholder("Describe it…")),
          Question(id: "scope", prompt: "Scope", choices: ["SDK", "Book", "Tests"])
            .multi(),
          Question(
            id: "deadline", prompt: "Deadline",
            choices: [QuestionChoice(value: "week", label: "This week")]
          ).required().other(.enabled),
        ], step: 1, answers: ["direction": "deleg", "detail": "Full walkthrough"],
        submit: "Submit"
      ) {
        Foreign("input", ["placeholder": "Describe it…"]).id("detail.other")
      }.id("survey")
    }
  }

  @Test func `a questionnaire sends answers, steps, submits and list picks`() {
    let change = Event.change(
      ChangeEvent(
        surface: "s1", id: "main.0", value: ["lint", "build"], item: "checks"))
    let next = Event.action(
      ActionEvent(surface: "s1", id: "main.0", act: "next", item: "dir"))
    let skip = Event.action(
      ActionEvent(surface: "s1", id: "main.0", act: "skip", item: "q2"))
    let submit = Event.action(
      ActionEvent(
        surface: "s1", id: "main.0", act: "submit",
        value: ["dir": "deleg", "scope": ["sdk"]]))
    let pick = Event.select(ItemEvent(surface: "s1", id: "main.0", item: "scope"))
    let questions = Questions<String>()
      .onChange { "\($0) \($1)" }.onNext { "next \($0)" }.onSkip { "skip \($0)" }
      .onBack { "back \($0)" }
      .onSubmit { "submit \($0["dir"] == "deleg") \($0["scope"] == ["sdk"])" }
      .onSelect { "open \($0)" }

    #expect(Self.action(questions, change) == "checks many([\"lint\", \"build\"])")
    #expect(Self.action(questions, next) == "next dir")
    #expect(Self.action(questions, skip) == "skip q2")
    #expect(Self.action(questions, pick) == "open scope")
    #expect(
      Self.action(questions, submit) == "submit true true")
  }

  @Test func `a settings page with every kind of control, then another page`() throws {
    let page = try RecordedPage("work")
    let environments = [
      PrefsOption("dev", label: "Dev", detail: "Local targets"),
      PrefsOption("staging", label: "Staging"), PrefsOption("prod", label: "Prod"),
    ]

    page.expect(screen: "prefs", state: 0) {
      Prefs(
        title: "Release settings",
        pages: [
          Self.general, Self.targets.changed(2),
          PrefsPage("keys", label: "Shortcuts", group: "Help", icon: "keyboard")
            .disabled("Needs a plan"),
        ], page: "general", lead: "Pick the target for each push.",
        sections: [
          PrefsSection(
            id: "run", title: "Runs", page: "general",
            rows: [
              PrefsRow("auto", label: "Release on merge", control: .switch(on: true))
                .hint("Each merge to main starts a release."),
              PrefsRow(
                "env", label: "Environment",
                control: .choice(value: "prod", options: environments, style: .segmented)
              ).changed().defaultLabel("Dev"),
              PrefsRow(
                "region", label: "Region",
                control: .choice(
                  value: "eu-west-1",
                  options: [
                    PrefsOption("eu-west-1", label: "eu-west-1", detail: "Ireland"),
                    PrefsOption("us-east-1", label: "us-east-1", detail: "Virginia"),
                  ], style: .menu
                ).mono()
              ).warning("eu-west-1 is nearly at capacity"),
              PrefsRow(
                "theme", label: "Theme",
                control: .choice(
                  value: "dark",
                  options: [
                    PrefsOption("dark", label: "Dark"),
                    PrefsOption("light", label: "Light"),
                  ], style: .auto)),
              PrefsRow(
                "jobs", label: "Concurrent jobs",
                control: .number(value: 4, min: 1, max: 8, step: 1)),
              PrefsRow(
                "retention", label: "Keep logs",
                control: .number(
                  value: 2, min: 0, max: 3, step: 1,
                  labels: [0: "Never", 1: "One week", 2: "One month", 3: "Forever"])),
              PrefsRow(
                "bytes", label: "Cache size",
                control: .number(value: 512, min: 0, max: 4_096, step: 128, unit: "MB")
              ).disabled("Managed by your admin"),
              PrefsRow(
                "token", label: "API token",
                control: .text(value: "sk-live-4f9a2c", placeholder: "Not set").secret()),
              PrefsRow(
                "host", label: "Host",
                control: .text(value: "deploy.example.com").mono()),
              PrefsRow(
                "notify", label: "Notify",
                control: .multi(
                  values: ["slack", "email"],
                  options: [
                    PrefsOption("slack", label: "Slack"),
                    PrefsOption("email", label: "Email"),
                    PrefsOption("pager", label: "Pager"),
                  ])),
              PrefsRow(
                "order", label: "Check order",
                control: .multi(
                  values: ["lint", "test"],
                  options: [
                    PrefsOption("lint", label: "Lint"),
                    PrefsOption("test", label: "Test"),
                    PrefsOption("build", label: "Build"),
                  ]
                ).ordered()
              ).hint("Drag to reorder."),
              PrefsRow(
                "shortcut", label: "Open settings",
                control: .keys([["cmd", ","], ["shift", "p"]])),
              PrefsRow(
                "logs", label: "Purge logs",
                control: .action(act: "clear-logs", label: "Clear")
              ).hint("Removes the logs of completed runs."),
            ])
        ], focus: "env"
      ) {
        Text("Saved 14:02").role("omp.prefs.preview.status").id("status")
        Text("Editor placeholder").role("omp.prefs.editor").id("editor")
      }.id("settings")
    }
    page.expect(screen: "prefs", state: 1) {
      Prefs(
        title: "Release settings", pages: [Self.general, Self.targets.changed(2)],
        page: "targets",
        sections: [
          PrefsSection(
            id: "targets", title: "Targets",
            rows: [
              PrefsRow(
                "env", label: "Environment",
                control: .choice(
                  value: "prod",
                  options: [
                    PrefsOption("dev", label: "Dev"), PrefsOption("prod", label: "Prod"),
                  ],
                  style: .menu)
              ).changed().defaultLabel("Dev")
            ])
        ]
      ).id("settings")
    }
  }

  @Test func `a settings page showing search results`() throws {
    let page = try RecordedPage("work")

    page.expect(screen: "prefs search") {
      Prefs(
        title: "Settings", pages: [Self.general],
        sections: [
          PrefsSection(
            id: "auth", title: "Credentials", page: "general",
            rows: [
              PrefsRow(
                "token", label: "API token",
                control: .text(value: "", placeholder: "Not set").secret()
              ).hint("Stored in the keychain.")
            ])
        ], query: "token", cursor: 5
      ).id("search")
    }
  }

  @Test func `a settings page editing a text row, then a choice row`() throws {
    let page = try RecordedPage("work")
    let general = PrefsPage("general", label: "General", icon: "sliders")
    let region = PrefsRow(
      "region", label: "Region",
      control: .choice(
        value: "us-east-1",
        options: [
          PrefsOption("eu-west-1", label: "eu-west-1"),
          PrefsOption("us-east-1", label: "us-east-1"),
        ], style: .menu))

    page.expect(screen: "prefs editing", state: 0) {
      Prefs(
        title: "Settings", pages: [general], page: "general",
        sections: [
          PrefsSection(
            id: "net", title: "Network",
            rows: [
              PrefsRow(
                "host", label: "Host",
                control: .text(value: "deploy.example.com").mono()),
              region,
            ])
        ], editing: PrefsEditing(row: "host", draft: "deploy.acme.io", cursor: 4)
      ).id("editing")
    }
    page.expect(screen: "prefs editing", state: 1) {
      Prefs(
        title: "Settings", pages: [general], page: "general",
        sections: [PrefsSection(id: "net", title: "Network", rows: [region])],
        editing: PrefsEditing(row: "region", option: "eu-west-1")
      ).id("editing")
    }
  }

  @Test func `a settings page sends pages, closes, changes, clicks and previews`() {
    func act(_ name: String, value: JSONValue? = nil) -> Event {
      .action(ActionEvent(surface: "s1", id: "main.0", act: name, value: value))
    }
    func change(_ value: JSONValue) -> Event {
      .change(ChangeEvent(surface: "s1", id: "main.0", value: value, item: "row"))
    }
    func pointer(_ item: String) -> Event {
      .select(ItemEvent(surface: "s1", id: "main.0", item: .string(item)))
    }
    let prefs = Prefs<String>()
      .onPage { "page \($0)" }.onClose { "close \($0 ?? "-")" }
      .onChange { "\($0) \($1)" }
      .onActivate { "activate \($0)" }
      .onSelect { "\($0)" }

    #expect(Self.action(prefs, act("page", value: "targets")) == "page targets")
    #expect(Self.action(prefs, act("close")) == "close -")
    #expect(Self.action(prefs, act("close", value: "region")) == "close region")
    #expect(Self.action(prefs, change(.null)) == "row reset")
    #expect(Self.action(prefs, change(true)) == "row on(true)")
    #expect(Self.action(prefs, change(["a", "b"])) == "row values([\"a\", \"b\"])")
    #expect(Self.action(prefs, change(3)) == "row number(3.0)")
    #expect(
      Self.action(
        prefs, Event.activate(ItemEvent(surface: "s1", id: "main.0", item: "host")))
        == "activate host")
    #expect(Self.action(prefs, pointer("env")) == "row(\"env\")")
    #expect(
      Self.action(prefs, pointer("region=eu-west-1"))
        == "option(row: \"region\", value: \"eu-west-1\")")
  }

  @Test func `a checklist's hud pill sends its action, and a suggestion its id`() {
    let hud = Event.activate(ItemEvent(surface: "s1", id: "main.0", item: "hud"))
    let lint = Event.activate(ItemEvent(surface: "s1", id: "main.0", item: "lint"))

    #expect(Self.action(Checklist<String>(phases: []).onActivate("open"), hud) == "open")
    #expect(
      Self.action(
        Suggestions<String>([SuggestionsItem("Fix lint", id: "lint")])
          .onActivate { "ask \($0)" }, lint) == "ask lint")
  }
}

extension WorkPageTests {
  @Test func `a stepper writes whole numbers as integers and fractions as numbers`() {
    let whole = PrefsControl.number(value: 2, min: 0, max: 3, step: 1)
    let fractional = PrefsControl.number(
      value: 0.7, min: 0, max: 2, step: 0.1,
      labels: [0: "Off", 0.5: "Balanced", 2: "Hot"])

    #expect(whole.json == ["k": "number", "value": 2, "min": 0, "max": 3, "step": 1])
    #expect(
      fractional.json == [
        "k": "number", "value": .number(0.7), "min": 0, "max": 2, "step": .number(0.1),
        "labels": ["0": "Off", "0.5": "Balanced", "2": "Hot"],
      ])
  }

  @Test func `a trace's summary, target and detail take plain strings or spans`() {
    let plain = Trace<String>().summary("Queued")
    let styled = Trace<String>().summary([TextSpan("Worked ", .muted), TextSpan("4s")])
    let line = TraceLine(id: "a", title: "Read", target: "a.swift").detail("12 lines")
    let spans = TraceLine(target: TextSpan("a.swift", .muted))
      .detail([TextSpan("12", .strong), TextSpan(" lines")])

    #expect(plain.anyElement.props["summary"] == "Queued")
    guard case .array(let runs)? = styled.anyElement.props["summary"] else {
      Issue.record("spans are sent as a list")
      return
    }
    #expect(runs.count == 2)
    #expect(
      line.json == [
        "id": "a", "title": "Read", "target": "a.swift", "detail": "12 lines",
      ])
    guard case .object(let fields) = spans.json else {
      Issue.record("a line is an object")
      return
    }
    #expect(fields["target"] != "a.swift")
    #expect(fields["detail"] != "12 lines")
    #expect(fields["target"] != nil)
  }

  @Test func `a tool and a checklist need neither a title nor phases`() {
    #expect(Tool<String>("bash").anyElement.props["title"] == nil)
    #expect(Checklist<String>().anyElement.props["phases"] == nil)
  }
}
