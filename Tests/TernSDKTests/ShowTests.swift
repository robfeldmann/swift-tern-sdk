#if os(macOS) || os(Linux) || os(Windows)
  import CustomDump
  import TernCore
  import TernSDKTesting
  import TernWire
  import Testing

  @testable import TernSDK

  /// `show`'s shared code over a scripted terminal and a manual clock: the one static
  /// surface it writes in Tern, and the plain text or fallback it writes where there is
  /// no Tern.
  @Suite(.timeLimit(.minutes(1)))
  struct ShowTests {
    /// The configuration `show` is given here.
    static let configuration = ProgramSession.Configuration(
      hello: HelloQuery(versions: [1], app: "show"))

    /// A card with a line of text, over a rule, whose plain text depends on the width.
    static var page: Page<Never> {
      Page(
        main: Col {
          Card("Deploy") { Text("ok") }
          Rule()
        })
    }

    /// The start of the close of a surface, `x`.
    static let close = Array("\u{1B}_tsp;x;".utf8)

    /// `show` of `page` over `terminal`, which it opens at most once, in `environment`,
    /// as a terminal when `isTerminal` says so, with `tmux` and standard output
    /// `columns` wide; what it wrote to standard output.
    static func show<Action>(
      _ page: Page<Action>, stylesheet: String? = nil, fallback: String? = nil,
      over terminal: consuming ScriptedTerminal, environment: [String: String] = [:],
      isTerminal: Bool = true, tmux: @escaping ([String]) -> String? = { _ in nil },
      columns: Int? = nil
    ) async throws(SessionError) -> String {
      let clock = terminal.clock
      var held: ScriptedTerminal? = terminal
      var output = ""
      try await TernSDK.show(
        page, stylesheet: stylesheet, fallback: fallback, configuration: configuration,
        environment: environment, isTerminal: { isTerminal }, tmux: tmux,
        terminal: { () throws(TerminalError) -> ScriptedTerminal in
          guard let taken = held.take() else {
            throw .notATerminal
          }
          return taken
        }, clock: clock, columns: { columns }, output: { output += $0 })
      return output
    }

    /// Compiled and never run: the public `show` and `plain` take a kind whose `Action`
    /// nothing names, and one whose action is a type of the program's, so an ambiguity
    /// between their overloads, or an `Action` they cannot infer, fails the build.
    static func callsThePublicFormsWithAndWithoutActions() async throws(SessionError) {
      try await TernSDK.show(Badge("deployed"))
      try await TernSDK.show(Button<SessionLoop.Action>("Go").onClick(.go))
      _ = plain(Badge("deployed"), columns: 80)
      _ = plain(Button<SessionLoop.Action>("Go").onClick(.go), columns: 80)
    }

    /// The messages `entries` wrote, one per line, with the escape character written
    /// `ESC`.
    static func messages(_ entries: [ScriptedTerminal.Log.Entry]) -> [String] {
      SessionLoop.written(entries)
        .split(separator: "\u{1B}\\")
        .map { String($0).replacing("\u{1B}", with: "ESC") }
    }

    // MARK: Tern answers

    @Test
    func `in Tern it writes a flow surface that does not listen, its sheet, a frame, x`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let log = terminal.log
      let output = try await Self.show(
        Self.page, stylesheet: ".card{}", fallback: "unused", over: terminal)
      expectNoDifference(
        Self.messages(log.entries),
        [
          #"ESC_tsp;q;{"app":"show","q":"hello","v":[1]}"#,
          #"ESC[cESC_tsp;o;{"id":"s1","listen":false,"mode":"flow"}"#,
          #"ESC_tsp;s;{"css":".card{}","name":"main","sf":"s1"}"#,
          #"ESC_tsp;f;{"ops":[["add","main","s1",null,{"c":[{"c":[{"id":"main.0.0","k":"text","#
            + #""p":{"text":"ok"}}],"id":"main.0","k":"card","p":{"head":"Deploy"}},"#
            + #"{"id":"main.1","k":"rule"}],"id":"main","k":"col"}]],"s":1,"sf":"s1"}"#,
          #"ESC_tsp;x;{"id":"s1","keep":true}"#,
        ])
      #expect(output.isEmpty)
      #expect(log.entries.last == .restored)
    }

    /// The frames `show` of a bare `element` with no actions writes in Tern, over the
    /// internal form of the overload for such an element.
    static func framesOfShowing(_ element: some Element<Never>) async throws -> [String] {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let log = terminal.log
      let clock = terminal.clock
      var held: ScriptedTerminal? = terminal
      try await TernSDK.show(
        element, stylesheet: nil, fallback: nil, configuration: configuration,
        environment: [:], isTerminal: { true }, tmux: { _ in nil },
        terminal: { () throws(TerminalError) -> ScriptedTerminal in
          guard let taken = held.take() else {
            throw .notATerminal
          }
          return taken
        }, clock: clock, columns: { nil }, output: { _ in })
      return Self.messages(log.entries).filter { $0.hasPrefix("ESC_tsp;f;") }
    }

    /// The frames `show` of a bare `element` writes in Tern, over the internal form of the
    /// overload for any element.
    static func framesOfShowing(_ element: some Element) async throws -> [String] {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let log = terminal.log
      let clock = terminal.clock
      var held: ScriptedTerminal? = terminal
      try await TernSDK.show(
        element, stylesheet: nil, fallback: nil, configuration: configuration,
        environment: [:], isTerminal: { true }, tmux: { _ in nil },
        terminal: { () throws(TerminalError) -> ScriptedTerminal in
          guard let taken = held.take() else {
            throw .notATerminal
          }
          return taken
        }, clock: clock, columns: { nil }, output: { _ in })
      return Self.messages(log.entries).filter { $0.hasPrefix("ESC_tsp;f;") }
    }

    @Test
    func `a bare badge is the one child of the col that roots main`() async throws {
      let frames = try await Self.framesOfShowing(Badge("deployed"))
      expectNoDifference(
        frames,
        [
          #"ESC_tsp;f;{"ops":[["add","main","s1",null,{"c":[{"id":"main.0","k":"badge","#
            + #""p":{"text":"deployed"}}],"id":"main","k":"col"}]],"s":1,"sf":"s1"}"#
        ])
    }

    @Test
    func `a bare element with actions is the one child of the col that roots main`()
      async throws
    {
      let frames = try await Self.framesOfShowing(
        Button<SessionLoop.Action>("Go").onClick(.go))
      expectNoDifference(
        frames,
        [
          #"ESC_tsp;f;{"ops":[["add","main","s1",null,{"c":[{"id":"main.0","k":"button","#
            + #""p":{"actions":{"click":"click"},"text":"Go"}}],"id":"main","k":"col"}]],"#
            + #""s":1,"sf":"s1"}"#
        ])
    }

    @Test
    func `a bare card keeps its head and its children under main.0 of a col`()
      async throws
    {
      let card = Card<Never>("Deploy") { Text("ok") }
      let frames = try await Self.framesOfShowing(card)
      expectNoDifference(
        frames,
        [
          #"ESC_tsp;f;{"ops":[["add","main","s1",null,{"c":[{"c":[{"id":"main.0.0","#
            + #""k":"text","p":{"text":"ok"}}],"id":"main.0","k":"card","#
            + #""p":{"head":"Deploy"}}],"id":"main","k":"col"}]],"s":1,"sf":"s1"}"#
        ])
    }

    @Test func `a keyed bare element is main.key under the col`() async throws {
      let frames = try await Self.framesOfShowing(Badge("deployed").id("b"))
      expectNoDifference(
        frames,
        [
          #"ESC_tsp;f;{"ops":[["add","main","s1",null,{"c":[{"id":"main.b","k":"badge","#
            + #""p":{"key":"b","text":"deployed"}}],"id":"main","k":"col"}]],"s":1,"sf":"s1"}"#
        ])
    }

    @Test func `plain of a bare element lowers to a col holding it as main.0`() {
      let root = Badge<Never>("deployed").mainRoot()
      #expect(root.id == "main")
      #expect(root.kind == .col)
      #expect(root.children.map(\.id) == ["main.0"])
      #expect(root.children.map { $0.kind.rawValue } == ["badge"])
    }

    @Test func `a page that names its main roots the region in that element`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let log = terminal.log
      _ = try await Self.show(
        Page(main: Card<Never>("Deploy") { Text("ok") }), over: terminal)
      expectNoDifference(
        Self.messages(log.entries).filter { $0.hasPrefix("ESC_tsp;f;") },
        [
          #"ESC_tsp;f;{"ops":[["add","main","s1",null,{"c":[{"id":"main.0","k":"text","#
            + #""p":{"text":"ok"}}],"id":"main","k":"card","p":{"head":"Deploy"}}]],"#
            + #""s":1,"sf":"s1"}"#
        ])
    }

    @Test func `two siblings of one id throw, and the session still ends`() async throws {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let log = terminal.log
      let page = Page<Never>(
        main: Col {
          Text("a").id("x")
          Text("b").id("x")
        })
      do {
        _ = try await Self.show(page, over: terminal)
        Issue.record("shown")
      } catch {
        #expect(error == .session(.view(.duplicateID(parent: "main", key: "x"))))
      }
      expectNoDifference(
        Self.messages(log.entries),
        [
          #"ESC_tsp;q;{"app":"show","q":"hello","v":[1]}"#,
          #"ESC[cESC_tsp;o;{"id":"s1","listen":false,"mode":"flow"}"#,
          #"ESC_tsp;x;{"id":"s1","keep":true}"#,
        ])
      #expect(log.entries.last == .restored)
    }

    @Test func `a close whose x is refused throws the terminal's error`() async throws {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())], refusing: [Self.close])
      let log = terminal.log
      do {
        _ = try await Self.show(Self.page, over: terminal)
        Issue.record("shown")
      } catch {
        #expect(error == .terminal(.system(.write, code: 5)))
      }
      #expect(log.entries.last == .restored)
    }

    @Test func `the page's error wins over a refused x`() async throws {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())], refusing: [Self.close])
      let log = terminal.log
      let page = Page<Never>(
        main: Col {
          Text("a").id("x")
          Text("b").id("x")
        })
      do {
        _ = try await Self.show(page, over: terminal)
        Issue.record("shown")
      } catch {
        #expect(error == .session(.view(.duplicateID(parent: "main", key: "x"))))
      }
      #expect(log.entries.last == .restored)
    }

    // MARK: No Tern

    @Test func `inside tmux, with no terminal it runs no tmux and writes the plain text`()
      async throws
    {
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [.bytes(SessionLoop.hello())])
      let log = terminal.log
      var ran: [[String]] = []
      let output = try await Self.show(
        Self.page, over: terminal,
        environment: ["TMUX": "/tmp/tmux-1/default,1,0", "TMUX_PANE": "%3"],
        isTerminal: false,
        tmux: {
          ran.append($0)
          return "1\n"
        }, columns: 4)
      expectNoDifference(output, "Deploy\n  ok\n----\n")
      #expect(ran.isEmpty)
      #expect(log.written.isEmpty)
    }

    @Test func `with no answer it writes the page's plain text at the output's width`()
      async throws
    {
      let output = try await Self.show(Self.page, over: ScriptedTerminal(), columns: 10)
      expectNoDifference(output, "Deploy\n  ok\n----------\n")
    }

    @Test func `with no answer and no width it writes the plain text 80 columns wide`()
      async throws
    {
      let output = try await Self.show(Self.page, over: ScriptedTerminal())
      expectNoDifference(
        output, "Deploy\n  ok\n" + String(repeating: "-", count: 80) + "\n")
    }

    @Test
    func `outside Tern it writes the plain text, or the fallback, ended by a newline`()
      async throws
    {
      var written: [String] = []
      for fallback in [nil, "plain", "done\n", ""] {
        let terminal = ScriptedTerminal()
        let log = terminal.log
        written.append(
          try await Self.show(
            Self.page, fallback: fallback, over: terminal, environment: ["TERN_TSP": "0"],
            columns: 4))
        #expect(log.written.isEmpty)
      }
      expectNoDifference(written, ["Deploy\n  ok\n----\n", "plain\n", "done\n", "\n"])
    }

    @Test
    func `outside Tern a badge's page and then a card are written one after another`()
      async throws
    {
      let badge = Page<Never>(main: Badge("deployed").tone(.success))
      let card = Card<Never>("cargo test") { Md("All **42** tests pass.") }
        .status(.done)
      let environment = ["TERN_TSP": "0"]
      let written: [String] = [
        try await Self.show(badge, over: ScriptedTerminal(), environment: environment),
        try await Self.show(
          Page(main: card), over: ScriptedTerminal(), environment: environment),
      ]
      expectNoDifference(
        written, ["[deployed]\n", "cargo test (done)\n  All **42** tests pass.\n"])
    }

    @Test
    func `outside Tern a done card of pairs is written as its head and aligned pairs`()
      async throws
    {
      let card = Card<Never>("Deploy") {
        KV([KVItem("service", "api"), KVItem("region", "eu-west-1")])
      }
      .status(.done)
      let output = try await Self.show(
        Page(main: card), over: ScriptedTerminal(), environment: ["TERN_TSP": "0"])
      expectNoDifference(output, "Deploy (done)\n  service  api\n  region   eu-west-1\n")
    }
  }
#endif
