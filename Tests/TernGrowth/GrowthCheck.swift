import Foundation
import Synchronization

/// Whether some work takes time that grows with its size, not its square: the one measure
/// of the size tests of `TernWire` and `TernCore`.
///
/// A wall limit decides nothing on a machine of unknown speed, so the check times one run
/// against another: the same work at two sizes, the large one `growth` times the small. A
/// linear body takes `growth` times as long; a quadratic one `growth` squared. The bound
/// between them is three times the linear ratio, which a busy or slow machine does not
/// move when the clock counts only what this thread computes.
package enum GrowthCheck {
  /// Resumes a continuation once, with whichever result comes first.
  private final class First: Sendable {
    private let continuation: Mutex<CheckedContinuation<Bool, Never>?>

    /// Whether a result has come.
    var isResolved: Bool {
      continuation.withLock { $0 == nil }
    }

    init(_ continuation: CheckedContinuation<Bool, Never>) {
      self.continuation = Mutex(continuation)
    }

    func resume(_ result: Bool) {
      continuation.withLock { $0.take() }?.resume(returning: result)
    }
  }

  /// How much longer than its processor time the work ran by the wall clock, the largest
  /// of its runs, at least 1: how much other threads held it back. The limit on a hang
  /// stretches by it.
  private final class Stretch: Sendable {
    private let largest = Mutex(1.0)

    var value: Double {
      largest.withLock { $0 }
    }

    func record(_ stretch: Double) {
      largest.withLock { $0 = max($0, stretch) }
    }
  }

  /// How many times as large the large size is as the small.
  private static let growth = 8

  /// How much longer than the small size the large one may take: three times what a
  /// linear body takes (`growth` times as long), and well under what a quadratic one does
  /// (`growth` squared). A body that copies as much as it does other work at the small
  /// size is already past it; a copy that is small beside a debug build's per-byte work
  /// belongs to a count, as in `GrowthOfBuffersTests`.
  private static let allowedRatio = Double(3 * growth)

  /// How many times each size runs, at most, after the first run of the small one.
  private static let rounds = 5

  /// The most that the wall limit on a hang stretches by, so that one run a sleeping or
  /// paused machine held back cannot put the limit past a suite's own: 45 seconds six
  /// times over is under the five minutes the size tests' suites allow.
  private static let largestStretch = 6.0

  /// The calling thread's processor time, in nanoseconds, or `nil` where the platform
  /// gives none without a pointer. Apple's gives it exactly; Linux's gives it as the
  /// scheduler accounts it, which lags by up to a tick unless the thread yields first,
  /// so a run counts only if it is long beside a tick.
  private static func threadNanoseconds() -> UInt64? {
    #if canImport(Darwin)
      return clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
    #elseif os(Linux)
      _ = sched_yield()
      guard
        let text = try? String(
          contentsOfFile: "/proc/thread-self/schedstat", encoding: .utf8),
        let field = text.split(separator: " ").first
      else {
        return nil
      }
      return UInt64(field)
    #else
      return nil
    #endif
  }

  /// How long `work` ran: in the thread's processor time where the platform gives it,
  /// which other threads' use of the machine does not stretch as it does the wall
  /// clock; elsewhere in wall time.
  private static func measure(_ stretch: Stretch, _ work: () -> Void) -> Duration {
    let clock = ContinuousClock()
    let wallStart = clock.now
    let processorStart = threadNanoseconds()
    work()
    let processorEnd = threadNanoseconds()
    let wall = clock.now - wallStart
    guard let processorStart, let processorEnd, processorEnd > processorStart else {
      return wall
    }
    let processor = Duration.nanoseconds(processorEnd - processorStart)
    stretch.record(wall / processor)
    return processor
  }

  /// Whether the work `make` gives reads a body of `growth * count` in at most
  /// `allowedRatio` times what it takes at `count`, and gives the right answer (`true`)
  /// at both.
  ///
  /// The sizes run alternately, up to `rounds` times each, and the quickest run of each
  /// counts, which drops a run that the machine held back; the check ends once those fit
  /// the ratio. `make` builds the input for a size before the clock starts, and gives
  /// the work to time. The small size runs once more first, uncounted, because the first
  /// run of a body is slower than the rest.
  ///
  /// The work runs on a thread of its own, and the check gives up on it after
  /// `hangLimit` of wall time for every unit of the stretch the machine puts on it, up to
  /// `largestStretch`, so a body that is quadratic by far fails instead of hanging. That
  /// limit only bounds a hang: it is no measure of speed.
  package static func isLinear(
    at count: Int,
    hangLimit: Duration = .seconds(45),
    _ make: (_ size: Int) -> @Sendable () -> Bool
  ) async -> Bool {
    let small = make(count)
    let large = make(growth * count)
    let stretch = Stretch()
    return await withCheckedContinuation { continuation in
      let first = First(continuation)
      let thread = Thread {
        // The first run of a body is slower than the rest; the rounds time the rest.
        var isRight = false
        _ = Self.measure(stretch) { isRight = small() }
        guard isRight else {
          first.resume(false)
          return
        }
        var quickest = (small: Duration.seconds(1_000), large: Duration.seconds(1_000))
        for _ in 0..<Self.rounds {
          let smallTime = Self.measure(stretch) { isRight = small() }
          let largeTime = Self.measure(stretch) { isRight = isRight && large() }
          guard isRight else {
            first.resume(false)
            return
          }
          quickest = (min(quickest.small, smallTime), min(quickest.large, largeTime))
          if quickest.large <= quickest.small * Self.allowedRatio {
            first.resume(true)
            return
          }
        }
        first.resume(false)
      }
      // Below the cooperative pool's threads, so that on a machine of few cores the
      // tests that suspend run first; the clock counts the thread's own time.
      thread.qualityOfService = .utility
      thread.start()
      Task {
        let clock = ContinuousClock()
        let start = clock.now
        while !first.isResolved {
          try? await Task.sleep(for: .milliseconds(250))
          if clock.now - start > hangLimit * min(stretch.value, Self.largestStretch) {
            first.resume(false)
          }
        }
      }
    }
  }
}
