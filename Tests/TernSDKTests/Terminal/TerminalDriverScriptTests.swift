import Clocks
import CustomDump
import TernCore
import TernSDKTesting
import TernScripts
import TernWire
import Testing

@testable import TernSDK

/// The oracle's session scripts played through ``TerminalDriver`` over a scripted
/// terminal on a test clock: each call made on the driver's session and its response
/// written by the driver, each input read by the driver, each wait run out on the clock.
/// Every step is compared with the transcript of the port the script follows: the
/// result, what was written, the terminal's record (for the Rust transcripts), the
/// events, and the keys and clipboard packets the driver reads from the bytes the session
/// hands on. The handlers' half of an event is held back and printed.
@Suite(.timeLimit(.minutes(1)))
struct TerminalDriverScriptTests {
  typealias Driver = TerminalDriver<ProgramSession, ScriptedTerminal, TestClock<Duration>>

  /// A field of a script that is not compared, and why.
  struct HeldBack: Equatable {
    var script: String
    var field: String
    var count: Int
    var reason: String
  }

  /// How a script played.
  struct Report {
    /// The call that nothing plays, if one stopped the script.
    var leftOut: String?
    /// Each difference found: the step, what the port did and what the driver did.
    var differences: [String] = []
    /// What was not compared.
    var heldBack: [HeldBack] = []
  }

  /// One thing the program did to the terminal, with each write read as messages, so a
  /// body's keys may come in any order.
  enum Entry: Equatable {
    case write([SessionScripts.Sent])
    case refused([SessionScripts.Sent])
    case modes(TerminalModes)
    case restore
  }

  /// What a step gave.
  private struct Outcome {
    var result: JSONValue = .null
    var refused = false
    var inputs: [Driver.Input] = []
  }

  // MARK: Playing a script

  /// Plays `script` through a driver, comparing every step.
  static func play(_ script: SessionScripts.Script) async throws -> Report {
    var report = Report()
    let terminal = ScriptedTerminal()
    let (log, pending, clock) = (terminal.log, terminal.pending, terminal.clock)
    var unstarted: ScriptedTerminal? = terminal
    var driver: Driver?
    var state = SessionScripts.PlayState()
    var startPending = false
    var messages = 0
    for (index, step) in script.steps.enumerated() {
      if let fail = step.step["fail"] {
        pending.refusals.append(try SessionScripts.bytes(fail))
        continue
      }
      let logged = log.entries.count
      var outcome = Outcome()
      var expectedResult = step.result
      switch step.step["call"] {
      case .string("start")?:
        guard let terminal = unstarted.take() else {
          throw SessionScripts.Malformed(description: "a second start")
        }
        var modes: TerminalModes = []
        if step.step["bracketedPaste"] != .bool(false) { modes.insert(.bracketedPaste) }
        if step.step["kittyKeyboard"] != .bool(false) { modes.insert(.kittyKeyboard) }
        var started = Driver(
          value: ProgramSession(try SessionScripts.configuration(of: step.step)),
          terminal: terminal, clock: clock, modes: modes, recorder: nil)
        startPending = true
        do {
          try await started.start()
        } catch {
          outcome.refused = true
        }
        await collect(&outcome, from: &started)
        driver = consume started
      case .string("close")?:
        guard let closing = driver.take() else {
          throw SessionScripts.Malformed(description: "a close before the start")
        }
        do {
          try await closing.close()
        } catch {
          outcome.refused = true
        }
      default:
        guard var playing = driver.take() else {
          throw SessionScripts.Malformed(description: "a step before the start")
        }
        if script.name == "handshake-minimal-hello", step.step["call"] == .string("caps")
        {
          // The reference gives `cols`, `cell` and `dark` no default, so the files only
          // show the ports.
          for field in ["cols", "cell", "dark"] {
            expectedResult = expectedResult.removing(field)
          }
        }
        let stops = try await Self.play(
          step, of: script, at: index, on: &playing, pending: pending, state: &state,
          outcome: &outcome, report: &report)
        if stops {
          return report
        }
        if startPending, outcome.refused, step.step["call"] == nil {
          // A write the handshake makes failed, so the session never starts: its owner
          // closes it, as connecting does, which resets the modes it tried.
          try? await playing.close()
        } else {
          driver = consume playing
        }
      }
      let sessionInputs = outcome.inputs.compactMap { input -> ProgramSessionInput? in
        if case .session(let session) = input { session } else { nil }
      }
      for input in sessionInputs {
        if case .blobs(.held(let have, _)) = input {
          outcome.result = .array(have.map(JSONValue.string))
        }
        if case .handshake(let phase) = input, startPending {
          outcome.result = .bool(phase == .answered)
          startPending = false
        }
      }
      if outcome.refused { outcome.result = ["error": "Io"] }
      let entries = Array(log.entries.dropFirst(logged))
      var problems = try Self.problems(
        step, followsTypeScript: script.follow == "typescript", result: outcome.result,
        expectedResult: expectedResult, entries: entries, inputs: outcome.inputs)
      problems += SessionScripts.routingProblems(sessionInputs).map { "routing: \($0)" }
      for problem in problems {
        report.differences.append("step \(index) \(dump(step.step)): \(problem)")
      }
      messages += step.undecoded.count { $0 == "msg" }
    }
    if messages > 0 {
      report.heldBack.append(
        HeldBack(
          script: script.name, field: "received.msg", count: messages,
          reason: "the handlers'; the event half is compared"))
    }
    return report
  }

  /// Plays a step after the start and before the close on `driver`; true when the
  /// script stops there.
  private static func play(
    _ step: SessionScripts.Step, of script: SessionScripts.Script, at index: Int,
    on driver: inout Driver, pending: ScriptedTerminal.Pending,
    state: inout SessionScripts.PlayState, outcome: inout Outcome, report: inout Report
  ) async throws -> Bool {
    do {
      switch (step.step["call"], step.step["input"], step.step["wait"]) {
      case (.string("caps")?, _, _):
        outcome.result =
          driver.value.capabilities.map {
            SessionScripts.capabilities(
              $0, typescript: script.follow == "typescript",
              expectedKinds: SessionScripts.expectedKinds(step.result))
          } ?? .null
        if script.name == "handshake-minimal-hello" {
          for field in ["cols", "cell", "dark"] {
            outcome.result = outcome.result.removing(field)
          }
        }
      case (.string("raw")?, _, _):
        guard let bytes = step.step["bytes"] else {
          throw SessionScripts.Malformed(description: "a raw call without bytes")
        }
        try await driver.write(raw: try SessionScripts.bytes(bytes))
      case (.string("open")?, _, _)
      where script.name == "surfaces-id-twice" && !state.surfaces.isEmpty:
        try refuseSecondOpen(step, of: script, at: index, on: &driver, report: &report)
        return true
      case (.string(let name)?, _, _)
      where SessionScripts.surfaceCalls.contains(name)
        || SessionScripts.blobCalls.contains(name):
        let played =
          SessionScripts.surfaceCalls.contains(name)
          ? SessionScripts.playSurfaceCall(step.step, on: &driver.value, state: &state)
          : SessionScripts.playBlobCall(step.step, on: &driver.value, state: &state)
        switch played {
        case .notPlayable(let reason):
          report.leftOut = "\(name): \(reason)"
          return true
        case .played(let result, let response):
          outcome.result = result
          try await driver.write(response)
        }
      case (.string(let name)?, _, _):
        report.leftOut = "\(name): nothing plays it"
        return true
      case (nil, let input?, _):
        pending.steps.append(.bytes(try SessionScripts.bytes(input)))
        outcome.inputs = try await driver.next(timeout: .zero)
      case (nil, nil, .string(let wait)?):
        outcome.inputs = try await driver.next(
          timeout: wait == "hello" ? nil : ProgramSession.undecidedInputDelay)
      default:
        throw SessionScripts.Malformed(description: "a step of no kind in \(script.name)")
      }
    } catch is TerminalError {
      outcome.refused = true
    }
    await collect(&outcome, from: &driver)
    return false
  }

  /// Takes what the driver has in hand into `outcome`, without waiting.
  private static func collect(_ outcome: inout Outcome, from driver: inout Driver) async {
    do {
      outcome.inputs += try await driver.next(timeout: .zero)
    } catch {
      outcome.refused = true
    }
  }

  /// Opens a surface under an id that is open, which the session refuses: both ports
  /// open a second surface under it and keep both, and the rest of the script follows
  /// neither.
  private static func refuseSecondOpen(
    _ step: SessionScripts.Step, of script: SessionScripts.Script, at index: Int,
    on driver: inout Driver, report: inout Report
  ) throws {
    guard case .object(let fields)? = step.step["surface"] else {
      throw SessionScripts.Malformed(description: "an open without options")
    }
    let options = try SessionScripts.surfaceOptions(fields)
    var refusal: ProgramSessionError?
    do throws(ProgramSessionError) {
      _ = try driver.value.openSurface(options)
    } catch {
      refusal = error
    }
    if refusal != .surfaceAlreadyOpen("a") {
      report.differences.append(
        "step \(index): an open of an id that is open gave \(dump(refusal)), "
          + "not surfaceAlreadyOpen(\"a\")")
    }
    report.heldBack.append(
      HeldBack(
        script: script.name, field: "every step after the refusal",
        count: script.steps.count - index - 1,
        reason:
          "the ports let a second surface take the id, which the session refuses; "
          + "only the first open and the refusal are compared"))
  }

  // MARK: Comparing a step

  /// What differs between the step as the port played it and as the driver did.
  private static func problems(
    _ step: SessionScripts.Step, followsTypeScript: Bool, result: JSONValue,
    expectedResult: JSONValue, entries: [ScriptedTerminal.Log.Entry],
    inputs: [Driver.Input]
  ) throws -> [String] {
    var problems: [String] = []
    if result != expectedResult {
      problems.append(
        "result: \(dump(expectedResult)) but the driver gave \(dump(result))")
    }
    let written = entries.flatMap { entry -> [[UInt8]] in
      if case .wrote(let bytes) = entry { [bytes] } else { [] }
    }
    let sent = SessionScripts.sent(bytes: written)
    if sent != step.sentWithModes {
      problems.append(
        "sent: \(dump(step.sentWithModes)) but the terminal got \(dump(sent))")
    }
    let received = SessionScripts.received(
      inputs.compactMap { if case .session(let input) = $0 { input } else { nil } })
    if received != step.received {
      problems.append(
        "received: \(dump(step.received)) but the driver gave \(dump(received))")
    }
    let read = inputs.filter {
      if case .session = $0 { false } else { true }
    }
    let expectedRead = try step.keysAndClipboard.map(Self.keyOrClipboard)
    if read != expectedRead {
      problems.append(
        "keys and clipboard: \(dump(expectedRead)) but the driver read \(dump(read))")
    }
    if !followsTypeScript {
      let expectedEntries = try step.terminal.map(Self.entry)
      let actualEntries = entries.map(Self.entry)
      if expectedEntries != actualEntries {
        problems.append(
          "terminal: \(dump(expectedEntries)) but the terminal did \(dump(actualEntries))"
        )
      }
    }
    return problems
  }

  /// A key or a clipboard packet of a transcript's received entries.
  private static func keyOrClipboard(_ json: JSONValue) throws -> Driver.Input {
    guard case .object(let fields) = json else {
      throw SessionScripts.Malformed(
        description: "a received entry that is not an object")
    }
    if case .string(let packet)? = fields["clipboard"] {
      return .clipboard(ClipboardPacket(payload: Array(packet.utf8)))
    }
    guard case .object(let key)? = fields["key"], case .string(let name)? = key["name"]
    else {
      throw SessionScripts.Malformed(description: "a key without a name")
    }
    var modifiers: Key.Modifiers = []
    let flags: [(String, Key.Modifiers)] = [
      ("shift", .shift), ("alt", .option), ("ctrl", .control), ("meta", .command),
    ]
    for (flag, modifier) in flags where key[flag] == .bool(true) {
      modifiers.insert(modifier)
    }
    var text: String?
    if case .string(let typed)? = key["text"] { text = typed }
    return .key(Key(name: name, text: text, modifiers: modifiers))
  }

  /// A terminal entry of a transcript.
  private static func entry(_ json: JSONValue) throws -> Entry {
    guard case .object(let fields) = json else {
      throw SessionScripts.Malformed(
        description: "a terminal entry that is not an object")
    }
    if let write = fields["write"] {
      return .write(SessionScripts.sent(bytes: [try SessionScripts.bytes(write)]))
    }
    if let failed = fields["failed"] {
      return .refused(SessionScripts.sent(bytes: [try SessionScripts.bytes(failed)]))
    }
    if case .array(let modes)? = fields["modes"], modes.count == 2 {
      var set: TerminalModes = []
      if modes[0] == .bool(true) { set.insert(.bracketedPaste) }
      if modes[1] == .bool(true) { set.insert(.kittyKeyboard) }
      return .modes(set)
    }
    if fields["restore"] == .bool(true) {
      return .restore
    }
    throw SessionScripts.Malformed(description: "a terminal entry of no known kind")
  }

  /// What the scripted terminal logged, as a transcript's entry.
  private static func entry(_ logged: ScriptedTerminal.Log.Entry) -> Entry {
    switch logged {
    case .wrote(let bytes): .write(SessionScripts.sent(bytes: [bytes]))
    case .refused(let bytes): .refused(SessionScripts.sent(bytes: [bytes]))
    case .modes(let modes): .modes(modes)
    case .restored: .restore
    }
  }

  private static func dump(_ value: some Any) -> String {
    String(customDumping: value)
  }

  // MARK: The scripts

  @Test(arguments: try SessionScripts.all().map(\.name))
  func `the script plays through the driver as the oracle recorded it`(name: String)
    async throws
  {
    let script = try #require(try SessionScripts.all().first { $0.name == name })
    let report = try await Self.play(script)
    #expect(report.leftOut == nil, "held back whole: \(report.leftOut ?? "")")
    #expect(report.differences.isEmpty, "\(report.differences.joined(separator: "\n"))")
  }

  @Test
  func `no script is held back whole, and only the handlers' half is held back`()
    async throws
  {
    var scripts = 0
    var whole = 0
    var fields: Set<String> = []
    for script in try SessionScripts.all() {
      let report = try await Self.play(script)
      scripts += 1
      #expect(report.leftOut == nil, "\(script.name) is held back whole")
      if report.heldBack.isEmpty { whole += 1 }
      fields.formUnion(report.heldBack.map(\.field))
    }
    // swiftlint:disable:next no_print
    print(
      "\(scripts) scripts played through the driver, \(whole) compared whole; "
        + "held back by field: \(fields.sorted().joined(separator: ", "))")
    #expect(scripts == 59)
    #expect(fields.isSubset(of: ["received.msg", "every step after the refusal"]))
  }
}

extension JSONValue {
  /// The object without `field`; any other value as it is.
  fileprivate func removing(_ field: String) -> JSONValue {
    guard case .object(var fields) = self else {
      return self
    }
    fields[field] = nil
    return .object(fields)
  }
}
