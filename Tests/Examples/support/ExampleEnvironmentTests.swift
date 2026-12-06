import Foundation
import Testing

@testable import ExampleSupport

/// The environment that pins the clock to 29 Aug 2026, 12:00 UTC, as `clock.ts` does.
private let pinnedEnvironment = ["TERN_EXAMPLE_NOW": "2026-08-29T12:00:00Z"]

/// The seconds since 1970 of the instant `pinnedEnvironment` names.
private let pinnedInstant = 1_788_004_800.0

/// A ticker's count of the ticks its closure has seen, and the ticker it cancels.
@MainActor private final class TickCounter {
  /// The number of ticks seen.
  var ticks = 0
  /// The ticker that `tick(limit:)` cancels on its last tick.
  var ticker: Task<Void, any Error>?

  /// Counts one tick, and cancels `ticker` when it is the `limit`th.
  func tick(limit: Int) {
    ticks += 1
    if ticks == limit {
      ticker?.cancel()
    }
  }
}

/// The durations a sleeper was asked to wait for, on the main actor the clock runs on.
@MainActor private final class SleepLog {
  /// The durations asked for, in order.
  var durations: [Duration] = []
}

/// Stands in for a sleep: it throws once its task is cancelled, and otherwise
/// only yields, so a ticker runs without real time.
@MainActor private func yieldOnce(_: Duration) async throws {
  try Task.checkCancellation()
  await Task.yield()
}

/// The clock and random numbers the examples read, as `clock.ts` pins them.
@MainActor
struct ExampleSupportTests {
  /// Seed 1 gives the numbers `Math.random` gives under `clock.ts`.
  @Test func `a seed of 1 gives the numbers Math.random gives under clock.ts`() {
    var random = ExampleRandom(environment: ["TERN_EXAMPLE_SEED": "1"])
    #expect(random.unit() == 0.6270739405881613)
    #expect(random.unit() == 0.002735721180215478)
    #expect(random.unit() == 0.5274470399599522)
  }

  /// An unset seed or one that is not a `UInt32` is random, so it is not seed 1's first
  /// number. A random number equals that one with probability 2^-32.
  @Test func `an unset or unparsable seed falls back to a random seed`() {
    let environments: [[String: String]] = [
      [:],
      ["TERN_EXAMPLE_SEED": ""],
      ["TERN_EXAMPLE_SEED": "abc"],
      ["TERN_EXAMPLE_SEED": "-1"],
      ["TERN_EXAMPLE_SEED": "4294967296"],
      ["TERN_EXAMPLE_SEED": "1.5"],
    ]
    for environment in environments {
      var random = ExampleRandom(environment: environment)
      #expect(random.unit() != 0.6270739405881613, "\(environment)")
    }
  }

  /// A pinned clock starts at the instant `TERN_EXAMPLE_NOW` names.
  @Test func `a pinned clock starts at the instant TERN_EXAMPLE_NOW names`() {
    let clock = ExampleClock(environment: pinnedEnvironment)
    #expect(clock.now.timeIntervalSince1970 == pinnedInstant)
  }

  /// An offset names the instant it denotes, east or west of UTC.
  @Test func `a pinned clock reads an offset as the instant it names`() {
    let ahead = ExampleClock(environment: [
      "TERN_EXAMPLE_NOW": "2026-08-29T14:00:00+02:00"
    ])
    #expect(ahead.now.timeIntervalSince1970 == pinnedInstant)
    let behind = ExampleClock(environment: [
      "TERN_EXAMPLE_NOW": "2026-08-29T10:00:00-02:00"
    ])
    #expect(behind.now.timeIntervalSince1970 == pinnedInstant)
  }

  /// A fraction of a second of any length, from one to nine digits, names its fraction.
  @Test func `a pinned clock reads a fraction of any length as the fraction it names`() {
    let fractions: [(digits: String, fraction: Double)] = [
      ("5", 0.5), ("25", 0.25), ("123", 0.123),
    ]
    for (digits, fraction) in fractions {
      let clock = ExampleClock(environment: [
        "TERN_EXAMPLE_NOW": "2026-08-29T12:00:00.\(digits)Z"
      ])
      #expect(clock.now.timeIntervalSince1970 == pinnedInstant + fraction, "\(digits)")
    }
  }

  /// A leap day names its instant in a leap year, including the years a century rule
  /// decides: 2000 is a leap year, and 1900 is refused below.
  @Test func `a pinned clock accepts a leap day in a leap year`() {
    let leapDays: [(text: String, instant: Double)] = [
      ("2024-02-29T00:00:00Z", 1_709_164_800),
      ("2000-02-29T00:00:00Z", 951_782_400),
      ("2028-02-29T00:00:00Z", 1_835_395_200),
    ]
    for (text, instant) in leapDays {
      let clock = ExampleClock(environment: ["TERN_EXAMPLE_NOW": text])
      #expect(clock.now.timeIntervalSince1970 == instant, "\(text)")
    }
  }

  /// A pinned clock moves by a 450 ms sleep, and stays where it is for a 10 ms one.
  @Test func `a pinned clock moves by a 450 ms sleep and not by a 10 ms one`()
    async throws
  {
    let clock = ExampleClock(environment: pinnedEnvironment) { _ in }
    try await clock.sleep(for: .milliseconds(450))
    #expect(clock.now.timeIntervalSince1970 == 1_788_004_800.45)
    try await clock.sleep(for: .milliseconds(10))
    #expect(clock.now.timeIntervalSince1970 == 1_788_004_800.45)
  }

  /// A pinned clock moves at a 100 ms sleep, and not at a 99 ms one.
  @Test func `a pinned clock moves at a 100 ms sleep and not at a 99 ms one`()
    async throws
  {
    let clock = ExampleClock(environment: pinnedEnvironment) { _ in }
    try await clock.sleep(for: .milliseconds(99))
    #expect(clock.now.timeIntervalSince1970 == pinnedInstant)
    try await clock.sleep(for: .milliseconds(100))
    #expect(clock.now.timeIntervalSince1970 == pinnedInstant + 0.1)
  }

  /// Twenty 150 ms sleeps move the pinned clock by exactly three seconds, as `clock.ts`
  /// adds whole milliseconds, so the clock reads `…:03.000` and not a rounding of it.
  @Test func `twenty 150 ms sleeps read exactly three seconds past the pin`() async throws
  {
    let clock = ExampleClock(environment: pinnedEnvironment) { _ in }
    for _ in 0..<20 {
      try await clock.sleep(for: .milliseconds(150))
    }
    #expect(clock.now.timeIntervalSince1970 == pinnedInstant + 3)
  }

  /// A pinned sleep asks its sleeper for exactly the duration it is given.
  @Test func `a pinned sleep asks the sleeper for exactly its duration`() async throws {
    let log = SleepLog()
    let clock = ExampleClock(
      environment: pinnedEnvironment
    ) { log.durations.append($0) }
    try await clock.sleep(for: .milliseconds(450))
    try await clock.sleep(for: .milliseconds(10))
    #expect(log.durations == [.milliseconds(450), .milliseconds(10)])
  }

  /// A cancelled sleep throws, and leaves the pinned clock where it was.
  @Test func `a cancelled sleep leaves the clock where it was`() async throws {
    let clock = ExampleClock(environment: pinnedEnvironment)
    let sleep = Task { try await clock.sleep(for: .milliseconds(450)) }
    sleep.cancel()
    await #expect(throws: CancellationError.self) { try await sleep.value }
    #expect(clock.now.timeIntervalSince1970 == pinnedInstant)
  }

  /// Two pinned sleeps at once both count, though each yields before it moves the clock.
  @Test func `two pinned sleeps at once both count`() async throws {
    let clock = ExampleClock(environment: pinnedEnvironment, sleep: yieldOnce)
    async let first: Void = clock.sleep(for: .milliseconds(450))
    async let second: Void = clock.sleep(for: .milliseconds(450))
    _ = try await (first, second)
    #expect(clock.now.timeIntervalSince1970 == pinnedInstant + 0.9)
  }

  /// A pinned clock's ticker never runs its tick, however long the example sleeps. The
  /// ticker would cancel itself on its third tick, so a ticker that ran would end with
  /// three ticks counted.
  @Test func `a pinned clock's every never fires`() async throws {
    let clock = ExampleClock(environment: pinnedEnvironment, sleep: yieldOnce)
    let counter = TickCounter()
    let ticker = clock.every(.milliseconds(10)) { counter.tick(limit: 3) }
    counter.ticker = ticker
    try await clock.sleep(for: .milliseconds(450))
    _ = await ticker.result
    #expect(counter.ticks == 0)
  }

  /// An unpinned ticker waits its interval through the sleeper, ticks once per wait,
  /// and ends when it is cancelled. Here the third tick cancels it, so the fourth
  /// wait throws.
  @Test func `an unpinned every ticks at the asked interval and ends when cancelled`()
    async throws
  {
    let log = SleepLog()
    let clock = ExampleClock(environment: [:]) { duration in
      try await yieldOnce(duration)
      log.durations.append(duration)
    }
    let counter = TickCounter()
    let ticker = clock.every(.milliseconds(25)) { counter.tick(limit: 3) }
    counter.ticker = ticker
    await #expect(throws: CancellationError.self) { try await ticker.value }
    #expect(counter.ticks == 3)
    #expect(log.durations == Array(repeating: .milliseconds(25), count: 3))
  }

  /// An unpinned clock reads the system's time.
  @Test func `an unpinned clock reads the time within a second of Date()`() {
    let clock = ExampleClock(environment: [:])
    #expect(abs(clock.now.timeIntervalSinceNow) < 1)
  }

  /// A `TERN_EXAMPLE_NOW` that is not an ISO 8601 instant with an offset leaves the clock
  /// unpinned, so `now` is the system's time. That covers a date that does not exist
  /// (1900 is not a leap year, April has 30 days), a fraction or offset out of range, a
  /// second of 60, and any text after the offset.
  @Test func `an unparsable TERN_EXAMPLE_NOW leaves the clock unpinned`() {
    let texts = [
      "2026-08-29T12:00:00",
      "2026-08-29 12:00:00Z",
      "2026-08-29t12:00:00Z",
      "2026-02-29T12:00:00Z",
      "1900-02-29T12:00:00Z",
      "2026-04-31T12:00:00Z",
      "2026-13-01T00:00:00Z",
      "2026-08-29T24:00:00Z",
      "2026-08-29T12:00:60Z",
      "2026-08-29T12:00:00.Z",
      "2026-08-29T12:00:00.1234567890Z",
      "2026-08-29T12:00:00Zjunk",
      "2026-08-29T12:00:00+24:00",
      "2026-08-29T12:00:00+02:60",
      "2026-08-29T12:00:00+02",
      "2026-08-29T12:00:00+0200",
      "soon",
      "",
    ]
    for text in texts {
      let clock = ExampleClock(environment: ["TERN_EXAMPLE_NOW": text])
      #expect(abs(clock.now.timeIntervalSinceNow) < 1, "\(text)")
    }
  }
}
