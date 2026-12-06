public import Foundation

/// The clock an example reads. Unpinned, `now` is the system's. Pinned by
/// `TERN_EXAMPLE_NOW` (ISO 8601, with an offset), it starts at that instant and moves
/// only when the example sleeps for 100 ms or more, by the whole milliseconds of that
/// sleep, as `clock.ts` adds its timeouts. A sleep waits its whole duration in real
/// time, as `scripts/examples/clock.ts` keeps its timers real. So a pinned example's
/// frames come at the pace of the TypeScript one's. `every` never fires when pinned.
@MainActor public final class ExampleClock {
  /// The instant the pinned clock started at, or nil while the clock is the system's.
  private var pinnedStart: Date?
  /// The whole milliseconds the pinned clock has moved by since `pinnedStart`.
  private var elapsed = Duration.zero
  /// Waits for a duration: `Task.sleep` unless the clock was given another.
  private let sleeper: @MainActor (Duration) async throws -> Void

  /// The current time: `pinnedStart` moved by `elapsed`, or the system's clock.
  public var now: Date {
    guard let pinnedStart else {
      return Date()
    }
    let (seconds, attoseconds) = elapsed.components
    return pinnedStart.addingTimeInterval(Double(seconds) + Double(attoseconds) / 1e18)
  }

  /// A clock for `environment`: pinned when `TERN_EXAMPLE_NOW` names an instant, and
  /// unpinned when it is unset or is not an ISO 8601 instant with an offset. `sleep`
  /// waits for a duration: `Task.sleep` when it is nil, and a test passes one that
  /// returns at once.
  public init(
    environment: [String: String],
    sleep: (@MainActor (Duration) async throws -> Void)? = nil
  ) {
    pinnedStart = environment["TERN_EXAMPLE_NOW"].flatMap(parseISO8601Instant)
    if let sleep {
      sleeper = sleep
    } else {
      sleeper = { try await Task.sleep(for: $0) }
    }
  }

  /// Waits for `duration` through the sleeper, then, when pinned and `duration` is 100 ms
  /// or more, moves `now` by the whole milliseconds of `duration`. Cancellation throws
  /// out of the sleeper before the clock moves, so a cancelled sleep leaves `now` alone.
  public func sleep(for duration: Duration) async throws {
    try await sleeper(duration)
    guard pinnedStart != nil, duration >= .milliseconds(100) else {
      return
    }
    let (seconds, attoseconds) = duration.components
    let milliseconds = Int(seconds) * 1_000 + Int(attoseconds / 1_000_000_000_000_000)
    elapsed += .milliseconds(milliseconds)
  }

  /// Runs `tick` every `interval`, waiting through the sleeper, until the returned
  /// task is cancelled. A tick that throws ends the ticker with that error. Pinned,
  /// the task has already finished and `tick` never runs, as `clock.ts` turns
  /// `setInterval` off.
  public func every(
    _ interval: Duration, _ tick: @escaping @MainActor () async throws -> Void
  ) -> Task<Void, any Error> {
    guard pinnedStart == nil else {
      return Task<Void, any Error> {}
    }
    let wait = sleeper
    return Task<Void, any Error> {
      while true {
        try await wait(interval)
        try await tick()
      }
    }
  }
}

/// `Math.random` as `scripts/examples/clock.ts` replaces it: mulberry32, seeded by
/// `TERN_EXAMPLE_SEED` (a `UInt32`), or by a random seed when that is unset or invalid.
public struct ExampleRandom {
  /// The generator's state, advanced by each `unit()`.
  private var state: UInt32

  /// A generator seeded by `TERN_EXAMPLE_SEED` in `environment`, or by a random seed.
  public init(environment: [String: String]) {
    state =
      environment["TERN_EXAMPLE_SEED"].flatMap { UInt32($0) }
      ?? UInt32.random(in: .min ... .max)
  }

  /// The next number in `[0, 1)`, as `Math.random` gives it.
  public mutating func unit() -> Double {
    state &+= 0x6d2b_79f5
    var t = (state ^ (state >> 15)) &* (1 | state)
    t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
    return Double(t ^ (t >> 14)) / 4_294_967_296
  }
}

/// The instant an ISO 8601 date and time names, with an offset: `2026-08-29T12:00:00Z`,
/// `2026-08-29T14:00:00+02:00`, or with a fraction of a second of up to nine digits.
/// It is nil for anything else, including a date that does not exist, a time with no
/// offset, and a leap second. Parsed here with integer arithmetic, not
/// `Date(_:strategy:)`, whose behavior on Linux and Windows is not verified.
private func parseISO8601Instant(_ text: String) -> Date? {
  var cursor = ISOCursor(text)
  guard
    let year = cursor.number(4), cursor.take("-"),
    let month = cursor.number(2), (1...12).contains(month), cursor.take("-"),
    let day = cursor.number(2), (1...daysInMonth(month, year: year)).contains(day),
    cursor.take("T"),
    let hour = cursor.number(2), (0...23).contains(hour), cursor.take(":"),
    let minute = cursor.number(2), (0...59).contains(minute), cursor.take(":"),
    let second = cursor.number(2), (0...59).contains(second)
  else {
    return nil
  }
  var fraction = 0.0
  if cursor.take(".") {
    guard let digits = cursor.fraction() else {
      return nil
    }
    fraction = digits
  }
  guard let offset = cursor.offset(), cursor.atEnd else {
    return nil
  }
  let days = daysFromCivil(year: year, month: month, day: day)
  let seconds = days * 86_400 + hour * 3_600 + minute * 60 + second - offset
  return Date(timeIntervalSince1970: Double(seconds) + fraction)
}

/// The number of days in `month` of `year` in the Gregorian calendar.
private func daysInMonth(_ month: Int, year: Int) -> Int {
  let leap =
    year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400))
  switch month {
  case 2: return leap ? 29 : 28
  case 4, 6, 9, 11: return 30
  default: return 31
  }
}

/// The days from 1970-01-01 to the date in the proleptic Gregorian calendar (H. Hinnant's
/// `days_from_civil`).
private func daysFromCivil(year: Int, month: Int, day: Int) -> Int {
  let y = month <= 2 ? year - 1 : year
  let era = (y >= 0 ? y : y - 399) / 400
  let yearOfEra = y - era * 400
  let monthFromMarch = (month + 9) % 12
  let dayOfYear = (153 * monthFromMarch + 2) / 5 + day - 1
  let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
  return era * 146_097 + dayOfEra - 719_468
}

/// A position in the bytes of an ISO 8601 text, read left to right by the parser.
private struct ISOCursor {
  /// The text's UTF-8 bytes.
  private let bytes: [UInt8]
  /// The next byte to read.
  private var index = 0

  /// Whether every byte has been read.
  var atEnd: Bool { index == bytes.count }

  /// A cursor at the start of `text`.
  init(_ text: String) {
    bytes = Array(text.utf8)
  }

  /// Reads `mark` when it is the next byte, and reports whether it did.
  mutating func take(_ mark: Unicode.Scalar) -> Bool {
    guard index < bytes.count, bytes[index] == UInt8(ascii: mark) else {
      return false
    }
    index += 1
    return true
  }

  /// Reads exactly `count` digits and returns their value, or nil when they are absent.
  mutating func number(_ count: Int) -> Int? {
    guard index + count <= bytes.count else {
      return nil
    }
    var value = 0
    for byte in bytes[index..<index + count] {
      guard (0x30...0x39).contains(byte) else {
        return nil
      }
      value = value * 10 + Int(byte - 0x30)
    }
    index += count
    return value
  }

  /// Reads the digits after a `.` as a fraction of a second: one to nine digits, or nil.
  mutating func fraction() -> Double? {
    var digits = 0
    var value = 0
    while index < bytes.count, (0x30...0x39).contains(bytes[index]) {
      guard digits < 9 else {
        return nil
      }
      value = value * 10 + Int(bytes[index] - 0x30)
      digits += 1
      index += 1
    }
    guard digits > 0 else {
      return nil
    }
    var scale = 1
    for _ in 0..<digits {
      scale *= 10
    }
    return Double(value) / Double(scale)
  }

  /// Reads an offset from UTC, `Z` or `±hh:mm`, and returns it in seconds east of UTC.
  mutating func offset() -> Int? {
    if take("Z") {
      return 0
    }
    let sign: Int
    if take("+") {
      sign = 1
    } else if take("-") {
      sign = -1
    } else {
      return nil
    }
    guard let hours = number(2), take(":"), let minutes = number(2),
      (0...23).contains(hours), (0...59).contains(minutes)
    else {
      return nil
    }
    return sign * (hours * 3_600 + minutes * 60)
  }
}
