import Foundation
import Synchronization
import Testing

@testable import TernCore

/// `plain` strips a string in time that grows with its length, not its square, however
/// many sequences it opens and never ends.
@Suite(.timeLimit(.minutes(1)))
struct PlainSizeTests {
  /// Resumes a continuation once, with whichever result comes first.
  private final class First: Sendable {
    private let continuation: Mutex<CheckedContinuation<Bool, Never>?>

    init(_ continuation: CheckedContinuation<Bool, Never>) {
      self.continuation = Mutex(continuation)
    }

    func resume(_ result: Bool) {
      continuation.withLock { $0.take() }?.resume(returning: result)
    }
  }

  /// The size of a string at the small end, in repeats; the large end is `growth` times it.
  private static let count = 2_500
  private static let growth = 8

  /// How much longer than the small size the large one may take: three times what a
  /// linear strip takes (`growth` times as long), and well under what a quadratic one
  /// does (`growth` squared).
  private static let allowedRatio = Double(3 * growth)

  /// How long `work` runs, in the calling thread's processor time where the platform
  /// gives it, which other threads' use of the machine does not stretch as it does the
  /// wall clock; elsewhere in wall time.
  private static func measure(_ work: () -> Void) -> Duration {
    #if canImport(Darwin)
      let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
      work()
      return .nanoseconds(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start)
    #else
      return ContinuousClock().measure(work)
    #endif
  }

  /// Whether stripping `text(size)` takes at most `allowedRatio` times as long at `growth
  /// * count` repeats as at `count`, and writes what `expected` says at both.
  ///
  /// The sizes run alternately, up to three times each, and the quickest run of each
  /// counts, so a run a busy core held back does not decide. The work runs on a thread of
  /// its own, and the test gives up on it after `hangLimit`, so a strip that is quadratic
  /// by far fails the test instead of hanging it.
  private static func growsLinearly(
    hangLimit: Duration = .seconds(30),
    text: @escaping @Sendable (_ size: Int) -> String,
    expected: @escaping @Sendable (_ size: Int) -> String
  ) async -> Bool {
    await withCheckedContinuation { continuation in
      let first = First(continuation)
      Thread {
        let small = text(count)
        let large = text(growth * count)
        func right(_ input: String, _ size: Int) -> Bool {
          Array(PlainText.strip(input).unicodeScalars)
            == Array(expected(size).unicodeScalars)
        }
        // The first run is slower than the rest; the rounds time the rest.
        guard right(small, count) else {
          first.resume(false)
          return
        }
        var quickest = (small: Duration.seconds(1_000), large: Duration.seconds(1_000))
        for _ in 0..<3 {
          var isRight = false
          let smallTime = Self.measure { isRight = right(small, count) }
          let largeTime = Self.measure {
            isRight = isRight && right(large, growth * count)
          }
          guard isRight else {
            first.resume(false)
            return
          }
          quickest = (min(quickest.small, smallTime), min(quickest.large, largeTime))
          if quickest.large <= quickest.small * allowedRatio {
            first.resume(true)
            return
          }
        }
        first.resume(false)
      }.start()
      Task {
        try? await Task.sleep(for: hangLimit)
        first.resume(false)
      }
    }
  }

  @Test
  func `an 8-bit OSC introducer repeated, with nothing to end it, strips in linear time`()
    async
  {
    let linear = await Self.growsLinearly(
      text: { String(repeating: "\u{9D}", count: $0) }, expected: { _ in "" })

    #expect(linear)
  }

  @Test
  func
    `a DCS introducer and a letter repeated, with nothing to end them, strip in linear time`()
    async
  {
    let linear = await Self.growsLinearly(
      text: { String(repeating: "\u{90}x", count: $0) },
      expected: { String(repeating: "x", count: $0) })

    #expect(linear)
  }

  @Test
  func
    `an APC introducer repeated and an ESC with no backslash after it strip in linear time`()
    async
  {
    let linear = await Self.growsLinearly(
      text: { String(repeating: "\u{9F}", count: $0) + "\u{1B}!" },
      expected: { _ in "!" })

    #expect(linear)
  }
}
