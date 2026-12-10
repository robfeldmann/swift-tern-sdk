import Clocks
import CustomDump
import TernCore
import TernSDKTesting
import TernWire
import Testing

@testable import TernSDK

/// A recording of sessions the driver plays over a scripted terminal on a test clock:
/// the lines `TERN_TSP_RECORD` has the Rust SDK write for the same session, each stamped
/// with where the clock stands, in the order the driver wrote and read.
@Suite(.timeLimit(.minutes(1)))
struct TerminalDriverRecordingTests {
  typealias Driver = TerminalDriver<ProgramSession, ScriptedTerminal, TestClock<Duration>>

  /// The lines a recorder gave, shared with the test.
  final class Sink {
    var lines: [String] = []
  }

  private static let deviceAttributesAnswer = Array("\u{1B}[?62;22c".utf8)

  /// What the whole session records: the keys, the answer to DA1 and the mode writes are
  /// not the protocol's, so they are not here; the frame the terminal refused is, since
  /// it was written to; and the event that arrives while `close` drains is, after the
  /// `x` it follows.
  private static let wholeSession = [
    #"{"t":0,"dir":"out","verb":"q","params":{},"body":{"app":"demo","q":"hello","v":[1]}}"#,
    #"{"t":5,"dir":"in","verb":"r","params":{},"body":{"apc":65536,"cols":100,"#
      + #""credits":2,"dark":false,"features":["flow","styles","blobs"],"#
      + #""kinds":["col","text","el"],"r":"hello","reduceMotion":false,"term":"tern","#
      + #""v":1,"ver":"0.4.3"}}"#,
    #"{"t":5,"dir":"out","verb":"o","params":{},"body":{"id":"s1","mode":"flow"}}"#,
    #"{"t":5,"dir":"out","verb":"f","params":{},"body":{"ops":[["add","main","s1",null,"#
      + #"{"c":[{"id":"main.t","k":"text","p":{"key":"t","text":"hi"}}],"#
      + #""id":"main","k":"col"}]],"s":1,"sf":"s1"}}"#,
    #"{"t":20,"dir":"in","verb":"e","params":{},"body":{"dark":true,"ev":"theme"}}"#,
    #"{"t":20,"dir":"out","verb":"f","params":{},"#
      + #""body":{"ops":[["text","main.t","append","!"]],"s":2,"sf":"s1"}}"#,
    #"{"t":20,"dir":"out","verb":"f","params":{},"#
      + #""body":{"ops":[["text","main.t","append","!"]],"s":2,"sf":"s1"}}"#,
    #"{"t":20,"dir":"out","verb":"x","params":{},"body":{"id":"s1","keep":true}}"#,
    #"{"t":40,"dir":"in","verb":"e","params":{},"body":{"dark":false,"ev":"theme"}}"#,
  ]

  private static func hello(credits: Int) -> [UInt8] {
    Array(
      (#"\#u{1B}_tsp;r;{"r":"hello","v":1,"term":"tern","ver":"0.4.3","#
        + #""kinds":["col","text","el"],"features":["flow","styles","blobs"],"apc":65536,"#
        + #""credits":\#(credits),"cols":100,"dark":false,"reduceMotion":false}\#u{1B}\"#)
        .utf8)
  }

  private static func event(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;e;\(body)\u{1B}\\".utf8)
  }

  /// The clock's reading in milliseconds, as the recorder stamps lines.
  private static func milliseconds(_ instant: TestClock<Duration>.Instant) -> Int {
    let (seconds, attoseconds) = TestClock<Duration>.Instant().duration(to: instant)
      .components
    return Int(seconds) * 1_000 + Int(attoseconds / 1_000_000_000_000_000)
  }

  /// A driver over `terminal` that records into `sink`, with the stamps of the clock.
  private static func driver(_ terminal: consuming ScriptedTerminal, _ sink: Sink)
    -> Driver
  {
    let clock = terminal.clock
    let recorder = SessionRecorder(
      write: { sink.lines.append($0) }, milliseconds: { milliseconds(clock.now) })
    return Driver(
      value: ProgramSession(
        SessionConfiguration(hello: HelloQuery(versions: [1], app: "demo"))),
      terminal: terminal, clock: clock, modes: [.bracketedPaste, .kittyKeyboard],
      recorder: recorder)
  }

  private static func textView(_ text: String) -> SurfaceRegions {
    let node = Node(
      id: "", kind: Kind(rawValue: "text"),
      props: ["key": .string("t"), "text": .string(text)], children: [])
    return SurfaceRegions(
      main: Node(id: "", kind: Kind(rawValue: "col"), props: [:], children: [node]))
  }

  @Test
  func `a session's recording holds what the driver wrote and read, in order`()
    async throws
  {
    let sink = Sink()
    let terminal = ScriptedTerminal.answeringFirstQuery(
      with: [
        .bytes(
          Self.hello(credits: 2) + Self.deviceAttributesAnswer, after: .milliseconds(5))
      ])
    let pending = terminal.pending
    var driver = Self.driver(terminal, sink)
    try await driver.start()
    _ = try await driver.next(timeout: .seconds(10))
    let (flow, opened) = try driver.value.openSurface(.init(mode: .flow))
    try await driver.write(opened)
    try await driver.write(driver.value.render(Self.textView("hi"), on: flow))
    pending.steps += [
      .bytes(Array("a".utf8), after: .milliseconds(10)),
      .bytes(Self.event(#"{"ev":"theme","dark":true}"#), after: .milliseconds(5)),
    ]
    _ = try await driver.next(timeout: .seconds(10))
    _ = try await driver.next(timeout: .seconds(10))
    pending.refusals.append(Array("\u{1B}_tsp;f;".utf8))
    await #expect(throws: TerminalError.system(.write, code: 5)) {
      try await driver.write(driver.value.render(Self.textView("hi!"), on: flow))
    }
    pending.steps.append(
      .bytes(Self.event(#"{"ev":"theme","dark":false}"#), after: .milliseconds(20)))
    try await driver.close()
    expectNoDifference(sink.lines, Self.wholeSession)
  }

  @Test
  func `a next cancelled while it waits loses no line, and close records the drain`()
    async throws
  {
    let (connected, connecting) = AsyncStream<Void>.makeStream()
    let task = Task {
      let sink = Sink()
      let terminal = ScriptedTerminal.answeringFirstQuery(
        with: [
          .bytes(
            Self.hello(credits: 2) + Self.deviceAttributesAnswer, after: .milliseconds(5))
        ],
        wakes: true)
      let pending = terminal.pending
      var driver = Self.driver(terminal, sink)
      try await driver.start()
      _ = try await driver.next(timeout: .seconds(10))
      let (_, opened) = try driver.value.openSurface(.init(mode: .flow))
      try await driver.write(opened)
      pending.steps.append(
        .bytes(Self.event(#"{"ev":"theme","dark":true}"#), after: .milliseconds(10)))
      _ = try await driver.next(timeout: nil)
      connecting.yield()
      // Ends when the task is cancelled, so the next call is a cancelled one.
      for await _ in AsyncStream<Void>.makeStream().stream {}
      let inputs = try await driver.next(timeout: nil)
      pending.steps.append(
        .bytes(Self.event(#"{"ev":"theme","dark":false}"#), after: .milliseconds(10)))
      try await driver.close()
      return (inputs, sink.lines)
    }
    for await _ in connected {
      break
    }
    task.cancel()
    let (inputs, lines) = try await task.value
    expectNoDifference(inputs, [])
    expectNoDifference(
      lines.map { $0.split(separator: ",").prefix(3).joined(separator: ",") },
      [
        #"{"t":0,"dir":"out","verb":"q""#,
        #"{"t":5,"dir":"in","verb":"r""#,
        #"{"t":5,"dir":"out","verb":"o""#,
        #"{"t":15,"dir":"in","verb":"e""#,
        #"{"t":15,"dir":"out","verb":"x""#,
        #"{"t":25,"dir":"in","verb":"e""#,
      ])
  }

  @Test
  func `a terminal that is not Tern leaves the query alone in the recording`()
    async throws
  {
    let sink = Sink()
    let terminal = ScriptedTerminal.answeringFirstQuery(
      with: [.bytes(Self.deviceAttributesAnswer, after: .milliseconds(3))])
    var driver = Self.driver(terminal, sink)
    try await driver.start()
    _ = try await driver.next(timeout: .seconds(10))
    try await driver.close()
    expectNoDifference(
      sink.lines,
      [
        #"{"t":0,"dir":"out","verb":"q","params":{},"body":{"app":"demo","q":"hello","v":[1]}}"#
      ])
  }

  @Test
  func `an event is recorded before the write it causes`() async throws {
    let sink = Sink()
    let terminal = ScriptedTerminal.answeringFirstQuery(
      with: [.bytes(Self.hello(credits: 1) + Self.deviceAttributesAnswer)])
    let pending = terminal.pending
    var driver = Self.driver(terminal, sink)
    try await driver.start()
    _ = try await driver.next(timeout: .seconds(10))
    let (flow, opened) = try driver.value.openSurface(.init(mode: .flow))
    try await driver.write(opened)
    try await driver.write(driver.value.render(Self.textView("a"), on: flow))
    // The one credit is spent, so this frame waits for the acknowledgement.
    try await driver.write(driver.value.render(Self.textView("ab"), on: flow))
    pending.steps.append(.bytes(Self.event(#"{"ev":"ack","sf":"s1","s":1}"#)))
    _ = try await driver.next(timeout: .seconds(10))
    try await driver.close()
    expectNoDifference(
      sink.lines.dropFirst(2).map { $0.split(separator: ",").dropFirst(1).prefix(2) }
        .map { $0.joined(separator: ",") },
      [
        #""dir":"out","verb":"o""#, #""dir":"out","verb":"f""#, #""dir":"in","verb":"e""#,
        #""dir":"out","verb":"f""#, #""dir":"out","verb":"x""#,
      ])
    #expect(sink.lines[5].contains(#""ops":[["text","main.t","append","b"]],"s":2"#))
  }

  @Test
  func
    `a blob offered twice is recorded once, with its mime, and the query and its answer too`()
    async throws
  {
    let sink = Sink()
    let blob = Blob(mime: "text/plain", bytes: Array("hello".utf8))
    let id = blob.id
    let terminal = ScriptedTerminal.answeringFirstQuery(
      with: [.bytes(Self.hello(credits: 2) + Self.deviceAttributesAnswer)])
    let pending = terminal.pending
    var driver = Self.driver(terminal, sink)
    try await driver.start()
    _ = try await driver.next(timeout: .seconds(10))
    try await driver.write(driver.value.offer(blob).response)
    try await driver.write(driver.value.offer(blob).response)
    try await driver.write(driver.value.askForBlobs([id, "ff"]))
    pending.steps.append(
      .bytes(Array("\u{1B}_tsp;r;{\"r\":\"blobs\",\"have\":[\"\(id)\"]}\u{1B}\\".utf8)))
    let inputs = try await driver.next(timeout: .seconds(10))
    guard case .session(.blobs)? = inputs.first, inputs.count == 1 else {
      Issue.record("not the answer to the blobs query: \(inputs)")
      return
    }
    try await driver.close()
    expectNoDifference(
      sink.lines,
      [
        #"{"t":0,"dir":"out","verb":"q","params":{},"body":{"app":"demo","q":"hello","v":[1]}}"#,
        #"{"t":0,"dir":"in","verb":"r","params":{},"body":{"apc":65536,"cols":100,"#
          + #""credits":2,"dark":false,"features":["flow","styles","blobs"],"#
          + #""kinds":["col","text","el"],"r":"hello","reduceMotion":false,"term":"tern","#
          + #""v":1,"ver":"0.4.3"}}"#,
        #"{"t":0,"dir":"out","verb":"b","params":{"mime":"text/plain"},"body":"aGVsbG8="}"#,
        #"{"t":0,"dir":"out","verb":"q","params":{},"body":{"ids":["\#(id)","ff"],"#
          + #""q":"blobs"}}"#,
        #"{"t":0,"dir":"in","verb":"r","params":{},"body":{"have":["\#(id)"],"r":"blobs"}}"#,
      ])
  }
}
