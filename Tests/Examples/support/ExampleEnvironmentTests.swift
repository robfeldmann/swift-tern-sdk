import Foundation
import Testing

@testable import ExampleSupport

/// The environment that pins the clock to 29 Aug 2026, 12:00 UTC, as `clock.ts` does.
private let pinnedEnvironment = ["TERN_EXAMPLE_NOW": "2026-08-29T12:00:00Z"]

/// The seconds since 1970 of the instant `pinnedEnvironment` names.
private let pinnedInstant = 1_788_004_800.0

/// A count of the ticks a ticker's closure has seen, on the main actor it runs on.
@MainActor private final class TickCounter {
  /// The number of ticks seen.
  var ticks = 0
}

/// The durations a sleeper was asked to wait for, on the main actor the clock runs on.
@MainActor private final class SleepLog {
  /// The durations asked for, in order.
  var durations: [Duration] = []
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

  /// An offset and a fraction of a second name the instant they denote.
  @Test func `a pinned clock reads an offset and a fraction as the instant they name`() {
    let offset = ExampleClock(environment: [
      "TERN_EXAMPLE_NOW": "2026-08-29T14:00:00+02:00"
    ])
    #expect(offset.now.timeIntervalSince1970 == pinnedInstant)
    let fraction = ExampleClock(environment: [
      "TERN_EXAMPLE_NOW": "2026-08-29T12:00:00.5Z"
    ])
    #expect(fraction.now.timeIntervalSince1970 == pinnedInstant + 0.5)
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

  /// A pinned clock's ticker never runs its tick, however long the example sleeps.
  @Test func `a pinned clock's every never fires`() async throws {
    let clock = ExampleClock(environment: pinnedEnvironment) { _ in }
    let counter = TickCounter()
    let ticker = clock.every(.milliseconds(10)) { counter.ticks += 1 }
    try await clock.sleep(for: .milliseconds(450))
    ticker.cancel()
    _ = try? await ticker.value
    #expect(counter.ticks == 0)
  }

  /// An unpinned clock reads the system's time.
  @Test func `an unpinned clock reads the time within a second of Date()`() {
    let clock = ExampleClock(environment: [:])
    #expect(abs(clock.now.timeIntervalSinceNow) < 1)
  }

  /// A `TERN_EXAMPLE_NOW` that is not an ISO 8601 instant with an offset leaves the clock
  /// unpinned, so `now` is the system's time.
  @Test func `an unparsable TERN_EXAMPLE_NOW leaves the clock unpinned`() {
    let texts = [
      "2026-08-29T12:00:00",
      "2026-08-29 12:00:00Z",
      "2026-02-29T12:00:00Z",
      "2026-13-01T00:00:00Z",
      "2026-08-29T24:00:00Z",
      "2026-08-29T12:00:00.Z",
      "soon",
      "",
    ]
    for text in texts {
      let clock = ExampleClock(environment: ["TERN_EXAMPLE_NOW": text])
      #expect(abs(clock.now.timeIntervalSinceNow) < 1, "\(text)")
    }
  }
}
