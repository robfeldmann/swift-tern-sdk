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
/// The thread is that of a serial dispatch queue made for each test case. A body isolated
/// to an actor stays on that actor, so the trait does nothing in a `@MainActor` suite.
/// Elsewhere than Apple's platforms the body runs as it is: the stall has been seen on the
/// macOS runner only.
package struct ComputeBound: TestTrait, TestScoping {
  @concurrent
  package func provideScope(
    for test: Test, testCase: Test.Case?,
    performing function: @concurrent @Sendable () async throws -> Void
  ) async throws {
    #if canImport(Darwin)
      let queue = DispatchSerialQueue(label: "TernComputeBound")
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
