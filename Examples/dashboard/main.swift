import ExampleSupport
import Foundation
import TernSDK

let environment = ProcessInfo.processInfo.environment
let clock = ExampleClock(environment: environment)
let dashboard = Dashboard(clock: clock, random: ExampleRandom(environment: environment))

/// The plain path, where Tern is not: the page, stacked, as text. The width is the
/// constant `dashboard.tsx` falls back on, 100, which it uses whenever standard output is
/// not a terminal, as a pipe is; it reads no `COLUMNS`.
@MainActor func plainPath() {
  // swiftlint:disable:next no_print
  print(plain(dashboard.main(stacked: true), columns: 100), terminator: "")
}

#if os(macOS) || os(Linux) || os(Windows)
  do {
    if let session = try await Session<Action>.connect(
      .init(hello: .init(versions: [1], app: "dashboard")))
    {
      try await DashboardLoop(session: session, dashboard: dashboard, clock: clock).run()
    } else {
      plainPath()
    }
  } catch {
    try? FileHandle.standardError.write(contentsOf: Data("dashboard: \(error)\n".utf8))
    exit(1)
  }
#else
  plainPath()
#endif
