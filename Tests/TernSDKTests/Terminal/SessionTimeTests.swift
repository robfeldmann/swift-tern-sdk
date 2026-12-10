import Synchronization
import TernSDK
import TernSDKTesting
import Testing

/// How many reads and how many looks at the time a ``QuietTerminal`` was given.
final class QuietCounts: Sendable {
  private let counts = Mutex((reads: 0, looks: 0))

  var reads: Int { counts.withLock { $0.reads } }
  var looks: Int { counts.withLock { $0.looks } }

  func read() -> Int {
    counts.withLock {
      $0.reads += 1
      return $0.reads
    }
  }

  func look() {
    counts.withLock { $0.looks += 1 }
  }
}

/// A terminal where nothing ever comes. A timed read times out at once, and moves `moves`
/// on by its timeout, when it has one, as a scripted terminal moves its clock at the end
/// of its script; the terminal tells the time of `clock`, which `moves` may or may not be. After `limit` reads its input ends, so a
/// driver that never gives up still returns.
struct QuietTerminal: Terminal, ~Copyable {
  let counts: QuietCounts
  let clock: ManualClock
  let moves: ManualClock?
  let limit: Int

  var now: ManualClock.Instant {
    counts.look()
    return clock.now
  }

  var waker: (any TerminalWaker)? { nil }
  var size: TerminalSize? { nil }

  mutating func write(_ bytes: [UInt8]) async throws(TerminalError) {}

  mutating func read(timeout: Duration?) async throws(TerminalError) -> TerminalRead {
    guard counts.read() < limit, let timeout else {
      return .closed
    }
    moves?.advance(by: timeout)
    return .timedOut
  }

  mutating func noteModes(_ modes: TerminalModes) {}
  mutating func restore() throws(TerminalError) {}
}

/// The time a session keeps its waits by: the terminal's, and none other. The hello wait
/// of a session over a terminal where nothing comes runs out by the time the terminal
/// tells, so a terminal whose time moves ends it with its first read, and one whose time
/// stands still never does.
@Suite(.timeLimit(.minutes(1)))
struct SessionTimeTests {
  static let limit = 1_000
  static let configuration = SessionConfiguration(
    hello: HelloQuery(versions: [1], app: "time"))

  @Test
  func `a wait runs out when the time the terminal tells has moved by its length`()
    async throws
  {
    let counts = QuietCounts()
    let clock = ManualClock()
    let terminal = QuietTerminal(
      counts: counts, clock: clock, moves: clock, limit: Self.limit)

    let session = try await Session<Never>.connect(Self.configuration, terminal: terminal)

    #expect(session == nil)
    #expect(clock.now == .init(offset: .seconds(1)))
    #expect(counts.reads == 1)
    #expect(counts.looks > 0)
  }

  @Test
  func `a wait does not run out while the time the terminal tells stands still`()
    async throws
  {
    let counts = QuietCounts()
    let clock = ManualClock()
    let terminal = QuietTerminal(
      counts: counts, clock: clock, moves: nil, limit: Self.limit)

    let session = try await Session<Never>.connect(Self.configuration, terminal: terminal)

    // Only the input's end, at the limit, ended it.
    #expect(session == nil)
    #expect(counts.reads == Self.limit)
    #expect(clock.now == .init(offset: .zero))
  }

  @available(*, deprecated, message: "Tests the deprecated entry")
  @Test
  func `the deprecated entry ignores the clock it is given`() async throws {
    let given = ManualClock()
    given.advance(by: .seconds(3_600))
    let counts = QuietCounts()
    let clock = ManualClock()
    let terminal = QuietTerminal(
      counts: counts, clock: clock, moves: clock, limit: Self.limit)

    let session = try await Session<Never>.connect(
      Self.configuration, terminal: terminal, clock: given)

    #expect(session == nil)
    #expect(clock.now == .init(offset: .seconds(1)))
    #expect(counts.reads == 1)
    #expect(given.now == .init(offset: .seconds(3_600)))
  }

  @available(*, deprecated, message: "Tests the deprecated entry")
  @Test
  func
    `the deprecated entry waits by the terminal even when the clock it is given moves with each read`()
    async throws
  {
    let given = ManualClock()
    let counts = QuietCounts()
    let clock = ManualClock()
    let terminal = QuietTerminal(
      counts: counts, clock: clock, moves: given, limit: Self.limit)

    let session = try await Session<Never>.connect(
      Self.configuration, terminal: terminal, clock: given)

    // A session that kept time by `given` would have run out after one read.
    #expect(session == nil)
    #expect(counts.reads == Self.limit)
    #expect(clock.now == .init(offset: .zero))
  }
}
