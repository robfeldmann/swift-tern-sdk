import Foundation
import Synchronization
import TernWire
import Testing

/// JSONTestSuite's parsing cases (`Fixtures/JSONTestSuite/`, from
/// <https://github.com/nst/JSONTestSuite> at `1ef36fa`): a `y_` case must be read, an `n_`
/// case must not, and an `i_` case may go either way; none may crash or hang the reader,
/// and what is read writes back and reads again equal.
///
/// The time limit applies to each case and bounds no speed: a busy machine that runs
/// every case at once keeps each one for as long as the whole run takes, so the limit is
/// the five minutes of the size tests' suites. A case that runs past it records a
/// time-limit issue; it does not end a case still waiting for a reader to start.
@Suite(.timeLimit(.minutes(5)))
struct JSONTestSuiteTests {
  /// What reading one case gave.
  enum Outcome: Equatable, Sendable {
    /// The case was read, and written back it read again equal or not.
    case read(roundTrips: Bool)
    /// The case was not read.
    case rejected
    /// Reading did not finish within the deadline.
    case unfinished
  }

  /// Resumes a continuation once, with whichever outcome comes first, and keeps when the
  /// reader began.
  private final class First: Sendable {
    private let continuation: Mutex<CheckedContinuation<Outcome, Never>?>
    private let began = Mutex<ContinuousClock.Instant?>(nil)

    /// Whether an outcome has come.
    var isResolved: Bool {
      continuation.withLock { $0 == nil }
    }

    init(_ continuation: CheckedContinuation<Outcome, Never>) {
      self.continuation = Mutex(continuation)
    }

    /// Notes that the reader is running.
    func begin() {
      began.withLock { $0 = .now }
    }

    /// Whether the reader began at least `limit` ago.
    func hasRun(for limit: Duration) -> Bool {
      began.withLock { $0.map { .now - $0 >= limit } ?? false }
    }

    func resume(_ outcome: Outcome) {
      continuation.withLock { $0.take() }?.resume(returning: outcome)
    }
  }

  /// The cases' file names, read from the folder: `Bundle.urls(forResourcesWithExtension:)`
  /// gives `[NSURL]` on Linux.
  static let cases: [String] =
    (Bundle.module.url(forResource: "Fixtures/JSONTestSuite", withExtension: nil)
    .flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? [])
    .filter { $0.hasSuffix(".json") }.sorted()

  /// How long a reader may run, from its first instruction, before it counts as hung. A
  /// case takes microseconds, so this only bounds a hang and measures no speed: a runner
  /// that holds the thread back for seconds, as a busy one does with hundreds of threads
  /// started at once, must not fail a reader that reads. It is far under the suite's time
  /// limit, so a reader that hangs fails its own case before that limit is reached.
  private static let hangLimit = Duration.seconds(20)

  /// Reads `bytes` on a thread of its own and waits for it. A reader that has started
  /// and has run for `hangLimit` without finishing fails the case instead of the run; a
  /// reader the machine has not started yet has hung nothing, and the case waits for it
  /// however long that takes. The wait polls because the limit counts from the moment the
  /// reader begins, which is only known once it has.
  private static func read(_ bytes: [UInt8]) async -> Outcome {
    await withCheckedContinuation { continuation in
      let first = First(continuation)
      Thread {
        first.begin()
        guard let value = try? JSONValue(parsing: bytes) else {
          first.resume(.rejected)
          return
        }
        first.resume(
          .read(roundTrips: (try? JSONValue(parsing: value.encoded())) == value))
      }
      .start()
      Task {
        while !first.isResolved {
          if first.hasRun(for: hangLimit) {
            first.resume(.unfinished)
            return
          }
          try? await Task.sleep(for: .milliseconds(250))
        }
      }
    }
  }

  @Test
  func `the suite's cases are all here`() {
    #expect(Self.cases.count == 318)
    #expect(Self.cases.count { $0.hasPrefix("y_") } == 95)
    #expect(Self.cases.count { $0.hasPrefix("n_") } == 188)
    #expect(Self.cases.count { $0.hasPrefix("i_") } == 35)
  }

  @Test(arguments: cases)
  func `each case is read or rejected as the suite says`(name: String) async throws {
    let url = try #require(
      Bundle.module.url(
        forResource: name, withExtension: nil, subdirectory: "Fixtures/JSONTestSuite"))
    let outcome = await Self.read(Array(try Data(contentsOf: url)))

    switch name.prefix(2) {
    case "y_":
      #expect(outcome == .read(roundTrips: true))
    case "n_":
      #expect(outcome == .rejected)
    default:
      #expect(outcome == .rejected || outcome == .read(roundTrips: true))
    }
  }
}
