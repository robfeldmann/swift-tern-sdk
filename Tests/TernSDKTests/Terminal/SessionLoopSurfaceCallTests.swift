import CustomDump
import TernCore
import TernSDKTesting
import TernWire
import Testing

@testable import TernSDK

/// A ``Session``'s calls on a surface, each written in its own turn, its marks of stale
/// surfaces, kept for the next turn, and its `blobs` query, whose answer reaches the read
/// loop.
struct SessionLoopSurfaceCallTests {
  /// What `call` writes on the first surface of a session whose handshake answered.
  @MainActor
  private static func written(
    by call: (Session<SessionLoop.Action>, SurfaceID) async throws -> Void
  ) async throws -> String {
    let terminal = SessionLoop.terminal([])
    let log = terminal.log
    let session = try await SessionLoop.connected(terminal)
    let surface = try await session.openSurface()
    try await session.render(Page(main: div { "x" }.id("n")), on: surface)
    let before = log.entries.count
    try await call(session, surface)
    return SessionLoop.written(log.entries.dropFirst(before))
  }

  /// The frame of `operations` on `s1`, the second frame the surface writes.
  private static func frame(_ operations: String) -> String {
    "\u{1B}_tsp;f;" + #"{"ops":[\#(operations)],"s":2,"sf":"s1"}"# + "\u{1B}\\"
  }

  /// A terminal that answers its `hello`, plays `steps`, and answers each `blobs` query
  /// with `have`.
  private static func blobsTerminal(
    _ steps: [ScriptedTerminal.Step], have: [String], wakes: Bool
  ) -> ScriptedTerminal {
    let names = have.map { "\"\($0)\"" }.joined(separator: ",")
    let reply = Array(
      ("\u{1B}_tsp;r;" + #"{"r":"blobs","have":[\#(names)]}"# + "\u{1B}\\").utf8)
    let query = Array(#""q":"blobs""#.utf8)
    let script: [ScriptedTerminal.Step] = [.bytes(SessionLoop.hello())] + steps
    return ScriptedTerminal(steps: script, wakes: wakes) { bytes in
      bytes.indices.contains { bytes[$0...].starts(with: query) } ? [.bytes(reply)] : []
    }
  }

  @MainActor
  @Test
  func `send writes the operations as one frame`() async throws {
    let written = try await Self.written { session, surface in
      try await session.send([.delete(id: "n")], on: surface)
    }
    #expect(written == Self.frame(#"["del","n"]"#))
  }

  @MainActor
  @Test
  func `focus writes a focus operation`() async throws {
    let written = try await Self.written { session, surface in
      try await session.focus("n", on: surface)
    }
    #expect(written == Self.frame(#"["focus","n"]"#))
  }

  @MainActor
  @Test
  func `reveal writes a reveal operation`() async throws {
    let written = try await Self.written { session, surface in
      try await session.reveal("n", at: .end, on: surface)
    }
    #expect(written == Self.frame(#"["reveal","n","end"]"#))
  }

  @MainActor
  @Test
  func `scroll writes a scroll operation`() async throws {
    let written = try await Self.written { session, surface in
      try await session.scroll("n", by: .pageDown, on: surface)
    }
    #expect(written == Self.frame(#"["scroll","n","page-down"]"#))
  }

  @MainActor
  @Test
  func `settle writes a settle operation`() async throws {
    let written = try await Self.written { session, surface in
      try await session.settle("n", on: surface)
    }
    #expect(written == Self.frame(#"["settle","n"]"#))
  }

  @MainActor
  @Test
  func `suspend and resume write their operations`() async throws {
    let written = try await Self.written { session, surface in
      try await session.suspend(on: surface)
      try await session.resume(on: surface)
    }
    #expect(
      written
        == Self.frame(#"["suspend"]"#)
        + "\u{1B}_tsp;f;" + #"{"ops":[["resume"]],"s":3,"sf":"s1"}"# + "\u{1B}\\")
  }

  @MainActor
  @Test
  func `setStylesheet writes the sheet`() async throws {
    let written = try await Self.written { session, surface in
      try await session.setStylesheet("app", to: ".a{color:red}", on: surface)
    }
    #expect(
      written
        == "\u{1B}_tsp;s;"
        + #"{"css":".a{color:red}","name":"app","sf":"s1"}"# + "\u{1B}\\")
  }

  @MainActor
  @Test
  func `offer writes the blob once and gives back its id`() async throws {
    let terminal = SessionLoop.terminal([])
    let log = terminal.log
    let session = try await SessionLoop.connected(terminal)
    let blob = Blob(mime: "text/plain", bytes: Array("hi".utf8))
    let before = log.entries.count

    let id = try await session.offer(blob)
    let again = try await session.offer(blob)

    #expect(id == blob.id)
    #expect(again == id)
    let written = SessionLoop.written(log.entries.dropFirst(before))
    #expect(written == "\u{1B}_tsp;b;mime=text/plain;aGk=\u{1B}\\")
  }

  @MainActor
  @Test
  func `a call on a closed surface is refused and writes nothing`() async throws {
    let terminal = SessionLoop.terminal([])
    let log = terminal.log
    let session = try await SessionLoop.connected(terminal)
    let surface = try await session.openSurface()
    try await session.closeSurface(surface)
    let before = log.entries.count

    await #expect(throws: SessionError.session(.surfaceClosed(surface))) {
      try await session.focus("n", on: surface)
    }
    #expect(log.entries.count == before)
  }

  // MARK: Stale surfaces

  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `a mark made while the loop waits is taken in the next turn`() async throws {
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

    session.markStale(surface)
    let stale = try await cooperatively { try await session.takeStaleSurfaces() }

    expectNoDifference(stale, [surface])
    #expect(log.entries.count == before)
    let after = try await cooperatively { try await session.takeStaleSurfaces() }
    expectNoDifference(after, [])
    try await cooperatively { try await session.close() }
    let seen = try await cooperatively { try await reading.value }
    expectNoDifference(seen, [])
  }

  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `a mark made while a render waits for its turn outlives that render`()
    async throws
  {
    let watch = ReadWatch()
    let terminal = SessionLoop.terminal([])
    let clock = terminal.clock
    let log = terminal.log
    let session = try await SessionLoop.connected(
      WatchedTerminal(terminal, watch: watch), clock: clock)
    let surface = try await session.openSurface()
    let other = try await session.openSurface()
    // A call that holds the turn in its write, so the render waits behind it.
    let writes = watch.writes
    watch.holdsWrites = true
    let holding = Task { @MainActor in
      try await session.render(Page(main: div { "y" }), on: other)
    }
    try await watch.waitForWrites(writes + 1)
    let before = log.entries.count
    let calling = Flag()
    let rendering = Task { @MainActor in
      calling.isSet = true
      try await session.render(Page(main: div { "x" }), on: surface)
    }
    try await calling.wait()

    session.markStale(surface)
    watch.holdsWrites = false
    try await cooperatively { try await holding.value }
    try await cooperatively { try await rendering.value }

    #expect(log.entries.count == before + 2)
    let stale = try await cooperatively { try await session.takeStaleSurfaces() }
    expectNoDifference(stale, [surface])
  }

  @MainActor
  @Test
  func `a mark made before a render is applied before it, so the render takes it`()
    async throws
  {
    let session = try await SessionLoop.connected(SessionLoop.terminal([]))
    let surface = try await session.openSurface()

    session.markStale(surface)
    try await session.render(Page(main: div { "x" }), on: surface)

    let stale = try await session.takeStaleSurfaces()
    expectNoDifference(stale, [])
  }

  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `a mark made while a render writes outlives that render`() async throws {
    let watch = ReadWatch()
    let terminal = SessionLoop.terminal([])
    let clock = terminal.clock
    let session = try await SessionLoop.connected(
      WatchedTerminal(terminal, watch: watch), clock: clock)
    let surface = try await session.openSurface()
    let writes = watch.writes
    watch.holdsWrites = true
    let rendering = Task { @MainActor in
      try await session.render(Page(main: div { "x" }), on: surface)
    }
    try await watch.waitForWrites(writes + 1)

    session.markStale(surface)
    watch.holdsWrites = false
    try await cooperatively { try await rendering.value }

    let stale = try await session.takeStaleSurfaces()
    expectNoDifference(stale, [surface])
  }

  @MainActor
  @Test
  func `a mark on a closed surface is dropped`() async throws {
    let session = try await SessionLoop.connected(SessionLoop.terminal([]))
    let surface = try await session.openSurface()
    try await session.closeSurface(surface)

    session.markStale(surface)

    let stale = try await session.takeStaleSurfaces()
    expectNoDifference(stale, [])
  }

  @MainActor
  @Test
  func `two marks of one surface give it once`() async throws {
    let session = try await SessionLoop.connected(SessionLoop.terminal([]))
    let first = try await session.openSurface()
    let second = try await session.openSurface()

    session.markStale(second)
    session.markStale(first)
    session.markStale(second)

    let stale = try await session.takeStaleSurfaces()
    expectNoDifference(stale, [second, first])
  }

  @Test
  func `takeStaleSurfaces is refused once the session is closed`() async throws {
    let session = try await SessionLoop.connected(SessionLoop.terminal([]))
    try await session.close()

    await #expect(throws: SessionError.closed) {
      try await session.takeStaleSurfaces()
    }
  }

  // MARK: Blobs

  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `a blobs query asked inside the loop is answered as the loop's next input`()
    async throws
  {
    let session = try await SessionLoop.connected(
      Self.blobsTerminal([.bytes(Array("k".utf8))], have: ["a"], wakes: false))
    var seen: [SessionLoop.Seen] = []

    for try await input in session {
      seen.append(SessionLoop.Seen(input))
      if case .key = input {
        try await session.askForBlobs(["a", "b"])
      }
    }

    expectNoDifference(
      seen, [.key("k"), .input(.blobs(.held(["a"], asked: ["a", "b"])))])
  }

  @MainActor
  @Test(.timeLimit(.minutes(1)))
  func `a blobs query asked while the loop waits is answered as the loop's input`()
    async throws
  {
    let watch = ReadWatch()
    let terminal = Self.blobsTerminal([], have: [], wakes: true)
    let clock = terminal.clock
    let session = try await SessionLoop.connected(
      WatchedTerminal(terminal, watch: watch), clock: clock)
    let reads = watch.reads
    let reading = Task { @MainActor in
      var loop = session.makeAsyncIterator()
      return try await loop.next(isolation: MainActor.shared).map(SessionLoop.Seen.init)
    }
    try await watch.waitForReads(reads + 1)

    try await cooperatively { try await session.askForBlobs(["a"]) }

    let seen = try await cooperatively { try await reading.value }
    expectNoDifference(seen, .input(.blobs(.held([], asked: ["a"]))))
    try await cooperatively { try await session.close() }
  }

  @Test
  func `a second blobs query before the answer is refused`() async throws {
    let session = try await SessionLoop.connected(SessionLoop.terminal([]))
    try await session.askForBlobs(["a"])

    await #expect(throws: SessionError.session(.blobsQueryPending)) {
      try await session.askForBlobs(["b"])
    }
  }
}

/// Whether a task reached a point, for a test that waits until it did.
@MainActor
private final class Flag {
  /// Whether the point was reached.
  var isSet = false

  /// Waits, giving way to other tasks on the main actor, until the flag is set.
  ///
  /// - Throws: `CancellationError` when the task is cancelled first.
  func wait() async throws {
    while !isSet {
      try Task.checkCancellation()
      await Task.yield()
    }
  }
}
