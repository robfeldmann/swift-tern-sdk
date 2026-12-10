import TernSDK
import TernSDKTesting

/// A scripted terminal whose reads stop the test unless they run on `actor`.
struct OnActorTerminal: Terminal, ~Copyable {
  var scripted: ScriptedTerminal
  let actor: any Actor

  var now: ManualClock.Instant { scripted.now }
  var waker: (any TerminalWaker)? { scripted.waker }
  var size: TerminalSize? { scripted.size }

  mutating func write(_ bytes: [UInt8]) async throws(TerminalError) {
    try await scripted.write(bytes)
  }

  mutating func read(timeout: Duration?) async throws(TerminalError) -> TerminalRead {
    actor.preconditionIsolated("the terminal read off the caller's actor")
    return try await scripted.read(timeout: timeout)
  }

  mutating func noteModes(_ modes: TerminalModes) {
    scripted.noteModes(modes)
  }

  mutating func restore() throws(TerminalError) {
    try scripted.restore()
  }
}
