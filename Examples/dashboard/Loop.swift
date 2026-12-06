#if os(macOS) || os(Linux) || os(Windows)
  import ExampleSupport
  import TernSDK

  /// The dashboard's run in Tern, as `dashboard.tsx` runs it: a screen surface titled
  /// `Services`, a render after every action, a refresh that sleeps 600 ms between its
  /// two renders while keys go on being read, and a ticker. The read loop and every task
  /// stay on the main actor.
  @MainActor final class DashboardLoop {
    private let session: Session<Action>
    private let dashboard: Dashboard
    private let clock: ExampleClock
    private var surface: ProgramSession.SurfaceID?
    private var tasks: [Task<Void, any Error>] = []
    /// The first error the read loop or a task met.
    private var failure: (any Error)?

    /// A run of `dashboard` on `session`, whose waits go through `clock`.
    init(session: Session<Action>, dashboard: Dashboard, clock: ExampleClock) {
      self.session = session
      self.dashboard = dashboard
      self.clock = clock
    }

    /// Runs until the user quits or the input ends, then cancels and awaits every task and
    /// closes the session, so the terminal is as it was before the caller writes anything.
    /// Throws the first error the loop or a task met, or the close's.
    func run() async throws {
      do {
        surface = try await session.open(
          .init(mode: .screen, title: "Services", font: .sans))
        try await render()
        tasks.append(
          clock.every(.seconds(1)) { [self] in
            do {
              dashboard.apply(.tick)
              try await render()
            } catch {
              await fail(error)
              throw error
            }
          })
        try await read()
      } catch {
        record(error)
      }
      for task in tasks {
        task.cancel()
      }
      for task in tasks {
        _ = await task.result
      }
      if let failure {
        try? await session.close()
        throw failure
      }
      try await session.close()
    }

    /// Applies each key and each page event the session gives, until one quits.
    private func read() async throws {
      for try await input in session {
        let action: Action
        switch input {
        case .action(let given, from: _): action = given
        case .key(let key): action = Action(key: key)
        case .clipboard, .input: continue
        }
        switch dashboard.apply(action) {
        case .quit:
          return
        case .carryOn:
          try await render()
        case .refreshStarted:
          try await render()
          refreshLater()
        }
      }
    }

    /// Finishes the refresh after 600 ms, without holding up the keys meanwhile.
    private func refreshLater() {
      tasks.append(
        Task { [self] in
          do {
            try await clock.sleep(for: .milliseconds(600))
            dashboard.apply(.finishRefresh)
            try await render()
          } catch is CancellationError {
          } catch {
            await fail(error)
          }
        })
    }

    private func render() async throws {
      guard let surface else {
        return
      }
      try await session.render(dashboard.page(), on: surface)
    }

    private func record(_ error: any Error) {
      if failure == nil {
        failure = error
      }
    }

    /// Notes the first error a task met and closes the session, which ends the read loop.
    private func fail(_ error: any Error) async {
      record(error)
      try? await session.close()
    }
  }
#endif
