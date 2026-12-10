import Clocks
import CustomDump
import TernCore
import TernSDKTesting
import TernWire
import Testing

@testable import TernSDK

/// What a scripted terminal saw of the isolation its reads ran on, how many reads and
/// writes there were, and whether its writes wait.
final class ReadWatch {
  /// The isolation of each read, in order, nil for none.
  private(set) var isolations: [ObjectIdentifier?] = []
  /// How many entries the terminal's log held when each read began, in order.
  private(set) var entriesAtRead: [Int] = []
  /// How many writes began.
  private(set) var writes = 0
  /// Whether a write that begins waits until this is false again before it is made.
  var holdsWrites = false

  /// How many reads began.
  var reads: Int { isolations.count }

  /// Notes a read on `isolation` that began with `entries` entries in the log.
  func record(_ isolation: (any Actor)?, entries: Int) {
    isolations.append(isolation.map { ObjectIdentifier($0) })
    entriesAtRead.append(entries)
  }

  /// Notes a write, and waits while writes are held.
  func write() async {
    writes += 1
    while holdsWrites, !Task.isCancelled {
      await Task.yield()
    }
  }

  /// Waits, giving way to other tasks on this isolation, until `count` reads began.
  ///
  /// - Throws: `CancellationError` when the task is cancelled first, as a test's time
  ///   limit cancels it.
  func waitForReads(_ count: Int) async throws {
    while reads < count {
      try Task.checkCancellation()
      await Task.yield()
    }
  }

  /// Waits, giving way to other tasks on this isolation, until `count` writes began.
  ///
  /// - Throws: `CancellationError` when the task is cancelled first.
  func waitForWrites(_ count: Int) async throws {
    while writes < count {
      try Task.checkCancellation()
      await Task.yield()
    }
  }
}

/// What `operation` gives, run in a task of its own that this waits for cooperatively:
/// a test's time limit cancels the wait even when the operation waits for its turn on a
/// continuation no cancellation reaches, so a turn-taking regression fails the test and
/// never hangs the run.
///
/// - Throws: what `operation` throws, or `CancellationError` when the waiting task is
///   cancelled first.
@MainActor
func cooperatively<Value>(
  _ operation: @escaping @MainActor () async throws -> Value
) async throws -> Value {
  let outcome = Outcome<Value>()
  Task { @MainActor in
    do {
      outcome.result = .success(try await operation())
    } catch {
      outcome.result = .failure(error)
    }
  }
  while true {
    if let result = outcome.result {
      return try result.get()
    }
    try Task.checkCancellation()
    await Task.yield()
  }
}

/// What an operation ``cooperatively(_:)`` runs gave, once it finished.
@MainActor
private final class Outcome<Value> {
  /// The operation's value or error, nil while it runs.
  var result: Result<Value, any Error>?
}

/// A scripted terminal whose reads note the isolation they run on and how much the log
/// held.
struct WatchedTerminal: Terminal, ~Copyable {
  /// The terminal under it.
  private var base: ScriptedTerminal
  /// Where its reads are noted.
  private let watch: ReadWatch

  var waker: (any TerminalWaker)? { base.waker }

  var size: TerminalSize? { base.size }

  /// `base`, its reads noted in `watch`.
  init(_ base: consuming ScriptedTerminal, watch: ReadWatch) {
    self.base = base
    self.watch = watch
  }

  mutating func write(_ bytes: [UInt8]) async throws(TerminalError) {
    await watch.write()
    try await base.write(bytes)
  }

  mutating func read(timeout: Duration?) async throws(TerminalError) -> TerminalRead {
    watch.record(#isolation, entries: base.log.entries.count)
    return try await base.read(timeout: timeout)
  }

  mutating func noteModes(_ modes: TerminalModes) {
    base.noteModes(modes)
  }

  mutating func restore() throws(TerminalError) {
    try base.restore()
  }
}

/// An actor of a test's own that runs a session's read loop.
actor SessionLoopReader {
  /// What the read loop of a session over a terminal playing `steps` gives, and whether
  /// every read of the terminal ran on this actor.
  func readAll(_ steps: [ScriptedTerminal.Step]) async throws -> (
    [SessionLoop.Seen], Bool
  ) {
    let watch = ReadWatch()
    let terminal = SessionLoop.terminal(steps)
    let clock = terminal.clock
    let session = try await SessionLoop.connected(
      WatchedTerminal(terminal, watch: watch), clock: clock)
    let seen = try await SessionLoop.readAll(session)
    return (seen, watch.isolations.allSatisfy { $0 == ObjectIdentifier(self) })
  }
}

/// A ``Session``'s calls and its read loop on one isolation: the loop never leaves the
/// caller's actor, a call made while it waits takes its turn, a failed write is thrown
/// by the call that made it, and closing gives the terminal back.
struct SessionLoopCallTests {
  @MainActor
  @Test
  func `the loop reads on the main actor when the main actor runs it`() async throws {
    let watch = ReadWatch()
    let terminal = SessionLoop.terminal([.bytes(Array("ab".utf8))])
    let clock = terminal.clock
    let session = try await SessionLoop.connected(
      WatchedTerminal(terminal, watch: watch), clock: clock)

    let seen = try await SessionLoop.readAll(session)

    expectNoDifference(seen, [.key("a"), .key("b")])
    #expect(watch.reads > 1)
    #expect(watch.isolations.allSatisfy { $0 == ObjectIdentifier(MainActor.shared) })
  }

  @Test
  func `the loop reads on the actor that runs it`() async throws {
    let (seen, onActor) = try await SessionLoopReader().readAll([.bytes(Array("a".utf8))])

    expectNoDifference(seen, [.key("a")])
    #expect(onActor)
  }

  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `a render while the loop waits wakes the read and takes its turn`() async throws {
    let watch = ReadWatch()
    let terminal = SessionLoop.terminal([], wakes: true)
    let clock = terminal.clock
    let log = terminal.log
    let session = try await SessionLoop.connected(
      WatchedTerminal(terminal, watch: watch), clock: clock)
    let surface = try await session.openSurface()
    let reads = watch.reads
    let reading = Task { @MainActor in try await SessionLoop.readAll(session) }
    try await watch.waitForReads(reads + 1)
    let before = log.entries.count

    try await cooperatively {
      try await session.render(
        Page(main: button { "Go" }.onClick(SessionLoop.Action.go)), on: surface)
    }

    #expect(SessionLoop.written(log.entries.dropFirst(before)).contains("\u{1B}_tsp;f;"))
    try await watch.waitForReads(reads + 2)
    try await cooperatively { try await session.close() }
    let seen = try await cooperatively { try await reading.value }
    expectNoDifference(seen, [])
  }

  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `two calls back to back while the loop waits both take their turns, in order`()
    async throws
  {
    let watch = ReadWatch()
    let terminal = SessionLoop.terminal([], wakes: true)
    let clock = terminal.clock
    let log = terminal.log
    let session = try await SessionLoop.connected(
      WatchedTerminal(terminal, watch: watch), clock: clock)
    let surface = try await session.openSurface()
    let reads = watch.reads
    let reading = Task { @MainActor in try await SessionLoop.readAll(session) }
    try await watch.waitForReads(reads + 1)
    let before = log.entries.count

    // The second call comes as the read is handed the turn back after the first.
    try await cooperatively {
      try await session.render(
        Page(main: button { "Go" }.onClick(SessionLoop.Action.go)), on: surface)
      try await session.closeSurface(surface)
    }

    let written = SessionLoop.written(log.entries.dropFirst(before))
    #expect(written.hasPrefix("\u{1B}_tsp;f;"))
    #expect(written.contains("\u{1B}_tsp;x;" + #"{"id":"s1","keep":true}"#))
    try await cooperatively { try await session.close() }
    let seen = try await cooperatively { try await reading.value }
    expectNoDifference(seen, [])
  }

  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `cancelling the task while the loop waits ends it with nil`() async throws {
    let watch = ReadWatch()
    let terminal = SessionLoop.terminal([], wakes: true)
    let clock = terminal.clock
    let session = try await SessionLoop.connected(
      WatchedTerminal(terminal, watch: watch), clock: clock)
    let reads = watch.reads
    let reading = Task { @MainActor in
      var loop = session.makeAsyncIterator()
      return try await loop.next(isolation: MainActor.shared).map(SessionLoop.Seen.init)
    }
    try await watch.waitForReads(reads + 1)

    reading.cancel()

    let seen = try await cooperatively { try await reading.value }
    #expect(seen == nil)
  }

  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `a refused write is thrown by the call that made it, which can be made again`()
    async throws
  {
    let opening = Array("\u{1B}_tsp;o;".utf8)
    let session = try await SessionLoop.connected(
      SessionLoop.terminal([], refusing: [opening]))

    await #expect(throws: SessionError.terminal(.system(.write, code: 5))) {
      try await cooperatively { try await session.openSurface() }
    }
    // The refused surface keeps its id, so the second takes the next one.
    let surface = try await cooperatively { try await session.openSurface() }
    #expect(surface.wireID == "s2")
  }

  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `close writes the x, turns the modes off and gives the terminal back`()
    async throws
  {
    let terminal = SessionLoop.terminal([])
    let log = terminal.log
    let session = try await SessionLoop.connected(terminal, modes: [.bracketedPaste])
    _ = try await cooperatively { try await session.openSurface() }
    let before = log.entries.count

    try await cooperatively { try await session.close() }

    expectNoDifference(
      Array(log.entries.dropFirst(before)),
      [
        .wrote(Array(("\u{1B}_tsp;x;" + #"{"id":"s1","keep":true}"# + "\u{1B}\\").utf8)),
        .wrote(TerminalModes.bracketedPaste.resets),
        .modes([]),
        .restored,
      ])
    let next = try await cooperatively {
      var loop = session.makeAsyncIterator()
      return try await loop.next(isolation: MainActor.shared).map(SessionLoop.Seen.init)
    }
    #expect(next == nil)
    await #expect(throws: SessionError.closed) {
      try await cooperatively { try await session.openSurface() }
    }
    try await cooperatively { try await session.close() }
    #expect(log.entries.count == before + 4)
  }

  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `close on a terminal that is gone throws the failure inside the session's error`()
    async throws
  {
    let closing = Array("\u{1B}_tsp;x;".utf8)
    let session = try await SessionLoop.connected(
      SessionLoop.terminal([], refusing: [closing]))
    _ = try await cooperatively { try await session.openSurface() }

    await #expect(throws: SessionError.terminal(.system(.write, code: 5))) {
      try await cooperatively { try await session.close() }
    }
    await #expect(throws: SessionError.closed) {
      try await cooperatively { try await session.openSurface() }
    }
  }

  /// Go's `TestCloseSequence`, Python's `test_close_sequence` and TypeScript's `closes
  /// surfaces with keep, undoes the modes, drains, restores the tty`.
  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `close sends the waiting frame, each x with its keep, and the resets`()
    async throws
  {
    let terminal = ScriptedTerminal(
      steps: [.bytes(SessionLoop.hello(credits: 1))], wakes: true)
    let (log, pending, clock) = (terminal.log, terminal.pending, terminal.clock)
    let watch = ReadWatch()
    let session = try await SessionLoop.connected(
      WatchedTerminal(terminal, watch: watch), clock: clock, modes: [.bracketedPaste])
    func page(_ text: String) -> Page<SessionLoop.Action> {
      Page(main: div { text }.id("n"))
    }
    let kept = try await session.openSurface()
    let discarded = try await session.openSurface(.init(keep: false))
    let early = try await session.openSurface()
    try await session.closeSurface(early, keep: false)
    try await session.render(page("one"), on: kept)
    try await session.render(page("two"), on: kept)
    let late = SessionLoop.event(#"{"ev":"ack","sf":"s1","s":1}"#) + Array("late".utf8)
    // A `next` that waits across the close ends with nil, and is handed nothing.
    let reads = watch.reads
    let reading = Task { @MainActor in try await SessionLoop.readAll(session) }
    // The loop's first read is a timed one that moves the clock, which takes a few
    // turns of the clock's own; the second is the one that waits across the close.
    try await watch.waitForReads(reads + 2)
    pending.steps += [.bytes(late, after: .milliseconds(10))]
    let before = log.entries.count
    let start = clock.now

    try await cooperatively { try await session.close() }

    let written = SessionLoop.written(log.entries.dropFirst(before))
      .replacing("\u{1B}", with: "<E>")
    expectNoDifference(
      written,
      #"<E>_tsp;f;{"ops":[["text","main","replace","two"]],"s":2,"sf":"s1"}<E>\"#
        + #"<E>_tsp;x;{"id":"s1","keep":true}<E>\"#
        + #"<E>_tsp;x;{"id":"s2","keep":false}<E>\"#
        + "<E>[?2004l")
    expectNoDifference(
      log.entries.suffix(2),
      [.modes([]), .restored])
    // The late reply was read by the drain, which ran its 50 ms.
    #expect(pending.steps.isEmpty)
    #expect(clock.now == start.advanced(by: .milliseconds(50)))
    _ = discarded
    let waited = try await cooperatively { try await reading.value }
    expectNoDifference(waited, [])
    let next = try await cooperatively {
      var loop = session.makeAsyncIterator()
      return try await loop.next(isolation: MainActor.shared).map(SessionLoop.Seen.init)
    }
    #expect(next == nil)
    await #expect(throws: SessionError.closed) {
      try await cooperatively { try await session.render(page("late"), on: kept) }
    }
    let count = log.entries.count
    try await cooperatively { try await session.close() }
    #expect(log.entries.count == count)
  }

  /// Python's `test_gone_closes_the_surface` and TypeScript's `a gone for the surface
  /// closes it`.
  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `a gone tells the loop, closes the surface, and close writes no x for it`()
    async throws
  {
    let terminal = SessionLoop.terminal([
      .bytes(SessionLoop.event(#"{"ev":"gone","sf":"s1","ids":["s1"]}"#))
    ])
    let log = terminal.log
    let session = try await SessionLoop.connected(terminal)
    let surface = try await session.openSurface()
    let before = log.entries.count

    let seen = try await SessionLoop.readAll(session)

    guard case .input(.surfaceGone(let gone))? = seen.first, seen.count == 2,
      case .input(.event)? = seen.last
    else {
      Issue.record("not a surface gone and its event: \(seen)")
      return
    }
    #expect(gone == surface)
    await #expect(throws: SessionError.session(.surfaceClosed(surface))) {
      try await cooperatively {
        try await session.render(Page(main: div { "x" }), on: surface)
      }
    }
    try await cooperatively { try await session.close() }
    #expect(SessionLoop.written(log.entries.dropFirst(before)).isEmpty)
  }

  /// Python's `test_input_iterator_flushes_ack_before_waiting_for_another_key`: the loop
  /// writes the frame an `ack` released before it reads again, not once the next key
  /// comes.
  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `the loop writes the frame an ack released before it waits for another key`()
    async throws
  {
    let terminal = ScriptedTerminal(steps: [
      .bytes(SessionLoop.hello(credits: 2)), .bytes(Array("a".utf8)),
    ])
    let (log, pending, clock) = (terminal.log, terminal.pending, terminal.clock)
    let watch = ReadWatch()
    let session = try await SessionLoop.connected(
      WatchedTerminal(terminal, watch: watch), clock: clock)
    let surface = try await session.openSurface()
    func page(_ text: String) -> Page<SessionLoop.Action> {
      Page(main: div { text }.id("n"))
    }
    try await session.render(page("first"), on: surface)
    try await session.render(page("second"), on: surface)
    var loop = session.makeAsyncIterator()
    var seen = try await loop.next(isolation: MainActor.shared).map(SessionLoop.Seen.init)
    #expect(seen == .key("a"))
    let before = log.entries.count
    try await session.render(page("coalesced"), on: surface)
    try await session.focus("main.n", on: surface)
    // With no credit left, neither call wrote a frame.
    #expect(log.entries.count == before)
    pending.steps += [
      .bytes(SessionLoop.event(#"{"ev":"ack","sf":"s1","s":2}"#)),
      .bytes(Array("z".utf8)),
    ]
    let reads = watch.reads

    seen = try await loop.next(isolation: MainActor.shared).map(SessionLoop.Seen.init)

    #expect(seen == .key("z"))
    // One read took the ack, and the read for another key found its frame written.
    expectNoDifference(watch.reads - reads, 2)
    let ackRead = watch.entriesAtRead[reads]
    let waitRead = watch.entriesAtRead[reads + 1]
    #expect(ackRead == before)
    expectNoDifference(
      SessionLoop.written(log.entries[ackRead..<waitRead]),
      "\u{1B}_tsp;f;"
        + #"{"ops":[["text","main","replace","coalesced"],["focus","main.n"]],"#
        + #""s":3,"sf":"s1"}"#
        + "\u{1B}\\")
  }
}
