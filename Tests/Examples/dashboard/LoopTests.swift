import ExampleSupport
import Foundation
import TernSDKTesting
import TernWire
import Testing

@testable import TernSDK
@testable import dashboard

/// The dashboard's loop and its run over a scripted terminal that answers `hello`, with
/// what the recording's scenario presses, clicks and waits for.
struct LoopTests {
  /// An input of the scenario: the bytes of a key, or of a click on a node.
  struct Input: Sendable {
    let bytes: [UInt8]

    static func key(_ text: String) -> Self { Self(bytes: Array(text.utf8)) }

    static func click(_ id: String) -> Self {
      let body = #"{"ev":"action","sf":"s1","id":"\#(id)","act":"click"}"#
      return Self(bytes: Array("\u{1B}_tsp;e;\(body)\u{1B}\\".utf8))
    }
  }

  /// What a run of the loop left.
  struct Outcome {
    let log: ScriptedTerminal.Log
    let session: Session<Action>
    let sleeps: [Duration]
    /// The refresh tasks the loop still held when it returned.
    let heldRefreshes: Int
    /// The error the loop ended with, if any.
    let error: (any Error)?
  }

  /// What the tests share with the terminal and the sleeper while the loop runs.
  final class Watch {
    var frames = 0
    var quitTyped = false
    var waker: (any TerminalWaker)?
    var pending: ScriptedTerminal.Pending?
    var log: ScriptedTerminal.Log?
    var sleeps: [Duration] = []
    /// Whether a parked sleep saw its task cancelled, and whether the terminal had been
    /// restored by then.
    var cancelled = false
    /// Whether `release` was called: parks after it end at once, so a task that was not
    /// cancelled and parks again cannot hold the run.
    var released = false
    var restoredWhenCancelled = false
    /// The frames the sleeper in `waitForFrames` is waiting for, and its continuation.
    private var gate: (count: Int, continuation: CheckedContinuation<Void, Never>)?
    private var parked: [AsyncStream<Void>.Continuation] = []

    /// Resumes the sleeper waiting for frames once they are written.
    func wroteFrame() {
      frames += 1
      if let gate, frames >= gate.count {
        self.gate = nil
        gate.continuation.resume()
      }
    }

    /// Returns once `count` frames are written (or the watchdog released the run) and
    /// gives how many were written then.
    func waitForFrames(_ count: Int) async -> Int {
      if frames < count {
        await withCheckedContinuation { gate = (count, $0) }
      }
      return frames
    }

    /// Waits until the task is cancelled, or the watchdog releases the run.
    func park() async throws {
      if released {
        throw CancellationError()
      }
      let (stream, continuation) = AsyncStream<Void>.makeStream()
      parked.append(continuation)
      for await _ in stream {}
      if Task.isCancelled {
        cancelled = true
        restoredWhenCancelled = log?.entries.contains(.restored) ?? false
        throw CancellationError()
      }
    }

    /// Types `q` unless it was typed, and lets every wait go.
    func release() {
      released = true
      if !quitTyped {
        quitTyped = true
        pending?.steps.append(.bytes(LoopTests.quit.bytes))
        waker?.wake()
      }
      gate?.continuation.resume()
      gate = nil
      for continuation in parked {
        continuation.finish()
      }
    }
  }

  /// A failure the tests make the connect raise.
  struct Refused: Error, CustomStringConvertible {
    let description = "no terminal today"
  }

  /// What `runDashboard` did: its status, what it wrote, and the configuration it
  /// connected with.
  struct Run {
    var status: Int32 = 0
    var output = ""
    var errors = ""
    var configuration: ProgramSession.Configuration?
    var log: ScriptedTerminal.Log?
  }

  /// The bytes of a `hello` reply that grants plenty of credits.
  static let hello = Array(
    ("\u{1B}_tsp;r;"
      + #"{"r":"hello","v":1,"term":"tern","ver":"0.4.3","kinds":[],"features":[],"#
      + #""apc":65536,"credits":1000,"cols":100,"dark":false,"reduceMotion":false}"#
      + "\u{1B}\\").utf8)

  /// What starts every frame the program writes.
  static let frame = Array("\u{1B}_tsp;f;".utf8)

  /// The pinned environment the recordings were made under.
  static let pinned = [
    "TERN_EXAMPLE_NOW": "2026-08-29T12:00:00Z", "TERN_EXAMPLE_SEED": "1",
  ]

  static let down = Input.key("\u{1B}[B")
  static let tab = Input.key("\t")
  static let shiftTab = Input.key("\u{1B}[Z")
  static let enter = Input.key("\r")
  static let escape = Input.key("\u{1B}[27u")
  static let quit = Input.key("q")
  static let refresh = Input.key("r")

  /// The scenario's keys and clicks, in order, up to the Escape that quits; each of the
  /// first ten is followed by one frame in the TypeScript recording (frames 4, 6, 7, 8, 9,
  /// 11, 12, 13, 15 and 16), and the last by none.
  static let scenario: [Input] = [
    down, .click("main.services.detail.end"), enter, tab, tab,
    .click("main.incidents.detail.end"), shiftTab, shiftTab,
    .click("main.services.detail.actions.danger"), escape, escape,
  ]

  /// The frames the TypeScript recording has after each input of `scenario`.
  static let recordedFrames = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0]

  /// What the terminal took, as text.
  static func written(_ log: ScriptedTerminal.Log) -> String {
    String(validating: log.written, as: UTF8.self) ?? ""
  }

  /// How many frames the program wrote, from what the terminal took.
  static func frames(in log: ScriptedTerminal.Log) -> Int {
    written(log).components(separatedBy: "\u{1B}_tsp;f;").count - 1
  }

  /// A terminal that answers `hello`, then reads `inputs`. After the frame numbered by a
  /// key of `typing` it types that key's input, and it refuses the frame after the
  /// `refusingAfter`th. With `typing` its reads wait for a wake once the inputs are spent,
  /// which the watchdog's release gives by typing `q`, so a loop that never renders as the
  /// test expects fails and does not hang.
  static func terminal(
    _ inputs: [Input], typing: [Int: Input], waiting: Bool, refusingAfter: Int?,
    watch: Watch
  ) -> ScriptedTerminal {
    let steps: [ScriptedTerminal.Step] = [.bytes(hello)] + inputs.map { .bytes($0.bytes) }
    let wakes = waiting || !typing.isEmpty
    let terminal = ScriptedTerminal(steps: steps, wakes: wakes) { written in
      guard written.starts(with: frame) else {
        return []
      }
      watch.wroteFrame()
      if watch.frames == refusingAfter {
        watch.pending?.refusals.append(frame)
      }
      guard let next = typing[watch.frames] else {
        return []
      }
      watch.quitTyped = watch.quitTyped || next.bytes == quit.bytes
      return [.bytes(next.bytes)]
    }
    watch.waker = terminal.waker
    watch.pending = terminal.pending
    watch.log = terminal.log
    return terminal
  }

  /// A session over `terminal` whose handshake answered.
  @MainActor static func session(_ terminal: consuming ScriptedTerminal) async throws
    -> Session<Action>
  {
    let manual = terminal.clock
    var driver = TerminalDriver(
      value: PageSession<Action>(
        .init(hello: .init(versions: [1], app: "dashboard"))),
      terminal: terminal, clock: manual, modes: [], recorder: nil)
    try await driver.start()
    _ = try await driver.next(timeout: .zero)
    return Session<Action>(driver: driver)
  }

  /// Runs the loop over a terminal for `inputs` (see ``terminal(_:typing:waiting:refusingAfter:watch:)``),
  /// with a clock for `environment` whose sleeps go to `sleep` after they are recorded.
  @MainActor static func run(
    _ inputs: [Input], typing: [Int: Input] = [:], waiting: Bool = false,
    refusingAfter: Int? = nil,
    environment: [String: String] = pinned,
    sleep: (@MainActor (Duration, Watch) async throws -> Void)? = nil
  ) async throws -> Outcome {
    let watch = Watch()
    let session = try await session(
      terminal(
        inputs, typing: typing, waiting: waiting, refusingAfter: refusingAfter,
        watch: watch))
    let watchdog = Task {
      try? await Task.sleep(for: .seconds(5))
      watch.release()
    }
    defer { watchdog.cancel() }
    let clock = ExampleClock(environment: environment) { duration in
      watch.sleeps.append(duration)
      try await sleep?(duration, watch)
    }
    let dashboard = Dashboard(
      clock: clock, random: ExampleRandom(environment: environment))
    let loop = DashboardLoop(session: session, dashboard: dashboard, clock: clock)
    var failure: (any Error)?
    do {
      try await loop.run()
    } catch {
      failure = error
    }
    return Outcome(
      log: try #require(watch.log), session: session, sleeps: watch.sleeps,
      heldRefreshes: loop.heldRefreshes, error: failure)
  }

  /// `runDashboard` with a connect that gives `session` (made by the caller), nothing or
  /// an error.
  @MainActor static func runDashboard(
    connecting: (ProgramSession.Configuration) async throws -> Session<Action>?
  ) async -> Run {
    var run = Run()
    run.status = await dashboard.runDashboard(
      environment: pinned,
      connect: { configuration in
        run.configuration = configuration
        return try await connecting(configuration)
      },
      standardOutput: { run.output += $0 },
      standardError: { run.errors += $0 })
    return run
  }

  @Test @MainActor
  func `each key and click of the scenario renders as often as the recording has frames`()
    async throws
  {
    var seen: [Int] = []
    var before = 0
    for count in 0...Self.scenario.count {
      let outcome = try await Self.run(Array(Self.scenario.prefix(count)))
      #expect(outcome.error == nil)
      let total = Self.frames(in: outcome.log)
      if count > 0 {
        seen.append(total - before)
      } else {
        #expect(total == 1, "the first render is one frame")
      }
      before = total
    }
    #expect(seen == Self.recordedFrames)
  }

  @Test @MainActor
  func `q ends the loop with the session closed and the terminal restored`() async throws
  {
    let outcome = try await Self.run([Self.quit, Self.down])
    #expect(outcome.error == nil)
    #expect(Self.frames(in: outcome.log) == 1, "the key after q is never read")
    #expect(outcome.log.entries.last == .restored)
    await #expect(throws: SessionError.self) {
      _ = try await outcome.session.open()
    }
  }

  @Test @MainActor
  func `the loop opens the recording's surface`() async throws {
    let outcome = try await Self.run([Self.quit])
    let text = Self.written(outcome.log)
    let open = try #require(
      text.components(separatedBy: "\u{1B}_tsp;o;").dropFirst().first?
        .components(separatedBy: "\u{1B}\\").first)
    #expect(
      try JSONValue(parsing: Array(open.utf8))
        == .object([
          "font": .string("sans"), "id": .string("s1"), "mode": .string("screen"),
          "title": .string("Services"),
        ]))
  }

  @Test @MainActor
  func `a refresh renders its busy state, sleeps 600 ms and renders again`() async throws
  {
    let outcome = try await Self.run([Self.refresh], typing: [3: Self.quit])
    #expect(outcome.error == nil)
    #expect(Self.frames(in: outcome.log) == 3)
    #expect(outcome.sleeps == [.milliseconds(600)])
  }

  @Test @MainActor
  func `a key pressed during the refresh is applied before the refresh ends`()
    async throws
  {
    // The sleeper lets the refresh end only once the key's frame is written, so a loop
    // that waits for the refresh before it reads the next key resumes it too early.
    var framesWhenRefreshEnded = 0
    let outcome = try await Self.run(
      [Self.refresh, Self.down], typing: [4: Self.quit]
    ) { _, watch in
      framesWhenRefreshEnded = await watch.waitForFrames(3)
    }
    #expect(outcome.error == nil)
    #expect(framesWhenRefreshEnded == 3)
    #expect(Self.frames(in: outcome.log) == 4)
    #expect(outcome.sleeps == [.milliseconds(600)])
  }

  @Test @MainActor
  func `a refresh task is let go once it ends, and a second refresh runs`() async throws {
    let outcome = try await Self.run(
      [Self.refresh], typing: [3: Self.refresh, 5: Self.quit])
    #expect(outcome.error == nil)
    #expect(Self.frames(in: outcome.log) == 5)
    #expect(outcome.sleeps == [.milliseconds(600), .milliseconds(600)])
    #expect(outcome.heldRefreshes == 0)
  }

  @Test @MainActor
  func `a tick of the unpinned clock renders once, a second after the first render`()
    async throws
  {
    var asked = 0
    let outcome = try await Self.run(
      [], typing: [2: Self.quit], environment: [:]
    ) { _, watch in
      asked += 1
      if asked > 1 {
        try await watch.park()
      }
    }
    #expect(outcome.error == nil)
    #expect(Self.frames(in: outcome.log) == 2)
    #expect(outcome.sleeps == [.seconds(1), .seconds(1)])
  }

  @Test @MainActor
  func `a quit during a refresh cancels it and awaits it before the close`() async throws
  {
    var watched: Watch?
    let outcome = try await Self.run([Self.refresh, Self.quit]) { _, watch in
      watched = watch
      try await watch.park()
    }
    let watch = try #require(watched)
    #expect(outcome.error == nil)
    #expect(watch.cancelled, "the refresh was cancelled")
    #expect(
      !watch.restoredWhenCancelled, "and had ended before the terminal was restored")
    #expect(outcome.log.entries.last == .restored)
    #expect(Self.frames(in: outcome.log) == 2)
    #expect(outcome.sleeps == [.milliseconds(600)])
    #expect(outcome.heldRefreshes == 0)
  }

  @Test @MainActor
  func `a quit cancels the ticker and awaits it before the close`() async throws {
    var watched: Watch?
    var asked = 0
    let outcome = try await Self.run(
      [], typing: [1: Self.quit], environment: [:]
    ) { _, watch in
      watched = watch
      asked += 1
      try await watch.park()
    }
    let watch = try #require(watched)
    #expect(outcome.error == nil)
    #expect(asked == 1)
    #expect(watch.cancelled, "the ticker was cancelled")
    #expect(
      !watch.restoredWhenCancelled, "and had ended before the terminal was restored")
    #expect(outcome.log.entries.last == .restored)
  }

  @Test @MainActor
  func `a render the terminal refuses in the read loop ends the run with its error`()
    async throws
  {
    let outcome = try await Self.run([Self.down], refusingAfter: 1)
    #expect(outcome.error is SessionError)
    #expect(outcome.log.entries.last == .restored)
    #expect(Self.frames(in: outcome.log) == 2, "the refused frame is logged too")
  }

  @Test @MainActor
  func `a tick render the terminal refuses ends the run with its error`() async throws {
    var asked = 0
    let outcome = try await Self.run(
      [], waiting: true, refusingAfter: 1, environment: [:]
    ) { _, watch in
      asked += 1
      if asked > 1 {
        try await watch.park()
      }
    }
    #expect(outcome.error is SessionError)
    #expect(outcome.log.entries.last == .restored)
    #expect(Self.frames(in: outcome.log) == 2, "the refused frame is logged too")
    #expect(!(outcome.error is CancellationError))
  }

  @Test @MainActor
  func `a refresh render the terminal refuses ends the run with its error`() async throws
  {
    let outcome = try await Self.run([Self.refresh], waiting: true, refusingAfter: 2)
    #expect(outcome.error is SessionError)
    #expect(outcome.log.entries.last == .restored)
    #expect(Self.frames(in: outcome.log) == 3, "the refused frame is logged too")
  }

  @Test @MainActor
  func `without Tern the example prints the stacked dashboard at width 100`() async {
    let run = await Self.runDashboard { _ in nil }
    let clock = ExampleClock(environment: Self.pinned)
    let dashboard = Dashboard(
      clock: clock, random: ExampleRandom(environment: Self.pinned))
    let expected = plain(dashboard.main(stacked: true), columns: 100)
    #expect(run.output == expected)
    #expect(run.output != plain(dashboard.main(stacked: false), columns: 100))
    #expect(run.status == 0)
    #expect(run.errors.isEmpty)
    #expect(run.configuration?.hello.app == "dashboard")
    #expect(run.configuration?.hello.versions == [1])
  }

  @Test @MainActor
  func `a connect that fails ends with its message on standard error and status 1`()
    async
  {
    let run = await Self.runDashboard { _ in throw Refused() }
    #expect(run.status == 1)
    #expect(run.errors == "dashboard: no terminal today\n")
    #expect(run.output.isEmpty)
  }

  @Test @MainActor
  func `in Tern the example runs the loop to a quit and prints nothing`() async throws {
    let watch = Watch()
    let session = try await Self.session(
      Self.terminal(
        [Self.quit], typing: [:], waiting: false, refusingAfter: nil, watch: watch))
    let run = await Self.runDashboard { _ in session }
    #expect(run.status == 0)
    #expect(run.output.isEmpty)
    #expect(run.errors.isEmpty)
    #expect(watch.frames == 1)
    #expect(watch.log?.entries.last == .restored)
  }

  @Test @MainActor
  func `a loop that fails ends with its message on standard error and status 1`()
    async throws
  {
    let watch = Watch()
    let session = try await Self.session(
      Self.terminal(
        [Self.down], typing: [:], waiting: false, refusingAfter: 1, watch: watch))
    let run = await Self.runDashboard { _ in session }
    #expect(run.status == 1)
    #expect(run.errors.hasPrefix("dashboard: "))
    #expect(run.output.isEmpty)
    #expect(watch.log?.entries.last == .restored)
  }
}
