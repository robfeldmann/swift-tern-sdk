import ExampleSupport
import Foundation
import TernSDK

/// Writes `text` to standard output at once.
func say(_ text: String) throws {
  try FileHandle.standardOutput.write(contentsOf: Data(text.utf8))
}

/// Prints the build as lines of plain text, where Tern is not.
@MainActor
func plainRun(clock: ExampleClock, started: Date) async throws {
  for (index, step) in steps.enumerated() {
    try say("\(step)...\n")
    try await clock.sleep(for: stepDuration)
    try say(
      "\(bar(Double(index + 1) / Double(steps.count))) \(index + 1)/\(steps.count)\n")
  }
  try say(doneLine(took: milliseconds(from: started, to: clock.now)) + "\n")
}

#if os(macOS) || os(Linux) || os(Windows)
  /// Whether the user asked to stop, which the task that reads the session sets.
  @MainActor
  final class Stop {
    var requested = false
  }

  /// Runs the build on a flow surface: a card whose log and bar grow with each step,
  /// until the steps are done or Control-C, with any other modifiers, stops them; closes the session, and returns the
  /// line to print once the terminal is back as it was.
  @MainActor
  func run(_ session: Session<Never>, clock: ExampleClock, started: Date) async throws
    -> String
  {
    let stop = Stop()
    let watcher = Task { @MainActor in
      for try await input in session {
        if case .key(let key) = input, key.modifiers.contains(.control), key.name == "c" {
          stop.requested = true
        }
      }
    }
    do {
      let surface = try await session.open(.init(mode: .flow))
      var log = ""
      try await session.render(buildPage(done: 0, took: nil, log: log), on: surface)
      for (index, step) in steps.enumerated() {
        if stop.requested {
          break
        }
        log += logLine(step, at: clock.now)
        try await session.render(buildPage(done: index, took: nil, log: log), on: surface)
        try await clock.sleep(for: stepDuration)
        log += stepDone
        try await session.render(
          buildPage(done: index + 1, took: nil, log: log), on: surface)
      }
      let took = milliseconds(from: started, to: clock.now)
      try await session.render(
        buildPage(done: steps.count, took: took, log: log), on: surface)
      try await session.close()
      try await watcher.value
      return stop.requested ? "Stopped." : doneLine(took: took)
    } catch {
      watcher.cancel()
      try? await session.close()
      try? await watcher.value
      throw error
    }
  }
#endif

do {
  let clock = ExampleClock(environment: ProcessInfo.processInfo.environment)
  let started = clock.now
  #if os(macOS) || os(Linux) || os(Windows)
    if let session = try await Session<Never>.connect(
      .init(hello: .init(versions: [1], app: "progress")))
    {
      try say(try await run(session, clock: clock, started: started) + "\n")
    } else {
      try await plainRun(clock: clock, started: started)
    }
  #else
    try await plainRun(clock: clock, started: started)
  #endif
} catch {
  try? FileHandle.standardError.write(contentsOf: Data("progress: \(error)\n".utf8))
  exit(1)
}
