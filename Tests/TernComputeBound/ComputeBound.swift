package import Testing

#if canImport(Darwin)
  import Dispatch
#endif

/// A test that computes for a second or more without suspending: on Apple's platforms its
/// body runs on a thread of its own, not on the cooperative pool.
///
/// The pool has a thread for each core, three on a CI runner, and Swift Testing runs every
/// test on it. A synchronous body holds its thread until it returns, so a few of them hold
/// the whole pool, and every other test waits for a thread at each suspension: the loop
/// tests, which suspend hundreds of times, then end only when the long bodies do, past
/// their time limits. On a thread of its own the body shares the cores with the rest, and
/// the pool stays free for the tests that suspend.
///
/// The thread is a serial dispatch queue's, one for each test case, which Dispatch gives a
/// thread however busy the cores are. Its quality of service is utility, below the pool's,
/// so when cores are short the tests that suspend run first. Elsewhere Dispatch has no
/// queue that is a task executor, and a task executor of threads takes code marked
/// `unsafe`, so the body stays on the pool.
package struct ComputeBound: TestTrait, TestScoping {
  @concurrent
  package func provideScope(
    for test: Test, testCase: Test.Case?,
    performing function: @concurrent @Sendable () async throws -> Void
  ) async throws {
    #if canImport(Darwin)
      let queue = DispatchSerialQueue(label: "TernComputeBound", qos: .utility)
      try await withTaskExecutorPreference(queue, operation: function)
    #else
      try await function()
    #endif
  }
}

extension Trait where Self == ComputeBound {
  /// The test's body runs on a thread of its own, off the cooperative pool, on Apple's
  /// platforms.
  package static var computeBound: Self { Self() }
}
