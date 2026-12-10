package import Testing

#if canImport(Darwin)
  import Darwin
  import Dispatch
#endif

/// A test that computes for a second or more without suspending: on Apple's platforms its
/// body runs on a thread of its own, not on the cooperative pool, at utility quality of
/// service.
///
/// The pool has a thread for each core, three on a CI runner, and Swift Testing runs every
/// test on it. A synchronous body holds its thread until it returns, so a few of them hold
/// the whole pool, and every other test waits for a thread at each suspension. Off the
/// pool, at the task's own priority, the bodies still take the cores: on the runner every
/// other test, the loop tests among them, then ends only when they do. At utility the
/// scheduler runs the pool's threads first, and the bodies take the cores the rest leave.
///
/// The thread is that of a serial dispatch queue made for each test case. A queue's own
/// quality of service does not hold, since Dispatch runs a task's job at the task's
/// priority, and a child task given a lower priority is raised to its parent's; so the
/// body's thread is lowered once the body starts, until it first suspends. A body isolated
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
      try await withTaskExecutorPreference(queue) {
        let given = qos_class_self()
        pthread_set_qos_class_self_np(QOS_CLASS_UTILITY, 0)
        defer { pthread_set_qos_class_self_np(given, 0) }
        try await function()
      }
    #else
      try await function()
    #endif
  }
}

extension Trait where Self == ComputeBound {
  /// The test's body runs on a thread of its own at utility quality of service, off the
  /// cooperative pool, on Apple's platforms.
  package static var computeBound: Self { Self() }
}
