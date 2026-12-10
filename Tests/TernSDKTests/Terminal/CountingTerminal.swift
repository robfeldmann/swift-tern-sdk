import TernSDK
import TernSDKTesting

/// A program's terminal, which does nothing of its own when it ends: it forwards to a
/// scripted terminal and counts the calls of ``restore()``, so a test can tell a restore
/// the code under test made from the scripted terminal's restore on its way out.
struct CountingTerminal: Terminal, ~Copyable {
  /// How many times ``restore()`` was called.
  final class Restores {
    var calls = 0
  }

  var scripted: ScriptedTerminal
  let restores = Restores()
  /// Runs after each write the terminal takes.
  var onWrite: (() -> Void)?
  /// How many reads the terminal answers; every later one finds the input ended, so code
  /// that reads again and again after a wake, and never moves the terminal's time, ends the test
  /// in a failure and does not spin.
  var readLimit: Int?
  private var reads = 0

  var now: ManualClock.Instant { scripted.now }
  var waker: (any TerminalWaker)? { scripted.waker }
  var size: TerminalSize? { scripted.size }

  init(_ scripted: consuming ScriptedTerminal) {
    self.scripted = scripted
  }

  mutating func write(_ bytes: [UInt8]) async throws(TerminalError) {
    try await scripted.write(bytes)
    onWrite?()
  }

  mutating func read(timeout: Duration?) async throws(TerminalError) -> TerminalRead {
    reads += 1
    if let readLimit, reads > readLimit {
      return .closed
    }
    return try await scripted.read(timeout: timeout)
  }

  mutating func noteModes(_ modes: TerminalModes) {
    scripted.noteModes(modes)
  }

  mutating func restore() throws(TerminalError) {
    restores.calls += 1
    try scripted.restore()
  }
}
