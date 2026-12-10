import CustomDump
import TernCore
import TernSDKTesting
import Testing

@testable import TernSDK

/// What the closure handlers of these tests change: a model that is not `Sendable`,
/// owned by whoever iterates the session.
private final class Counter {
  var clicks = 0
  var notify = false
  var order: [String] = []
}

/// A page whose button counts clicks in `counter` by closure, whose checkbox sets
/// `counter.notify` by closure, and whose menu row sends ``SessionLoop/Action/rerun``.
private func page(_ counter: Counter) -> Page<SessionLoop.Action> {
  Page(
    main: Col {
      form {
        button { "Go" }.id("go")
          .onClick {
            counter.clicks += 1
            counter.order.append("click")
          }
          .onMenu("rerun", action: .rerun)
        input(type: .checkbox, name: "notify", value: "on").id("n")
          .onChange { counter.notify = $0 }
      }
      .id("f")
    })
}

/// The bytes of `count` clicks on the node `node`.
private func clicks(
  _ count: Int, on node: String = "main.f.go"
) -> [ScriptedTerminal.Step] {
  Array(
    repeating: .bytes(
      SessionLoop.event(#"{"ev":"action","sf":"s1","id":"\#(node)","act":"click"}"#)),
    count: count)
}

/// Closure handlers over a scripted terminal: the read loop calls each one in the
/// caller's isolation, in its turn among the inputs, and gives the event on as
/// ``SessionInput/closureRan(from:)``, whoever owns the session.
struct ClosureHandlerTests {
  @Test
  func `closures run in their turn among actions, and a payload reaches its closure`()
    async throws
  {
    let counter = Counter()
    let events = [
      #"{"ev":"action","sf":"s1","id":"main.f.go","act":"click"}"#,
      #"{"ev":"action","sf":"s1","id":"main.f.go","act":"rerun"}"#,
      #"{"ev":"change","sf":"s1","id":"main.f.n","value":"on","checked":true}"#,
      #"{"ev":"action","sf":"s1","id":"main.f.go","act":"other"}"#,
    ]
    let terminal = SessionLoop.terminal(events.map { .bytes(SessionLoop.event($0)) })
    let session = try await SessionLoop.connected(terminal)
    let surface = try await session.openSurface()
    try await session.render(page(counter), on: surface)

    var seen: [SessionLoop.Seen] = []
    for try await input in session {
      // Each closure has run by the time its input arrives, and no later one has.
      if case .action = input {
        counter.order.append("action")
      }
      seen.append(SessionLoop.Seen(input))
    }

    expectNoDifference(
      seen,
      [
        .closureRan(node: "main.f.go"),
        .action(.rerun, node: "main.f.go"),
        .closureRan(node: "main.f.n"),
        .event(act: "other", node: "main.f.go", surface: "s1", routed: true),
      ])
    #expect(counter.clicks == 1)
    #expect(counter.notify)
    #expect(counter.order == ["click", "action"])
  }

  /// Run with `--sanitize=thread`: the model is mutated by the closures and read by
  /// the loop with no lock and no actor.
  @Test
  func `a thousand clicks mutate a model that is not Sendable, with no actor`()
    async throws
  {
    let counter = Counter()
    let session = try await SessionLoop.connected(SessionLoop.terminal(clicks(1_000)))
    let surface = try await session.openSurface()
    try await session.render(page(counter), on: surface)

    var ran = 0
    for try await input in session {
      guard case .closureRan = input else {
        Issue.record("not a closure: \(input)")
        continue
      }
      ran += 1
      #expect(counter.clicks == ran)
    }
    #expect(counter.clicks == 1_000)
  }

  @Test @MainActor
  func `on the main actor, closures run on the main actor`() async throws {
    let model = MainModel()
    let terminal = OnActorTerminal(
      scripted: SessionLoop.terminal(clicks(100, on: "main.go")), actor: MainActor.shared)
    let session = try await SessionLoop.connected(terminal)
    let surface = try await session.openSurface()
    let page = Page<SessionLoop.Action>(
      main: Col { button { "Go" }.id("go").onClick { model.click() } })
    try await session.render(page, on: surface)

    for try await input in session {
      guard case .closureRan(let event) = input, event.node == "main.go" else {
        Issue.record("not the button's closure: \(input)")
        continue
      }
    }
    #expect(model.clicks == 100)
  }

  @Test
  func `on an actor of the program's own, closures run on that actor`() async throws {
    let owner = Owner()
    let count = try await owner.run(SessionLoop.terminal(clicks(100, on: "main.go")))
    #expect(count == 100)
  }
}

/// A model on the main actor, which its closures change.
@MainActor
private final class MainModel {
  var clicks = 0

  func click() {
    MainActor.preconditionIsolated("the closure ran off the main actor")
    clicks += 1
  }
}

/// A program's own actor, which owns its session and its model.
private actor Owner {
  var clicks = 0

  func click() {
    preconditionIsolated("the closure ran off the owner")
    clicks += 1
  }

  /// Reads a session over `scripted` until its input ends, and gives the clicks.
  func run(_ scripted: consuming ScriptedTerminal) async throws -> Int {
    let session = try await SessionLoop.connected(
      OnActorTerminal(scripted: scripted, actor: self))
    let surface = try await session.openSurface()
    let page = Page<SessionLoop.Action>(
      main: Col { button { "Go" }.id("go").onClick { self.click() } })
    try await session.render(page, on: surface)
    for try await input in session {
      guard case .closureRan = input else {
        Issue.record("not a closure: \(input)")
        continue
      }
    }
    return clicks
  }
}
