import ExampleSupport
import TernSDK

/// What the example does with its environment, as `main.swift` calls it, and the exit
/// status it ends with. `connect` is `Session.connect`, given the `hello` of this program;
/// it gives nil where Tern is not, and the dashboard is then printed as plain text through
/// `standardOutput`, stacked, at the width `dashboard.tsx` falls back on, 100 (it uses
/// that whenever standard output is not a terminal, as a pipe is, and reads no `COLUMNS`).
/// In Tern, the dashboard runs until the user quits. An error ends with its message on
/// `standardError`, and the status 1. `sleep` is the clock's sleeper, where the default
/// waits.
@MainActor func runDashboard(
  environment: [String: String],
  connect: (ProgramSession.Configuration) async throws -> Session<Action>?,
  sleep: (@MainActor (Duration) async throws -> Void)? = nil,
  standardOutput: (String) -> Void,
  standardError: (String) -> Void
) async -> Int32 {
  let clock = ExampleClock(environment: environment, sleep: sleep)
  let dashboard = Dashboard(clock: clock, random: ExampleRandom(environment: environment))
  do {
    guard
      let session = try await connect(
        .init(hello: .init(versions: [1], app: "dashboard")))
    else {
      standardOutput(plain(dashboard.main(stacked: true), columns: 100))
      return 0
    }
    try await DashboardLoop(session: session, dashboard: dashboard, clock: clock).run()
    return 0
  } catch {
    standardError("dashboard: \(error)\n")
    return 1
  }
}
