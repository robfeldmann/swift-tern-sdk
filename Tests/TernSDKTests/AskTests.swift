#if os(macOS) || os(Linux) || os(Windows)
  import CustomDump
  import TernCore
  import TernSDKTesting
  import TernWire
  import Testing

  @testable import TernSDK

  /// `ask` over a scripted terminal and a manual clock: the form it opens, the submit it
  /// returns with the action its handler made, the keys that cancel it, the `unsupported`
  /// it returns where there is no Tern, and the session it closes on every path.
  @Suite(.timeLimit(.minutes(1)))
  struct AskTests {
    typealias Action = SessionLoop.Action

    static let query = Array("\u{1B}_tsp;q;".utf8)
    static let frame = Array("\u{1B}_tsp;f;".utf8)

    /// A form with a checkbox whose change is `.notify` and a button that submits.
    static var form: Page<Action> {
      Page<Action>(
        main: TernSDK.form {
          input(type: .checkbox, name: "notify", value: "on").id("notify")
            .onChange { .notify($0) }
          button { "Create" }.id("go").gestures(click: "submit")
        })
    }

    /// A terminal that answers the `hello` query as Tern does and, once the form's first
    /// frame is written, plays `steps`, so its events reach an open surface. It refuses
    /// once each write that begins with one of `refusing`; with `wakes`, its input never
    /// ends on its own after the steps.
    static func terminal(
      _ steps: [ScriptedTerminal.Step], refusing: [[UInt8]] = [], wakes: Bool = false
    ) -> ScriptedTerminal {
      var answered = false
      var drawn = false
      return ScriptedTerminal(refusing: refusing, wakes: wakes) { bytes in
        if !answered, bytes.starts(with: query) {
          answered = true
          return [.bytes(SessionLoop.hello())]
        }
        if !drawn, bytes.starts(with: frame) {
          drawn = true
          return steps
        }
        return []
      }
    }

    /// The steps of the events `bodies`.
    static func events(_ bodies: String...) -> [ScriptedTerminal.Step] {
      bodies.map { .bytes(SessionLoop.event($0)) }
    }

    /// `ask` over `terminal`, which it opens once, in `environment`.
    static func asking(
      _ page: Page<Action>, on terminal: consuming ScriptedTerminal,
      font: SurfaceFont? = nil, stylesheet: String? = nil,
      environment: [String: String] = [:],
      update: (Action) -> Page<Action>? = { _ in nil }
    ) async throws(SessionError) -> Answer<Action> {
      let clock = terminal.clock
      var held: ScriptedTerminal? = terminal
      return try await ask(
        page, submit: "submit", font: font, stylesheet: stylesheet, update: update,
        configuration: SessionLoop.configuration, environment: environment,
        isTerminal: { true }, tmux: { _ in nil },
        terminal: { () throws(TerminalError) -> ScriptedTerminal in
          guard let taken = held.take() else {
            throw .notATerminal
          }
          return taken
        }, clock: clock, modes: [.bracketedPaste, .kittyKeyboard])
    }

    /// The protocol's messages `log` wrote after the `hello` query, each as its verb and
    /// body.
    static func messages(_ log: ScriptedTerminal.Log) -> [String] {
      let text = SessionLoop.written(log.entries)
      return text.split(separator: "\u{1B}_tsp;").dropFirst().compactMap { piece in
        guard let end = piece.firstRange(of: "\u{1B}\\") else {
          return nil
        }
        let message = String(piece[..<end.lowerBound])
        return message.hasPrefix("q;") ? nil : message
      }
    }

    // MARK: Submitted

    @Test func `ask returns the submit action with its values, after the events before`()
      async throws
    {
      let terminal = Self.terminal(
        Self.events(
          #"{"ev":"change","sf":"s1","id":"main.notify","value":"on","checked":true}"#,
          #"{"ev":"action","sf":"s1","id":"main.go","act":"cancel"}"#,
          #"{"ev":"action","sf":"s2","id":"main.go","act":"submit"}"#,
          #"{"ev":"action","sf":"s1","id":"main.go","act":"submit","values":{"size":"l","notify":true,"tags":["a"]}}"#
        ))
      let log = terminal.log
      var updates: [Action] = []

      let answer = try await Self.asking(
        Self.form, on: terminal, font: .sans, stylesheet: ".a{}"
      ) { action in
        updates.append(action)
        return nil
      }

      expectNoDifference(
        answer,
        .submitted(
          ActionEvent(
            surface: "s1", id: "main.go", act: "submit",
            values: ["size": "l", "notify": true, "tags": ["a"]]),
          action: nil))
      #expect(updates == [.notify(true)])
      expectNoDifference(
        Self.messages(log),
        [
          #"o;{"font":"sans","id":"s1","mode":"flow"}"#,
          #"s;{"css":".a{}","name":"main","sf":"s1"}"#,
          #"f;{"ops":[["add","main","s1",null,{"c":[{"id":"main.notify","k":"el","p":{"key":"notify","name":"notify","tag":"input","type":"checkbox","value":"on"}},{"id":"main.go","k":"el","p":{"actions":{"click":"submit"},"key":"go","tag":"button","text":"Create"}}],"id":"main","k":"el","p":{"tag":"form"}}]],"s":1,"sf":"s1"}"#,
          #"x;{"id":"s1","keep":true}"#,
        ])
      #expect(log.entries.last == .restored)
    }

    @Test(arguments: [false, true])
    func `a handled submit is returned after its handler ran and its page is drawn`(
      byAction: Bool
    ) async throws {
      let button: El<Action> = TernSDK.button { "Submit" }.gestures(click: "submit")
      let page = Page<Action>(
        main: byAction ? button.onAction("submit", action: .go) : button.onClick(.go))
      let terminal = Self.terminal(
        Self.events(
          #"{"ev":"action","sf":"s1","id":"main","act":"submit","values":{"size":"m"}}"#))
      let log = terminal.log
      var updates: [Action] = []

      let answer = try await Self.asking(page, on: terminal) { action in
        updates.append(action)
        return Page(main: Text<Action>("Submitted"))
      }

      expectNoDifference(
        answer,
        .submitted(
          ActionEvent(surface: "s1", id: "main", act: "submit", values: ["size": "m"]),
          action: .go))
      #expect(updates == [.go])
      let messages = Self.messages(log)
      #expect(messages.count == 4)
      #expect(messages.dropLast().last?.contains(#""text":"Submitted""#) == true)
      #expect(messages.last == #"x;{"id":"s1","keep":true}"#)
      #expect(log.entries.last == .restored)
    }

    @Test func `the documented form returns the values it was submitted with`()
      async throws
    {
      let page = Page<Action>(
        main: TernSDK.form {
          label {
            input(type: .checkbox, name: "notify", value: "on")
            span { "Notify me" }
          }
          button { "OK" }.gestures(click: "submit")
        })
      let terminal = Self.terminal(
        Self.events(
          #"{"ev":"action","sf":"s1","id":"main.1","act":"submit","values":{"notify":"on"}}"#
        ))

      let answer = try await Self.asking(page, on: terminal)

      guard case .submitted(let event, action: nil) = answer else {
        Issue.record("not submitted: \(answer)")
        return
      }
      #expect(event.values["notify"] == "on")
    }

    // MARK: Cancelled

    @Test(arguments: ["\u{1B}", "\u{1B}[27u", "\u{03}", "\u{1B}[99;5u", "\u{04}"])
    func `Escape, Control-C and Control-D cancel the form, which stays on screen`(
      key: String
    ) async throws {
      let terminal = Self.terminal(
        [.bytes(Array(key.utf8)), .quiet]
          + Self.events(#"{"ev":"action","sf":"s1","id":"main.go","act":"submit"}"#))
      let log = terminal.log

      let answer = try await Self.asking(Self.form, on: terminal)

      #expect(answer == .cancelled)
      #expect(Self.messages(log).last == #"x;{"id":"s1","keep":true}"#)
      #expect(log.entries.last == .restored)
    }

    @Test func `the terminal closing the form cancels it, and another surface's not`()
      async throws
    {
      let gone = Self.terminal(
        Self.events(#"{"ev":"gone","sf":"s1","ids":["s1"]}"#), wakes: true)
      let log = gone.log
      let other = Self.terminal(
        Self.events(
          #"{"ev":"gone","sf":"s2","ids":["s2"]}"#,
          #"{"ev":"action","sf":"s1","id":"main.go","act":"submit"}"#))

      let answer = try await Self.asking(Self.form, on: gone)
      let submitted = try await Self.asking(Self.form, on: other)

      #expect(answer == .cancelled)
      #expect(log.entries.last == .restored)
      expectNoDifference(
        submitted,
        .submitted(ActionEvent(surface: "s1", id: "main.go", act: "submit"), action: nil))
    }

    @Test(arguments: [false, true])
    func `the input ending, or a failed read, cancels the form`(
      failing: Bool
    ) async throws {
      let terminal = Self.terminal(
        [failing ? .failure(.system(.read, code: 5)) : .closed], wakes: true)
      let log = terminal.log

      let answer = try await Self.asking(Self.form, on: terminal)

      #expect(answer == .cancelled)
      #expect(Self.messages(log).last == #"x;{"id":"s1","keep":true}"#)
      #expect(log.entries.last == .restored)
    }

    // MARK: Unsupported and errors

    @Test(arguments: [false, true])
    func `without Tern ask is unsupported, with nothing drawn`(
      optedOut: Bool
    ) async throws {
      let terminal = optedOut ? Self.terminal([]) : ScriptedTerminal()
      let log = terminal.log

      let answer = try await Self.asking(
        Self.form, on: terminal, environment: optedOut ? ["TERN_TSP": "0"] : [:])

      #expect(answer == .unsupported)
      #expect(Self.messages(log).isEmpty)
    }

    @Test func `a refused write throws its error, with the session closed`()
      async throws
    {
      let terminal = ScriptedTerminal(refusing: [Array("\u{1B}_tsp;s;".utf8)]) { bytes in
        bytes.starts(with: Self.query) ? [.bytes(SessionLoop.hello())] : []
      }
      let log = terminal.log
      do {
        _ = try await Self.asking(Self.form, on: terminal, stylesheet: ".a{}")
        Issue.record("answered")
      } catch {
        #expect(error == .terminal(.system(.write, code: 5)))
      }
      #expect(Self.messages(log).last == #"x;{"id":"s1","keep":true}"#)
      #expect(log.entries.last == .restored)
    }

    @Test func `the form's error is thrown when the close fails too`() async throws {
      let page = Page<Action>(
        main: TernSDK.form {
          button { "A" }.id("same")
          button { "B" }.id("same")
        })
      let terminal = Self.terminal(
        [], refusing: [Array("\u{1B}_tsp;x;".utf8)], wakes: true)
      let log = terminal.log
      do {
        _ = try await Self.asking(page, on: terminal)
        Issue.record("answered")
      } catch {
        guard case .session = error else {
          Issue.record("threw \(error)")
          return
        }
      }
      #expect(log.entries.contains { if case .refused = $0 { true } else { false } })
      let resets = TerminalModes([.bracketedPaste, .kittyKeyboard]).resets
      #expect(log.entries.contains(.wrote(resets)))
      #expect(log.entries.last == .restored)
    }
  }

  /// The call the documentation of ``ask(_:submit:font:stylesheet:update:)`` shows,
  /// compiled by every build and never run, so a change of its signature fails the build.
  private func documentedCall() async throws {
    func askOnStandardInput(_ prompt: String) -> Bool { false }
    let page = Page<Never>(
      main: form {
        label {
          input(type: .checkbox, name: "notify", value: "on")
          span { "Notify me" }
        }
        button { "OK" }.gestures(click: "submit")
      })
    let notify: Bool
    switch try await ask(page) {
    case .cancelled: return
    case .submitted(let event, _): notify = event.values["notify"] == "on"
    case .unsupported: notify = askOnStandardInput("Notify me?")
    }
    _ = notify
  }
#endif
