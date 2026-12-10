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
    private let continuation: Mutex<CheckedContinuation<Outcome, Never>?>

    /// Whether a result has come.
    var isResolved: Bool {
      continuation.withLock { $0 == nil }
    }

    init(_ continuation: CheckedContinuation<Outcome, Never>) {
      self.continuation = Mutex(continuation)
    }

    func resume(_ result: Outcome) {
      continuation.withLock { $0.take() }?.resume(returning: result)
    }
  }

  /// What the check measured, for its failure to say: each run's processor time and wall
  /// time; the largest stretch, which is how much longer than its processor time the
  /// work ran by the wall clock, at least 1: how much other threads held it back; and,
  /// where the platform lets one thread read another's processor time, the thread of
  /// the work.
  private final class Record: Sendable {
    private struct State {
      var largest = 1.0
      var runs: [String] = []
      var current: (name: String, start: ContinuousClock.Instant)?
      #if canImport(Darwin)
        var port: mach_port_t = 0
      #endif
    }

    private let state = Mutex(State())

    var stretch: Double {
      state.withLock { $0.largest }
    }

    /// The processor time the thread of the work has used in all, or `nil` where the
    /// platform gives none of a thread but the caller's own. Apple's counts what the
    /// scheduler ran of the thread, not the time it waited for a core.
    var processorSoFar: Duration? {
      #if canImport(Darwin)
        let port = state.withLock { $0.port }
        guard port != 0 else {
          return nil
        }
        let integer = MemoryLayout<integer_t>.size
        var info = [integer_t](
          repeating: 0, count: MemoryLayout<thread_basic_info_data_t>.size / integer)
        var count = mach_msg_type_number_t(info.count)
        let result = unsafe thread_info(
          port, thread_flavor_t(THREAD_BASIC_INFO), &info, &count)
        guard
          result == KERN_SUCCESS,
          let user = MemoryLayout<thread_basic_info_data_t>.offset(of: \.user_time),
          let system = MemoryLayout<thread_basic_info_data_t>.offset(of: \.system_time)
        else {
          return nil
        }
        func duration(at offset: Int) -> Duration {
          .seconds(Int(info[offset / integer]))
            + .microseconds(Int(info[offset / integer + 1]))
        }
        return duration(at: user) + duration(at: system)
      #else
        return nil
      #endif
    }

    /// The runs so far, and the one that has not ended.
    var summary: String {
      state.withLock {
        var lines = $0.runs
        if let current = $0.current {
          let wall = ContinuousClock().now - current.start
          lines.append("\(current.name): not ended after \(Self.seconds(wall)) s")
        }
        return lines.joined(separator: "; ")
      }
    }

    /// A duration in seconds, to three places.
    static func seconds(_ duration: Duration) -> String {
      let parts = duration.components
      let value = Double(parts.seconds) + Double(parts.attoseconds) / 1e18
      return value.formatted(.number.precision(.fractionLength(3)))
    }

    /// Notes the calling thread as the one of the work.
    func adoptCurrentThread() {
      #if canImport(Darwin)
        let port = unsafe pthread_mach_thread_np(pthread_self())
        state.withLock { $0.port = port }
      #endif
    }

    func record(_ name: String, stretch: Double?, processor: Duration?, wall: Duration) {
      state.withLock {
        if let stretch { $0.largest = max($0.largest, stretch) }
        let cpu =
          processor.map { "\(Self.seconds($0)) s of processor time" }
          ?? "no processor time"
        $0.runs.append("\(name): \(Self.seconds(wall)) s by the wall clock, \(cpu)")
        $0.current = nil
      }
    }

    func begin(_ name: String) {
      state.withLock { $0.current = (name, ContinuousClock().now) }
    }
  }

  /// What a check found: whether the work is linear, and what it measured to say so, for
  /// the message of a test that fails.
  package struct Outcome: Sendable, CustomStringConvertible {
    package let isLinear: Bool
    package let description: String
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

  /// How many times `hangLimit` the wall limit on a hang is at most, so that work that
  /// blocks without using the processor ends the check, and so that one run a sleeping
  /// or paused machine held back cannot put the limit past a suite's own: 45 seconds six
  /// times over is under the five minutes the size tests' suites allow. Where the
  /// thread's processor time cannot be read from outside, the wall limit is the stretch
  /// the machine has put on the runs so far, up to this.
  package static let largestStretch = 6.0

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
  /// clock; elsewhere in wall time. The run is noted in `record` under `name`.
  private static func measure(
    _ name: String, _ record: Record, _ work: () -> Void
  ) -> Duration {
    let clock = ContinuousClock()
    record.begin(name)
    let wallStart = clock.now
    let processorStart = threadNanoseconds()
    work()
    let processorEnd = threadNanoseconds()
    let wall = clock.now - wallStart
    guard let processorStart, let processorEnd, processorEnd > processorStart else {
      record.record(name, stretch: nil, processor: nil, wall: wall)
      return wall
    }
    let processor = Duration.nanoseconds(processorEnd - processorStart)
    record.record(name, stretch: wall / processor, processor: processor, wall: wall)
    return processor
  }

  /// Whether the work `make` gives reads a body of `growth * count` in at most
  /// `allowedRatio` times what it takes at `count`, and gives the right answer (`true`)
  /// at both. The outcome says what the check measured: each run's times, and how the
  /// check ended.
  ///
  /// The sizes run alternately, up to `rounds` times each, and the quickest run of each
  /// counts, which drops a run that the machine held back; the check ends once those fit
  /// the ratio. `make` builds the input for a size before the clock starts, and gives
  /// the work to time. The small size runs once more first, uncounted, because the first
  /// run of a body is slower than the rest.
  ///
  /// The work runs on a thread of its own, and the check gives up on it in either of two
  /// ways, so a body that is quadratic by far fails instead of hanging. Once it has used
  /// `hangLimit` of processor time, however long a busy machine keeps it waiting for a
  /// core (where one thread cannot read another's processor time, after `hangLimit` of
  /// wall time for every unit of the stretch the machine has put on the runs so far). Or
  /// once `hangLimit` times `largestStretch` (or `stretchLimit`, which a test of the
  /// first sets high) of wall time has passed, which ends work
  /// that blocks without using the processor. The outcome says which. The limits only
  /// bound a hang: they are no measure of speed.
  package static func isLinear(
    at count: Int,
    hangLimit: Duration = .seconds(45),
    stretchLimit: Double = largestStretch,
    _ make: (_ size: Int) -> @Sendable () -> Bool
  ) async -> Outcome {
    let small = make(count)
    let large = make(growth * count)
    let record = Record()
    let sizes = "small \(count), large \(growth * count)"
    return await withCheckedContinuation { continuation in
      let first = First(continuation)
      let end: @Sendable (Bool, String) -> Void = { isLinear, how in
        first.resume(
          Outcome(isLinear: isLinear, description: "\(how) (\(sizes); \(record.summary))")
        )
      }
      let thread = Thread {
        record.adoptCurrentThread()
        // The first run of a body is slower than the rest; the rounds time the rest.
        var isRight = false
        _ = Self.measure("first small", record) { isRight = small() }
        guard isRight else {
          end(false, "the small size gave a wrong answer")
          return
        }
        var quickest = (small: Duration.seconds(1_000), large: Duration.seconds(1_000))
        for round in 1...Self.rounds {
          let smallTime = Self.measure("small \(round)", record) { isRight = small() }
          let largeTime = Self.measure("large \(round)", record) {
            isRight = isRight && large()
          }
          guard isRight else {
            end(false, "a size gave a wrong answer")
            return
          }
          quickest = (min(quickest.small, smallTime), min(quickest.large, largeTime))
          if quickest.large <= quickest.small * Self.allowedRatio {
            end(true, "linear")
            return
          }
        }
        end(
          false,
          "the quickest large run took \(Record.seconds(quickest.large)) s and the quickest "
            + "small \(Record.seconds(quickest.small)) s, a ratio of "
            + "\(Record.seconds(.seconds(quickest.large / quickest.small))), over "
            + "\(Self.allowedRatio)")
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
          let waited = clock.now - start
          #if canImport(Darwin)
            // Until the thread of the work has started there is no processor time to
            // read, and the wall backstop alone bounds the wait.
            if let processor = record.processorSoFar, processor > hangLimit {
              end(
                false,
                "the work used \(Record.seconds(processor)) s of processor time without "
                  + "ending, over the hang limit of \(Record.seconds(hangLimit)) s")
            }
          #else
            let scaled = hangLimit * min(record.stretch, stretchLimit)
            if waited > scaled {
              end(
                false,
                "no end after \(Record.seconds(waited)) s of wall time, over the hang "
                  + "limit of \(Record.seconds(scaled)) s (\(Record.seconds(hangLimit)) s "
                  + "times the stretch \(Record.seconds(.seconds(record.stretch))))")
            }
          #endif
          let backstop = hangLimit * stretchLimit
          if waited > backstop {
            end(
              false,
              "no end after \(Record.seconds(waited)) s of wall time, over the wall "
                + "backstop of \(Record.seconds(backstop)) s (\(Record.seconds(hangLimit)) "
                + "s times \(Record.seconds(.seconds(stretchLimit))))")
          }
        }
      }
    }
  }
}
