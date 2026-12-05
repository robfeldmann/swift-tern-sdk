import TernCore
import TernWire
import Testing

@testable import TernSDK

extension KindCoverage {
  /// The work page's kinds: each written kind's sample, and the kinds not written yet.
  static var work: PageKinds {
    PageKinds(
      unwritten: [
        "agent", "message", "prefs", "questions", "stacktrace", "tool", "trace",
      ]
    ) {
      Checklist(phases: [])
      Suggestions([])
      Block("ls") {}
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
              "Explain the crash", id: "explain-c", detail: "The lookup returned nothing"),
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
              "NAMESPACE  NAME       READY\nacme       api-1      1/1\nacme       api-2      0/1",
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

  /// The action the first child of a column holding `element` sends for `event`.
  static func action(_ element: some Element<String>, _ event: Event) -> String? {
    Page(main: Col { element }).render().action(
      for: RoutedEvent(surface: nil, node: "main.0", event: event))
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
