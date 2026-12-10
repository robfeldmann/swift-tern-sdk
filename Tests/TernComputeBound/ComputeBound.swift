package import Testing

#if canImport(Darwin)
  import Dispatch
  import Synchronization
#endif

/// A test with a plain body that computes, or waits on a child process, for a tenth of a
/// second or more without suspending: on Apple's platforms its
/// body runs off the cooperative pool, as a task at utility priority.
///
/// The pool has a thread for each core, three on a CI runner, and Swift Testing runs every
/// test on it. A synchronous body holds its thread until it returns, so a few of them hold
/// the whole pool, and every other test waits for a thread at each suspension. Off the pool
/// at the test's own priority the bodies still take the cores; at utility the scheduler
/// gives the cores to the pool's threads first, and the bodies take what the rest leave.
///
/// The body runs as a task of its own, on a serial dispatch queue made for each test case,
/// at utility priority for its whole run, suspensions included. The test waits for it
/// through a continuation, since awaiting the task's value would raise the task to the
/// test's priority; a cancel of the test, as its time limit gives, is passed on to the
/// body's task. The task inherits the test's task-local values, so `Test.current` and the
/// issues the body records stay the test's. A body isolated to an actor runs on that actor,
/// so the trait does nothing in a `@MainActor` suite. Elsewhere than Apple's platforms the
/// body runs as it is: the stall has been seen on the macOS runner only.
package struct ComputeBound: TestTrait, TestScoping {
  @concurrent
  package func provideScope(
    for test: Test, testCase: Test.Case?,
    performing function: @concurrent @Sendable () async throws -> Void
  ) async throws {
    #if canImport(Darwin)
      // The task holds the body through `Body`, which lets go of it before the test is
      // resumed, so that `withoutActuallyEscaping` finds it held by no one.
      try await withoutActuallyEscaping(function) { function in
        let body = Body(function)
        try await withTaskCancellationHandler {
          try await withCheckedThrowingContinuation { continuation in
            body.start {
              Task(
                executorPreference: DispatchSerialQueue(label: "TernComputeBound"),
                priority: .utility
              ) {
                do {
                  try await body.run()
                  continuation.resume()
                } catch {
                  continuation.resume(throwing: error)
                }
              }
            }
          }
        } onCancel: {
          body.cancel()
        }
      }
    #else
      try await function()
    #endif
  }
}

#if canImport(Darwin)
  /// The test's body and the task that runs it, kept for a cancel that may come before
  /// the task exists.
  private final class Body: Sendable {
    typealias Function = @concurrent @Sendable () async throws -> Void

    private struct State {
      var function: Function?
      var task: Task<Void, Never>?
      var isCancelled = false
    }

    private let state: Mutex<State>

    init(_ function: @escaping Function) {
      state = Mutex(State(function: function))
    }

    /// Runs the body once, and lets go of it on return.
    @inline(never)
    func run() async throws {
      let function = state.withLock { state in
        defer { state.function = nil }
        return state.function
      }
      try await function?()
    }

    /// Makes the task while holding the lock `run()` takes, so that the body cannot
    /// start before a cancel that came first has reached its task.
    func start(_ make: () -> Task<Void, Never>) {
      state.withLock { state in
        let task = make()
        state.task = task
        if state.isCancelled { task.cancel() }
      }
    }

    func cancel() {
      state.withLock { state in
        state.isCancelled = true
        return state.task
      }?.cancel()
    }
  }
#endif

extension Trait where Self == ComputeBound {
  /// The test's body runs off the cooperative pool, as a task at utility priority, on
  /// Apple's platforms.
  package static var computeBound: Self { Self() }
}
