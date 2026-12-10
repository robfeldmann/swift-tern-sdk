import Synchronization
import TernCore
import TernSDKTesting
import Testing

@testable import TernSDK

/// A door a test holds shut: the load a handler's task awaits waits at it until the test
/// opens it, and a door opened before anything waits lets the first wait through.
private final class Gate: Sendable {
  private enum State {
    case shut
    case waiting(CheckedContinuation<Void, Never>)
    case open
  }

  private let state = Mutex(State.shut)

  /// Returns once the gate is open.
  func wait() async {
    await withCheckedContinuation { continuation in
      let alreadyOpen = state.withLock { state in
        if case .open = state {
          return true
        }
        state = .waiting(continuation)
        return false
      }
      if alreadyOpen {
        continuation.resume()
      }
    }
  }

  /// Opens the gate, and resumes the wait that holds there.
  func open() {
    let waiting = state.withLock { state in
      let waiting: CheckedContinuation<Void, Never>?
      if case .waiting(let continuation) = state {
        waiting = continuation
      } else {
        waiting = nil
      }
      state = .open
      return waiting
    }
    waiting?.resume()
  }
}

/// The load of the getting-started guide's sample, which waits at `gate`.
private func load(_ gate: Gate) async -> [String] {
  await gate.wait()
  return ["one", "two"]
}

/// What a scripted terminal wrote and when the loop waited, for a program that loads.
private final class Watch {
  /// What the terminal wrote.
  let log: ScriptedTerminal.Log
  /// The steps the terminal has yet to take.
  let pending: ScriptedTerminal.Pending
  /// How many entries the log held when the first render ended.
  var afterFirstRender = 0
  /// How many it held when the loop first had nothing to read but the terminal's wake.
  var atFirstWait = 0
  /// How many it held when the loop waited a second time.
  var atSecondWait = 0
  /// How many times the loop waited for a wake.
  var waits = 0

  init(_ terminal: borrowing ScriptedTerminal) {
    log = terminal.log
    pending = terminal.pending
  }

  /// The frames written from entry `start` up to entry `end`.
  func frames(_ start: Int, _ end: Int) -> [String] {
    log.entries[start..<end].compactMap { entry in
      guard case .wrote = entry else {
        return nil
      }
      return SessionLoop.written([entry])
    }
  }
}

/// A scripted terminal for a program that loads, which tells the test when the loop waits
/// for the terminal.
///
/// Its first wait is the loop's, with the button drawn disabled and the load held at the
/// gate: the terminal opens the gate, the load ends while the loop waits, and the render
/// the task makes wakes the read. Its second wait is after that render: the terminal ends
/// the input.
private struct LoadTerminal: Terminal, ~Copyable {
  var scripted: ScriptedTerminal
  let watch: Watch
  let gate: Gate
  /// When there is one, the actor the reads must run on.
  let actor: (any Actor)?

  var now: ManualClock.Instant { scripted.now }
  var waker: (any TerminalWaker)? { scripted.waker }
  var size: TerminalSize? { scripted.size }

  init(_ clicks: LoadClicks, gate: Gate, actor: (any Actor)? = nil) {
    scripted = SessionLoop.terminal(clicks.steps, wakes: true)
    watch = Watch(scripted)
    self.gate = gate
    self.actor = actor
  }

  mutating func write(_ bytes: [UInt8]) async throws(TerminalError) {
    try await scripted.write(bytes)
  }

  mutating func read(timeout: Duration?) async throws(TerminalError) -> TerminalRead {
    actor?.preconditionIsolated("the terminal read off the caller's actor")
    if timeout == nil, watch.pending.steps.isEmpty {
      watch.waits += 1
      if watch.waits == 1 {
        watch.atFirstWait = watch.log.entries.count
        gate.open()
      } else {
        watch.atSecondWait = watch.log.entries.count
        watch.pending.steps.append(.closed)
      }
    }
    return try await scripted.read(timeout: timeout)
  }

  mutating func noteModes(_ modes: TerminalModes) {
    scripted.noteModes(modes)
  }

  mutating func restore() throws(TerminalError) {
    try scripted.restore()
  }
}

/// The clicks a program is played, which the terminal sends as `action` events.
enum LoadClicks: CaseIterable, CustomTestStringConvertible {
  case one
  case twoInOneRead
  case twoInTwoReads

  /// The event of one click on the button of the pages below.
  private static let event = SessionLoop.event(
    #"{"ev":"action","sf":"s1","id":"main.load","act":"click"}"#)

  var testDescription: String {
    switch self {
    case .one: "one click"
    case .twoInTwoReads: "a second click in the next read"
    case .twoInOneRead: "a second click in the same read"
    }
  }

  /// The steps of a terminal that sends them.
  var steps: [ScriptedTerminal.Step] {
    switch self {
    case .one: [.bytes(Self.event)]
    case .twoInTwoReads: [.bytes(Self.event), .bytes(Self.event)]
    case .twoInOneRead: [.bytes(Self.event + Self.event)]
    }
  }

  /// How many closures the loop gives for them.
  var count: Int {
    self == .one ? 1 : 2
  }
}

/// What a program that loads did, as the test sees it.
private struct Report: Sendable {
  /// How many closures the loop gave.
  var closures = 0
  /// How many loads the closures started.
  var loadsStarted = 0
  /// The frames written after the first render, up to the loop's first wait.
  var afterClick: [String] = []
  /// The frames written from the loop's first wait to its second.
  var whileWaiting: [String] = []
  /// How many entries the log held at the end.
  var entries = 0
  /// How many entries the log held when the loop's second wait began.
  var atSecondWait = 0
  /// How many times the loop waited.
  var waits = 0
  /// What the task's render threw, in the test that closes the session while the load waits.
  var renderError: SessionError?
  /// Whether the terminal took a write after the session closed.
  var writtenAfterClose = false

  init(_ watch: Watch, closures: Int, loadsStarted: Int) {
    self.closures = closures
    self.loadsStarted = loadsStarted
    // A loop that did not wait twice (a cancelled one, or one that was not woken) has no
    // marks to slice by, and fails `waits == 2` below.
    if watch.waits == 2 {
      afterClick = watch.frames(watch.afterFirstRender, watch.atFirstWait)
      whileWaiting = watch.frames(watch.atFirstWait, watch.atSecondWait)
    }
    entries = watch.log.entries.count
    atSecondWait = watch.atSecondWait
    waits = watch.waits
  }

  /// Checks what the protocol and the sample promise, for `clicks` played.
  func expectLoadedOnce(after clicks: LoadClicks) {
    // Every click arrives as a closure, disabled or not: the SDK drops no event, and a
    // closure that must not run twice says so itself.
    #expect(closures == clicks.count)
    #expect(loadsStarted == 1)
    // The render after the closure draws the button disabled, and the items are not
    // there yet; a click on the disabled button changes nothing, so it draws nothing.
    #expect(afterClick == [disabledFrame])
    // The render the task makes, while the loop waits for the terminal: the items, and
    // the button enabled.
    #expect(whileWaiting == [itemsFrame])
    #expect(waits == 2)
    #expect(entries == atSecondWait)
  }
}

/// The frame that draws the button disabled: nothing else changed.
private let disabledFrame =
  "\u{1B}_tsp;f;"
  + #"{"ops":[["set","main.load",{"disabled":true}]],"s":2,"sf":"s1"}"#
  + "\u{1B}\\"

/// The frame that draws the items and the button enabled.
private let itemsFrame =
  "\u{1B}_tsp;f;"
  + #"{"ops":[["add","main.2","main",null,{"id":"main.2","k":"text","p":{"text":"two"}}],"#
  + #"["add","main.1","main","main.2",{"id":"main.1","k":"text","p":{"text":"one"}}],"#
  + #"["set","main.load",{"disabled":false}]],"s":3,"sf":"s1"}"#
  + "\u{1B}\\"

/// The page of the getting-started guide's sample, in a program on the main actor, with an
/// id on the button, a count of the loads, and the load held at a gate.
@MainActor
private final class MainProgram {
  var items: [String] = []
  var loading = false
  var loadsStarted = 0
  var renderError: SessionError?
  var task: Task<Void, Never>?
  let gate: Gate

  init(gate: Gate) {
    self.gate = gate
  }

  func load() async -> [String] {
    await gate.wait()
    return ["one", "two"]
  }

  func run(_ clicks: LoadClicks, closingAfterClick: Bool = false) async throws -> Report {
    let terminal = LoadTerminal(clicks, gate: gate, actor: MainActor.shared)
    let watch = terminal.watch
    let session = try await SessionLoop.connected(terminal)
    let surface = try await session.openSurface()

    func page() -> Page<SessionLoop.Action> {
      Page(
        main: Col {
          Button("Load") {
            guard !self.loading else {
              return
            }
            self.loading = true
            self.loadsStarted += 1
            self.task = Task {
              self.items = await self.load()
              self.loading = false
              do {
                try await session.render(page(), on: surface)
              } catch {
                self.renderError = error as? SessionError
              }
            }
          }
          .id("load")
          .disabled(self.loading)
          for item in self.items {
            Text(item)
          }
        })
    }

    try await session.render(page(), on: surface)
    watch.afterFirstRender = watch.log.entries.count
    var closures = 0
    for try await input in session {
      if case .closureRan = input {
        closures += 1
        try await session.render(page(), on: surface)
        if closingAfterClick {
          break
        }
      }
    }
    var report = Report(watch, closures: closures, loadsStarted: loadsStarted)
    if closingAfterClick {
      // The user quits while the load waits: the session closes, then the load ends and the
      // task renders.
      try await session.close()
      let atClose = watch.log.entries
      gate.open()
      await task?.value
      report.renderError = renderError
      report.writtenAfterClose = watch.log.entries != atClose
    }
    return report
  }
}

/// The same page, in a program on an actor of its own.
private actor OwnProgram {
  var items: [String] = []
  var loading = false
  var loadsStarted = 0
  var renderError: SessionError?
  var task: Task<Void, Never>?
  let gate: Gate

  init(gate: Gate) {
    self.gate = gate
  }

  func load() async -> [String] {
    await gate.wait()
    return ["one", "two"]
  }

  func run(_ clicks: LoadClicks, closingAfterClick: Bool = false) async throws -> Report {
    let terminal = LoadTerminal(clicks, gate: gate, actor: self)
    let watch = terminal.watch
    let session = try await SessionLoop.connected(terminal)
    let surface = try await session.openSurface()

    func page() -> Page<SessionLoop.Action> {
      Page(
        main: Col {
          Button("Load") {
            self.preconditionIsolated("the closure ran off the program's actor")
            guard !self.loading else {
              return
            }
            self.loading = true
            self.loadsStarted += 1
            self.task = Task {
              self.items = await self.load()
              self.loading = false
              do {
                try await session.render(page(), on: surface)
              } catch {
                self.renderError = error as? SessionError
              }
            }
          }
          .id("load")
          .disabled(self.loading)
          for item in self.items {
            Text(item)
          }
        })
    }

    try await session.render(page(), on: surface)
    watch.afterFirstRender = watch.log.entries.count
    var closures = 0
    for try await input in session {
      if case .closureRan = input {
        closures += 1
        try await session.render(page(), on: surface)
        if closingAfterClick {
          break
        }
      }
    }
    var report = Report(watch, closures: closures, loadsStarted: loadsStarted)
    if closingAfterClick {
      // The user quits while the load waits: the session closes, then the load ends and the
      // task renders.
      try await session.close()
      let atClose = watch.log.entries
      gate.open()
      await task?.value
      report.renderError = renderError
      report.writtenAfterClose = watch.log.entries != atClose
    }
    return report
  }
}

/// A model that is not `Sendable` and belongs to no actor.
private final class PlainModel {
  var items: [String] = []
  var loading = false
  var loadsStarted = 0
}

/// The page of a program with no actor, whose handler starts no task: it notes that the
/// load is wanted, and the loop waits for the load.
private func plainPage(_ model: PlainModel) -> Page<SessionLoop.Action> {
  Page(
    main: Col {
      Button("Load") {
        guard !model.loading else {
          return
        }
        model.loading = true
        model.loadsStarted += 1
      }
      .id("load")
      .disabled(model.loading)
      for item in model.items {
        Text(item)
      }
    })
}

/// What a program with no actor does: the loop, which is its own code, waits for the load
/// after the render that draws the button disabled, and reads no input while it does.
/// The load is let through by a task of the test's, since nothing else runs while the loop
/// waits.
private func runWithNoActor(_ clicks: LoadClicks, gate: Gate) async throws -> (
  closures: Int, loadsStarted: Int, frames: [String]
) {
  let scripted = SessionLoop.terminal(clicks.steps)
  let log = scripted.log
  let session = try await SessionLoop.connected(scripted)
  let surface = try await session.openSurface()
  let model = PlainModel()
  try await session.render(plainPage(model), on: surface)
  let afterFirstRender = log.entries.count
  var closures = 0
  for try await input in session {
    guard case .closureRan = input else {
      continue
    }
    closures += 1
    try await session.render(plainPage(model), on: surface)
    if model.loading {
      Task { gate.open() }
      await gate.wait()
      model.items = ["one", "two"]
      model.loading = false
      try await session.render(plainPage(model), on: surface)
    }
  }
  let frames = log.entries[afterFirstRender...].compactMap { entry -> String? in
    guard case .wrote = entry else {
      return nil
    }
    return SessionLoop.written([entry])
  }
  return (closures, model.loadsStarted, frames)
}

/// A handler that waits starts a task of its own, which renders when the load is done:
/// the page is drawn at the click with the button disabled, and again, while the loop
/// waits for input, with the items.
@Suite(.timeLimit(.minutes(1)))
struct HandlerThatWaitsTests {
  @Test(arguments: LoadClicks.allCases)
  @MainActor
  func `on the main actor, a click draws the button disabled and the load the items`(
    clicks: LoadClicks
  ) async throws {
    let report = try await MainProgram(gate: Gate()).run(clicks)
    report.expectLoadedOnce(after: clicks)
  }

  @Test(arguments: LoadClicks.allCases)
  func `on an actor of its own, a click draws the button disabled and the load the items`(
    clicks: LoadClicks
  ) async throws {
    let report = try await OwnProgram(gate: Gate()).run(clicks)
    report.expectLoadedOnce(after: clicks)
  }

  @Test
  func `with no actor, the loop waits for the load, and draws the button disabled first`()
    async throws
  {
    let (closures, loads, frames) = try await runWithNoActor(.one, gate: Gate())
    #expect(closures == 1)
    #expect(loads == 1)
    #expect(frames == [disabledFrame, itemsFrame])
  }

  @Test
  func `with no actor, a click that came while the loop waited runs after the load`()
    async throws
  {
    let (closures, loads, _) = try await runWithNoActor(.twoInTwoReads, gate: Gate())
    #expect(closures == 2)
    // The terminal sent the second click while the first load was awaited, and the loop,
    // which read nothing then, gave it after: the load had ended, so it started another.
    #expect(loads == 2)
  }

  @Test @MainActor
  func `a task that renders after the session closed is refused and writes nothing`()
    async throws
  {
    let report = try await MainProgram(gate: Gate()).run(.one, closingAfterClick: true)
    #expect(report.closures == 1)
    #expect(report.renderError == .closed)
    #expect(!report.writtenAfterClose)
  }
}
