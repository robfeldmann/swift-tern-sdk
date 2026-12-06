import CustomDump
import TernCore
import TernSDKTesting
import TernWire
import Testing

@testable import TernSDK

/// ``TerminalDriver`` over a scripted terminal on a manual clock: the Rust SDK's session
/// tests that play the terminal's part, and the driver's rules of time, each shown by
/// where the clock stands when a call returns.
@Suite(.timeLimit(.minutes(1)))
struct TerminalDriverTests {
  typealias Driver = TerminalDriver<ProgramSession, ScriptedTerminal, ManualClock>

  private static let both: TerminalModes = [.bracketedPaste, .kittyKeyboard]
  private static let deviceAttributesAnswer = Array("\u{1B}[?62;22c".utf8)
  private static let escape: [UInt8] = [0x1B]

  private static func hello(credits: Int) -> [UInt8] {
    Array(
      (#"\#u{1B}_tsp;r;{"r":"hello","v":1,"term":"tern","ver":"0.4.3","#
        + #""kinds":["col","text","el"],"features":["flow","styles"],"apc":65536,"#
        + #""credits":\#(credits),"cols":100,"dark":false,"reduceMotion":false}\#u{1B}\"#)
        .utf8)
  }

  private static func event(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;e;\(body)\u{1B}\\".utf8)
  }

  private static func configuration(
    start: ProgramSession.Start = .afterReply(timeout: ProgramSession.helloTimeout)
  ) -> ProgramSession.Configuration {
    ProgramSession.Configuration(
      hello: HelloQuery(versions: [1], app: "demo"), start: start)
  }

  /// A terminal that answers the `hello` query with a reply granting `credits` and DA1.
  private static func answering(
    credits: Int, refusing: [[UInt8]] = [], wakes: Bool = false
  ) -> ScriptedTerminal {
    .answeringFirstQuery(
      with: [.bytes(hello(credits: credits) + deviceAttributesAnswer)],
      refusing: refusing, wakes: wakes)
  }

  private static func driver(
    _ terminal: consuming ScriptedTerminal, configuration: ProgramSession.Configuration,
    recorder: consuming SessionRecorder? = nil
  ) -> Driver {
    let clock = terminal.clock
    return Driver(
      value: ProgramSession(configuration), terminal: terminal, clock: clock,
      modes: both, recorder: recorder)
  }

  /// A driver whose handshake `terminal` answered, and what that handed out.
  private static func connected(
    _ terminal: consuming ScriptedTerminal, recorder: consuming SessionRecorder? = nil
  ) async throws(TerminalError) -> Driver {
    var driver = driver(terminal, configuration: configuration(), recorder: recorder)
    try await driver.start()
    _ = try await driver.next(timeout: .seconds(10))
    return driver
  }

  private static func text(_ bytes: [UInt8]) -> String {
    String(validating: bytes, as: UTF8.self) ?? "\(bytes)"
  }

  /// Checks that the driver's next call with `timeout` hands out `expected`.
  private static func expectNext(
    _ driver: inout Driver, timeout: Duration?, _ expected: [Driver.Input],
    fileID: StaticString = #fileID, filePath: StaticString = #filePath,
    line: UInt = #line, column: UInt = #column
  ) async throws(TerminalError) {
    let inputs = try await driver.next(timeout: timeout)
    expectNoDifference(
      inputs, expected, fileID: fileID, filePath: filePath, line: line, column: column)
  }

  private static func textView(_ text: String) -> SurfaceRegions {
    let node = Node(
      id: "", kind: Kind(rawValue: "text"),
      props: ["key": .string("t"), "text": .string(text)], children: [])
    return SurfaceRegions(
      main: Node(id: "", kind: Kind(rawValue: "col"), props: [:], children: [node]))
  }

  /// The entries logged since `count` of them, with each write as text.
  private static func since(_ count: Int, in log: ScriptedTerminal.Log) -> [String] {
    log.entries.dropFirst(count).map { entry in
      switch entry {
      case .wrote(let bytes): "wrote " + text(bytes)
      case .refused(let bytes): "refused " + text(bytes)
      case .modes(let modes): "modes \(modes.rawValue)"
      case .restored: "restored"
      }
    }
  }

  /// What a driver hands out for two unbounded calls of `next` in a task the test
  /// cancels, once `connected` or, with `waiting`, a little after the first call began,
  /// and whether the close after them drained a late byte. A cancelled task's second
  /// call returns at once, since its wake stays set.
  private static func cancelledNext(waiting: Bool) async throws -> ([Driver.Input], Bool)
  {
    let (connected, connecting) = AsyncStream<Void>.makeStream()
    let (gate, _) = AsyncStream<Void>.makeStream()
    let task = Task {
      let terminal = Self.answering(credits: 2, wakes: true)
      let pending = terminal.pending
      var driver = try await Self.connected(terminal)
      connecting.yield()
      if !waiting {
        // Ends when the task is cancelled.
        for await _ in gate {}
      }
      var inputs = try await driver.next(timeout: nil)
      inputs += try await driver.next(timeout: nil)
      pending.steps.append(.bytes(Array("x".utf8), after: .milliseconds(10)))
      try await driver.close()
      return (inputs, pending.steps.isEmpty)
    }
    for await _ in connected {
      break
    }
    if waiting {
      try await Task.sleep(for: .milliseconds(50))
    }
    task.cancel()
    return try await task.value
  }

  /// Connects over a scripted terminal that checks, at every read, that it runs on
  /// `actor`, then reads a key; the key.
  fileprivate static func readKey(
    on actor: any Actor, isolation: isolated (any Actor)? = #isolation
  ) async throws -> [DriverInput<ProgramSessionInput>] {
    let terminal = OnActorTerminal(scripted: Self.answering(credits: 2), actor: actor)
    let (pending, clock) = (terminal.scripted.pending, terminal.scripted.clock)
    var driver = TerminalDriver(
      value: ProgramSession(Self.configuration()), terminal: terminal, clock: clock,
      modes: Self.both, recorder: nil)
    try await driver.start()
    _ = try await driver.next(timeout: .seconds(10))
    pending.steps.append(.bytes(Array("x".utf8)))
    let inputs = try await driver.next(timeout: nil)
    try await driver.close()
    return inputs
  }

  // MARK: The Rust SDK's session tests

  @Test func `a wake ends an unbounded wait`() async throws {
    let terminal = Self.answering(credits: 4, wakes: true)
    let clock = terminal.clock
    var driver = try await Self.connected(terminal)
    let before = clock.now
    let waker = driver.waker
    try #require(waker).wake()
    let inputs = try await driver.next(timeout: nil)
    expectNoDifference(inputs, [])
    #expect(clock.now == before)
  }

  @Test func `the handshake reads the reply and turns the modes on`() async throws {
    let terminal = Self.answering(credits: 3)
    let log = terminal.log
    let driver = try await Self.connected(terminal)
    #expect(driver.value.capabilities?.credits == 3)
    #expect(driver.value.capabilities?.columns == 100)
    #expect(driver.value.capabilities?.features.contains(.flow) == true)
    #expect(
      Self.text(log.written)
        == #"\#u{1B}_tsp;q;{"app":"demo","q":"hello","v":[1]}\#u{1B}\"#
        + "\u{1B}[c\u{1B}[?2004h\u{1B}[>1u")
    #expect(!log.entries.contains(.restored))
  }

  @Test func `a DA1 answer first means no Tern and restores the terminal`() async throws {
    let terminal = ScriptedTerminal.answeringFirstQuery(
      with: [.bytes(Self.deviceAttributesAnswer + Self.hello(credits: 2))])
    let log = terminal.log
    var driver = Self.driver(terminal, configuration: Self.configuration())
    try await driver.start()
    _ = try await driver.next(timeout: .seconds(10))
    #expect(driver.value.phase == .notTern(.deviceAttributesFirst))
    #expect(log.entries.last == .restored)
    #expect(Self.text(log.written).hasSuffix("\u{1B}[c"))
    #expect(!log.entries.contains(.modes(Self.both)))
  }

  @Test func `silence times the handshake out and restores the terminal`() async throws {
    let terminal = ScriptedTerminal()
    let (log, clock) = (terminal.log, terminal.clock)
    var driver = Self.driver(
      terminal,
      configuration: Self.configuration(start: .afterReply(timeout: .milliseconds(40))))
    try await driver.start()
    let inputs = try await driver.next(timeout: nil)
    expectNoDifference(inputs, [.session(.handshake(.notTern(.unanswered)))])
    #expect(log.entries.last == .restored)
    #expect(clock.now == .init(offset: .milliseconds(40)))
  }

  @Test func `a lone Escape becomes a key 30 ms after its bytes`() async throws {
    let terminal = Self.answering(credits: 2)
    let (pending, clock) = (terminal.pending, terminal.clock)
    var driver = try await Self.connected(terminal)
    let before = clock.now
    pending.steps.append(.bytes(Self.escape))
    let inputs = try await driver.next(timeout: .seconds(10))
    expectNoDifference(inputs, [.key(Key(name: "escape"))])
    #expect(clock.now == before.advanced(by: .milliseconds(30)))
  }

  @Test func `close flushes the stored view, closes the surfaces, and restores`()
    async throws
  {
    let terminal = Self.answering(credits: 1)
    let log = terminal.log
    var driver = try await Self.connected(terminal)
    let (flow, opened) = try driver.value.openSurface(.init(mode: .flow))
    try await driver.write(opened)
    let (_, full) = try driver.value.openSurface(.init(id: "full", keep: false))
    try await driver.write(full)
    try await driver.write(driver.value.render(Self.textView("1"), on: flow))
    try await driver.write(driver.value.render(Self.textView("12"), on: flow))
    let blocked = driver.value.isBlocked(flow)
    #expect(blocked)
    let count = log.entries.count
    try await driver.close()
    expectNoDifference(
      Self.since(count, in: log),
      [
        #"wrote \#u{1B}_tsp;f;{"ops":[["text","main.t","append","2"]],"s":2,"sf":"s1"}"#
          + "\u{1B}\\",
        #"wrote \#u{1B}_tsp;x;{"id":"s1","keep":true}\#u{1B}\"#,
        #"wrote \#u{1B}_tsp;x;{"id":"full","keep":false}\#u{1B}\"#,
        "wrote \u{1B}[<u\u{1B}[?2004l",
        "modes 0",
        "restored",
      ])
  }

  @Test func `the handshake keeps the input after the reply, in order`() async throws {
    let batch =
      Self.hello(credits: 2) + Self.deviceAttributesAnswer
      + Array("\u{1B}[200~paste\u{1B}[201~".utf8)
      + Self.event(#"{"ev":"theme","dark":true}"#)
    let terminal = ScriptedTerminal.answeringFirstQuery(with: [.bytes(batch)])
    var driver = Self.driver(terminal, configuration: Self.configuration())
    try await driver.start()
    let inputs = try await driver.next(timeout: .seconds(10))
    let after = inputs.filter {
      switch $0 {
      case .key, .session(.event): true
      default: false
      }
    }
    #expect(after.count == 2)
    #expect(after.first == .key(Key(name: "paste", text: "paste")))
    guard case .session(.event)? = after.last else {
      Issue.record("no event after the paste: \(after)")
      return
    }
    #expect(driver.value.capabilities?.dark == true)
  }

  @Test func `inputs handed back come out first, in order, with no read`() async throws {
    let terminal = Self.answering(credits: 2)
    let (pending, clock) = (terminal.pending, terminal.clock)
    var driver = try await Self.connected(terminal)
    pending.steps += [.bytes(Array("z".utf8), after: .milliseconds(5))]
    let (a, b) = (Key(name: "a", text: "a"), Key(name: "b", text: "b"))
    let early = clock.now
    driver.handBack([.key(a), .ended, .key(b)])
    try await Self.expectNext(&driver, timeout: nil, [.key(a), .key(b)])
    #expect(clock.now == early)
    #expect(pending.steps.count == 1)
    try await Self.expectNext(&driver, timeout: nil, [.key(Key(name: "z", text: "z"))])
    #expect(clock.now == early.advanced(by: .milliseconds(5)))
  }

  @Test func `inputs handed back later go ahead of ones handed back before`() async throws
  {
    let terminal = Self.answering(credits: 2)
    let pending = terminal.pending
    var driver = try await Self.connected(terminal)
    pending.steps += [.bytes(Array("xy".utf8))]
    let first = try await driver.next(timeout: nil)
    let (a, b) = (Key(name: "a", text: "a"), Key(name: "b", text: "b"))
    driver.handBack(first)
    driver.handBack([.key(a)])
    driver.handBack([.key(b)])
    try await Self.expectNext(&driver, timeout: nil, [.key(b), .key(a)] + first)
  }

  @Test func `a driver gives its terminal up restored once there is no Tern`()
    async throws
  {
    let terminal = ScriptedTerminal()
    let log = terminal.log
    var driver = Self.driver(
      terminal,
      configuration: Self.configuration(start: .afterReply(timeout: .milliseconds(40))))
    try await driver.start()
    _ = try await driver.next(timeout: nil)
    var taken = driver.takeTerminal()
    #expect(log.entries.last == .restored)
    try await taken.write(Array("plain".utf8))
    #expect(Self.text(log.written).hasSuffix("plain"))
    #expect(log.entries.filter { $0 == .restored }.count == 1)
  }

  @Test func `close writes x and restores when the last frame and the resets fail`()
    async throws
  {
    let terminal = Self.answering(credits: 1)
    let (log, pending) = (terminal.log, terminal.pending)
    var driver = try await Self.connected(terminal)
    let (flow, opened) = try driver.value.openSurface(.init(mode: .flow))
    try await driver.write(opened)
    try await driver.write(driver.value.render(Self.textView("a"), on: flow))
    try await driver.write(driver.value.render(Self.textView("ab"), on: flow))
    pending.refusals += [Array("\u{1B}_tsp;f;".utf8), Array("\u{1B}[<u".utf8)]
    let count = log.entries.count
    var thrown: TerminalError?
    do {
      try await driver.close()
    } catch {
      thrown = error
    }
    #expect(thrown == .system(.write, code: 5))
    let after = Self.since(count, in: log)
    #expect(after.first?.hasPrefix("refused \u{1B}_tsp;f;") == true)
    expectNoDifference(
      Array(after.dropFirst()),
      [
        #"wrote \#u{1B}_tsp;x;{"id":"s1","keep":true}\#u{1B}\"#,
        "refused \u{1B}[<u\u{1B}[?2004l",
        "modes 0",
        "restored",
      ])
  }

  @Test func `failed mode setup resets the modes it tried and restores`() async throws {
    let terminal = Self.answering(credits: 2, refusing: [Array("\u{1B}[?2004h".utf8)])
    let log = terminal.log
    var driver = Self.driver(terminal, configuration: Self.configuration())
    try await driver.start()
    await #expect(throws: TerminalError.system(.write, code: 5)) {
      _ = try await driver.next(timeout: .seconds(10))
    }
    let count = log.entries.count
    try await driver.close()
    expectNoDifference(
      Self.since(count, in: log), ["wrote \u{1B}[<u\u{1B}[?2004l", "modes 0", "restored"])
  }

  @Test func `short polls do not flush input, and a poll releases an acknowledged frame`()
    async throws
  {
    let terminal = Self.answering(credits: 1)
    let (log, pending) = (terminal.log, terminal.pending)
    var driver = try await Self.connected(terminal)
    pending.steps.append(.bytes(Self.escape))
    try await Self.expectNext(&driver, timeout: .zero, [])
    try await Self.expectNext(&driver, timeout: .milliseconds(1), [])
    pending.steps.append(.bytes(Array("[A".utf8)))
    try await Self.expectNext(&driver, timeout: .zero, [.key(Key(name: "up"))])

    let (flow, opened) = try driver.value.openSurface(.init(mode: .flow))
    try await driver.write(opened)
    try await driver.write(driver.value.render(Self.textView("a"), on: flow))
    try await driver.write(driver.value.render(Self.textView("ab"), on: flow))
    let count = log.entries.count
    pending.steps.append(.bytes(Self.event(#"{"ev":"ack","sf":"s1","s":1}"#)))
    _ = try await driver.next(timeout: .zero)
    let frames = Self.since(count, in: log).filter { $0.hasPrefix("wrote \u{1B}_tsp;f;") }
    #expect(frames.count == 1)
    #expect(frames.first?.contains(#""s":2"#) == true)
  }

  // MARK: The rules of time

  @Test
  func `a poll reads once, so ready bytes that decode to nothing wait for the next`()
    async throws
  {
    let terminal = Self.answering(credits: 2)
    let pending = terminal.pending
    var driver = try await Self.connected(terminal)
    pending.steps += [.bytes(Array("\u{1B}[".utf8)), .bytes(Array("A".utf8))]
    try await Self.expectNext(&driver, timeout: .zero, [])
    try await Self.expectNext(&driver, timeout: .zero, [.key(Key(name: "up"))])
  }

  @Test func `wakes before a held Escape do not hold it open`() async throws {
    let terminal = Self.answering(credits: 2)
    let (pending, clock) = (terminal.pending, terminal.clock)
    var driver = try await Self.connected(terminal)
    let before = clock.now
    pending.steps += [
      .bytes(Self.escape), .woken(after: .milliseconds(20)),
      .woken(after: .milliseconds(20)),
    ]
    try await Self.expectNext(&driver, timeout: nil, [])
    #expect(clock.now == before.advanced(by: .milliseconds(20)))
    try await Self.expectNext(&driver, timeout: nil, [.key(Key(name: "escape"))])
    #expect(clock.now == before.advanced(by: .milliseconds(30)))
  }

  @Test func `a read that ends early does not move the hello wait`() async throws {
    let terminal = ScriptedTerminal(steps: [.interrupted(after: .milliseconds(400))])
    let clock = terminal.clock
    var driver = Self.driver(terminal, configuration: Self.configuration())
    try await driver.start()
    let inputs = try await driver.next(timeout: nil)
    expectNoDifference(inputs, [.session(.handshake(.notTern(.unanswered)))])
    #expect(clock.now == .init(offset: .seconds(1)))
  }

  @Test func `a caller's timeout runs out across a read that ends early`() async throws {
    let terminal = Self.answering(credits: 2)
    let (pending, clock) = (terminal.pending, terminal.clock)
    var driver = try await Self.connected(terminal)
    let before = clock.now
    pending.steps.append(.interrupted(after: .milliseconds(40)))
    try await Self.expectNext(&driver, timeout: .milliseconds(100), [])
    #expect(clock.now == before.advanced(by: .milliseconds(100)))
  }

  @Test func `a stream of wakes does not hold the hello wait open`() async throws {
    let terminal = ScriptedTerminal(
      steps: Array(repeating: .woken(after: .milliseconds(300)), count: 5))
    let clock = terminal.clock
    var driver = Self.driver(terminal, configuration: Self.configuration())
    try await driver.start()
    var calls = 0
    while driver.value.phase == .waiting, calls < 10 {
      _ = try await driver.next(timeout: nil)
      calls += 1
    }
    #expect(driver.value.phase == .notTern(.unanswered))
    #expect(calls == 4)
    #expect(clock.now == .init(offset: .seconds(1)))
  }

  // MARK: Refusals and ends

  @Test func `a refused hello query ends the handshake and restores the terminal`()
    async throws
  {
    let terminal = ScriptedTerminal(refusing: [Array("\u{1B}_tsp;q;".utf8)])
    let log = terminal.log
    var driver = Self.driver(terminal, configuration: Self.configuration())
    await #expect(throws: TerminalError.system(.write, code: 5)) {
      try await driver.start()
    }
    #expect(driver.value.phase == .notTern(.queryRefused))
    let inputs = try await driver.next(timeout: .zero)
    #expect(inputs.contains(.session(.handshake(.notTern(.queryRefused)))))
    #expect(log.entries.last == .restored)
  }

  @Test func `a driver dropped without its close leaves the modes off`() async throws {
    let terminal = Self.answering(credits: 2)
    let log = terminal.log
    do {
      _ = try await Self.connected(terminal)
    }
    #expect(log.entries.suffix(2) == [.wrote(Self.both.resets), .restored])
  }

  @Test func `the end of the input comes after what is in hand, and again`() async throws
  {
    let terminal = Self.answering(credits: 2)
    let pending = terminal.pending
    var driver = try await Self.connected(terminal)
    pending.steps += [.bytes(Array("x".utf8)), .closed]
    try await Self.expectNext(&driver, timeout: nil, [.key(Key(name: "x", text: "x"))])
    try await Self.expectNext(&driver, timeout: nil, [.ended])
    try await Self.expectNext(&driver, timeout: nil, [.ended])
  }

  @Test
  func `close drains what arrives for 50 ms, so late replies never reach the shell`()
    async throws
  {
    let terminal = Self.answering(credits: 2)
    let (pending, clock) = (terminal.pending, terminal.clock)
    let driver = try await Self.connected(terminal)
    let before = clock.now
    pending.steps += [
      .bytes(Self.event(#"{"e":"close","id":"a"}"#), after: .milliseconds(10)),
      .bytes(Array("x".utf8), after: .milliseconds(60)),
    ]
    try await driver.close()
    #expect(pending.steps == [.bytes(Array("x".utf8), after: .milliseconds(20))])
    #expect(clock.now == before.advanced(by: .milliseconds(50)))
  }

  @Test func `a wake left pending at close is read through, and the drain records`()
    async throws
  {
    let lines = RecordedLines()
    let recorder = SessionRecorder(write: { lines.lines.append($0) }, milliseconds: { 0 })
    let terminal = Self.answering(credits: 2, wakes: true)
    let (pending, clock) = (terminal.pending, terminal.clock)
    let driver = try await Self.connected(terminal, recorder: recorder)
    let before = clock.now
    driver.waker?.wake()
    pending.steps.append(
      .bytes(Self.event(#"{"e":"close","id":"a"}"#), after: .milliseconds(10)))
    try await driver.close()
    #expect(pending.steps.isEmpty)
    #expect(lines.lines.last?.contains(#""id":"a""#) == true)
    #expect(clock.now == before.advanced(by: .milliseconds(50)))
  }

  @Test func `wakes that keep coming do not hold the drain past 50 ms`() async throws {
    // Each read that gives a wake takes it, and the scripted terminal moves its clock by
    // the wake's delay, as a tty's read lasts until the wake comes.
    let terminal = Self.answering(credits: 2, wakes: true)
    let (pending, clock) = (terminal.pending, terminal.clock)
    let driver = try await Self.connected(terminal)
    let before = clock.now
    pending.steps += Array(repeating: .woken(after: .milliseconds(10)), count: 10)
    try await driver.close()
    #expect(pending.steps.count == 5)
    #expect(clock.now == before.advanced(by: .milliseconds(50)))
  }

  // MARK: Keys

  @Test func `the hold on undecided input runs from the last bytes read`() async throws {
    let terminal = Self.answering(credits: 2)
    let (pending, clock) = (terminal.pending, terminal.clock)
    var driver = try await Self.connected(terminal)
    let before = clock.now
    pending.steps += [
      .bytes(Self.escape), .bytes(Array("[".utf8), after: .milliseconds(20)),
      .bytes(Array("A".utf8), after: .milliseconds(20)),
    ]
    try await Self.expectNext(&driver, timeout: .seconds(1), [.key(Key(name: "up"))])
    #expect(clock.now == before.advanced(by: .milliseconds(40)))
  }

  @Test func `an Escape held when the handshake times out is a key of its own`()
    async throws
  {
    let terminal = ScriptedTerminal(steps: [
      .bytes(Self.escape, after: .milliseconds(100)),
      .bytes(Array("x".utf8), after: .milliseconds(4_900)),
    ])
    let clock = terminal.clock
    var driver = Self.driver(terminal, configuration: Self.configuration())
    try await driver.start()
    try await Self.expectNext(
      &driver, timeout: nil,
      [.session(.handshake(.notTern(.unanswered))), .key(Key(name: "escape"))])
    #expect(clock.now == .init(offset: .seconds(1)))
    try await Self.expectNext(&driver, timeout: nil, [.key(Key(name: "x", text: "x"))])
    #expect(clock.now == .init(offset: .seconds(5)))
  }

  @Test func `key bytes still undecided when the input ends are dropped`() async throws {
    // As the Rust and Python SDKs do; the Go SDK flushes them as keys first.
    let terminal = Self.answering(credits: 2)
    let pending = terminal.pending
    var driver = try await Self.connected(terminal)
    pending.steps += [.bytes(Array("q\u{1B}".utf8)), .closed]
    try await Self.expectNext(&driver, timeout: nil, [.key(Key(name: "q", text: "q"))])
    try await Self.expectNext(&driver, timeout: nil, [.ended])
  }

  // MARK: Cancellation

  @Test func `a next cancelled while it waits hands out nothing, and close still drains`()
    async throws
  {
    let (inputs, drained) = try await Self.cancelledNext(waiting: true)
    expectNoDifference(inputs, [])
    #expect(drained)
  }

  @Test
  func `a next called in a cancelled task hands out nothing, and close still drains`()
    async throws
  {
    let (inputs, drained) = try await Self.cancelledNext(waiting: false)
    expectNoDifference(inputs, [])
    #expect(drained)
  }

  // MARK: Isolation

  @MainActor
  @Test func `the terminal reads on the caller's main actor`() async throws {
    let inputs = try await Self.readKey(on: MainActor.shared)
    expectNoDifference(inputs, [.key(Key(name: "x", text: "x"))])
  }

  @Test func `the terminal reads on the caller's own actor`() async throws {
    let reader = KeyReader()
    let inputs = try await reader.readKey()
    expectNoDifference(inputs, [.key(Key(name: "x", text: "x"))])
  }
}

/// The lines a test's recorder wrote.
private final class RecordedLines {
  var lines: [String] = []
}

/// An actor that drives a session on itself.
private actor KeyReader {
  func readKey() async throws -> [DriverInput<ProgramSessionInput>] {
    try await TerminalDriverTests.readKey(on: self)
  }
}

/// A scripted terminal whose reads stop the test unless they run on `actor`.
private struct OnActorTerminal: Terminal, ~Copyable {
  var scripted: ScriptedTerminal
  let actor: any Actor

  var waker: (any TerminalWaker)? { scripted.waker }
  var size: TerminalSize? { scripted.size }

  mutating func write(_ bytes: [UInt8]) async throws(TerminalError) {
    try await scripted.write(bytes)
  }

  mutating func read(timeout: Duration?) async throws(TerminalError) -> TerminalRead {
    actor.preconditionIsolated("the terminal read off the caller's actor")
    return try await scripted.read(timeout: timeout)
  }

  mutating func noteModes(_ modes: TerminalModes) {
    scripted.noteModes(modes)
  }

  mutating func restore() throws(TerminalError) {
    try scripted.restore()
  }
}
