import ExampleSupport
import Foundation
import TernSDKTesting
import Testing

@testable import TernSDK
@testable import dashboard

/// The dashboard's loop over a scripted terminal that answers `hello`, with what the
/// recording's scenario presses, clicks and waits for.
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
  }

  /// The durations the clock was asked to sleep for.
  final class Sleeps {
    var durations: [Duration] = []
  }

  /// What the watchdog needs of the terminal.
  final class Watch {
    var frames = 0
    var fired = false
    var waker: (any TerminalWaker)?
    var pending: ScriptedTerminal.Pending?

    /// Types `q`, unless it was typed.
    func release() {
      guard !fired, let pending else {
        return
      }
      fired = true
      pending.steps.append(.bytes(LoopTests.quit.bytes))
      waker?.wake()
    }
  }

  /// The bytes of a `hello` reply that grants plenty of credits.
  static let hello = Array(
    ("\u{1B}_tsp;r;"
      + #"{"r":"hello","v":1,"term":"tern","ver":"0.4.3","kinds":[],"features":[],"#
      + #""apc":65536,"credits":1000,"cols":100,"dark":false,"reduceMotion":false}"#
      + "\u{1B}\\").utf8)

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

  /// How many frames the program wrote, from what the terminal took.
  static func frames(in log: ScriptedTerminal.Log) -> Int {
    let text = String(validating: log.written, as: UTF8.self) ?? ""
    return text.components(separatedBy: "\u{1B}_tsp;f;").count - 1
  }

  /// Runs the loop on `terminal`, whose handshake the reply answers, with a clock for
  /// `environment` whose sleeps go to `sleep` (after recording their durations).
  @MainActor static func run(
    _ inputs: [Input], frames: Int? = nil,
    environment: [String: String] = pinned,
    sleep: (@MainActor (Duration, ScriptedTerminal.Log) async throws -> Void)? = nil
  ) async throws -> Outcome {
    let watch = Watch()
    let terminal = terminal(inputs, frames: frames, watch: watch)
    let watchdog = Task {
      try? await Task.sleep(for: .seconds(5))
      watch.release()
    }
    defer { watchdog.cancel() }
    return try await run(terminal, environment: environment, sleep: sleep)
  }

  /// Runs the loop on `terminal`, as the other `run` does.
  @MainActor static func run(
    _ terminal: consuming ScriptedTerminal,
    environment: [String: String],
    sleep: (@MainActor (Duration, ScriptedTerminal.Log) async throws -> Void)?
  ) async throws -> Outcome {
    let log = terminal.log
    let manual = terminal.clock
    var driver = TerminalDriver(
      value: PageSession<Action>(
        .init(hello: .init(versions: [1], app: "dashboard"))),
      terminal: terminal, clock: manual, modes: [], recorder: nil)
    try await driver.start()
    _ = try await driver.next(timeout: .zero)
    let session = Session<Action>(driver: driver)
    let sleeps = Sleeps()
    let clock = ExampleClock(
      environment: environment
    ) { duration in
      sleeps.durations.append(duration)
      try await sleep?(duration, log)
    }
    let dashboard = Dashboard(
      clock: clock, random: ExampleRandom(environment: environment))
    try await DashboardLoop(session: session, dashboard: dashboard, clock: clock).run()
    return Outcome(log: log, session: session, sleeps: sleeps.durations)
  }

  /// A terminal that answers `hello`, then reads `inputs`. With `frames`, its reads wait
  /// for a wake once the inputs are spent, and after that many frames it types `q`; the
  /// `watch`'s release types it too, which the watchdog calls after 5 s, so a loop that
  /// never renders as the test expects fails and does not hang.
  static func terminal(_ inputs: [Input], frames: Int?, watch: Watch) -> ScriptedTerminal
  {
    let steps: [ScriptedTerminal.Step] = [.bytes(hello)] + inputs.map { .bytes($0.bytes) }
    guard let frames else {
      return ScriptedTerminal(steps: steps)
    }
    let terminal = ScriptedTerminal(
      steps: steps, wakes: true
    ) { written in
      guard written.starts(with: Array("\u{1B}_tsp;f;".utf8)), !watch.fired else {
        return []
      }
      watch.frames += 1
      guard watch.frames == frames else {
        return []
      }
      watch.fired = true
      return [.bytes(quit.bytes)]
    }
    watch.waker = terminal.waker
    watch.pending = terminal.pending
    return terminal
  }

  @Test @MainActor
  func `each key and click of the scenario renders as often as the recording has frames`()
    async throws
  {
    var seen: [Int] = []
    var before = 0
    for count in 0...Self.scenario.count {
      let outcome = try await Self.run(Array(Self.scenario.prefix(count)))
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
    #expect(Self.frames(in: outcome.log) == 1, "the key after q is never read")
    #expect(outcome.log.entries.last == .restored)
    await #expect(throws: SessionError.self) {
      _ = try await outcome.session.open()
    }
  }

  @Test @MainActor
  func `a refresh renders its busy state, sleeps 600 ms and renders again`() async throws
  {
    let outcome = try await Self.run([Input.key("r")], frames: 3)
    #expect(Self.frames(in: outcome.log) == 3)
    #expect(outcome.sleeps == [.milliseconds(600)])
  }

  @Test @MainActor
  func `a key pressed during the refresh is applied before the refresh ends`()
    async throws
  {
    // The sleeper lets the refresh end only once the key's frame is written, so a loop
    // that waits for the refresh before it reads the next key fails here.
    struct Blocked: Error {}
    let outcome = try await Self.run([Input.key("r"), Self.down], frames: 4) { _, log in
      var polls = 0
      while Self.frames(in: log) < 3 {
        polls += 1
        guard polls < 2_000 else {
          throw Blocked()
        }
        try await Task.sleep(for: .milliseconds(1))
      }
    }
    #expect(Self.frames(in: outcome.log) == 4)
    #expect(outcome.sleeps == [.milliseconds(600)])
  }

  @Test @MainActor
  func `a tick of the unpinned clock renders once, a second after the first render`()
    async throws
  {
    var asked = 0
    let outcome = try await Self.run([], frames: 2, environment: [:]) { _, _ in
      asked += 1
      if asked > 1 {
        try await Task.sleep(for: .seconds(3_600))
      }
    }
    #expect(Self.frames(in: outcome.log) == 2)
    #expect(outcome.sleeps.prefix(1) == [.seconds(1)])
  }
}
