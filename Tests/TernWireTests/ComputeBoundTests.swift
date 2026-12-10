import Synchronization
import TernComputeBound
import Testing

#if canImport(Darwin)
  import Darwin

  /// The trait `.computeBound`: that the body runs at utility priority for its whole run,
  /// and that the test's task-local values and its cancel reach it.
  @Suite(.timeLimit(.minutes(1)))
  struct ComputeBoundTests {
    /// The kernel's scheduling priority of the current thread: 31 for the default quality
    /// of service, 20 for utility. The quality of service a thread asks for is no check,
    /// since Dispatch may run the thread above it.
    static func schedulingPriority() throws -> Int32 {
      let integer = MemoryLayout<integer_t>.size
      var info = [integer_t](
        repeating: 0, count: MemoryLayout<thread_extended_info_data_t>.size / integer)
      var count = mach_msg_type_number_t(info.count)
      let result = unsafe thread_info(
        pthread_mach_thread_np(pthread_self()), thread_flavor_t(THREAD_EXTENDED_INFO),
        &info,
        &count)
      try #require(result == KERN_SUCCESS)
      let offset = try #require(
        MemoryLayout<thread_extended_info_data_t>.offset(of: \.pth_priority))
      return info[offset / integer]
    }

    @Test(.computeBound)
    func `the body runs at utility priority before and after it suspends`() async throws {
      #expect(try Self.schedulingPriority() <= 20)
      try await Task.sleep(for: .milliseconds(10))
      #expect(try Self.schedulingPriority() <= 20)
    }

    @Test
    func `the body has the test's task-local values and records the test's issues`()
      async throws
    {
      let test = try #require(Test.current)
      let seen = Mutex<Test.ID?>(nil)
      await withKnownIssue {
        try await ComputeBound.computeBound.provideScope(for: test, testCase: nil) {
          seen.withLock { $0 = Test.current?.id }
          Issue.record("recorded in the body")
        }
      }
      #expect(seen.withLock { $0 } == test.id)
    }

    @Test
    func `a cancel of the test reaches a body that runs`() async throws {
      let test = try #require(Test.current)
      let (started, starting) = AsyncStream<Void>.makeStream()
      let body = Task {
        try await ComputeBound.computeBound.provideScope(for: test, testCase: nil) {
          starting.yield()
          while !Task.isCancelled { await Task.yield() }
        }
      }
      for await _ in started { break }
      body.cancel()
      try await body.value
    }

    @Test
    func `a cancel of the test before the body starts reaches the body`() async throws {
      let test = try #require(Test.current)
      let wasCancelled = Mutex(false)
      try await Task {
        unsafe withUnsafeCurrentTask { task in unsafe task?.cancel() }
        try await ComputeBound.computeBound.provideScope(for: test, testCase: nil) {
          wasCancelled.withLock { $0 = Task.isCancelled }
        }
      }.value
      #expect(wasCancelled.withLock { $0 })
    }
  }
#endif
