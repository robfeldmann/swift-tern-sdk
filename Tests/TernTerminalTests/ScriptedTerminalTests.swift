import CustomDump
import TernTerminal
import TernTerminalTesting
import Testing

/// The rules of ``Terminal`` that the sessions' tests lean on, as ``ScriptedTerminal``
/// keeps them: time passes only when a read says so, a wake is kept for the next read,
/// and a refused write is refused once and logged.
struct ScriptedTerminalTests {
  /// Every read until one ends the input or times out, as results.
  private static func readAll(
    _ terminal: inout ScriptedTerminal, timeout: Duration?
  ) async -> [Result<TerminalRead, TerminalError>] {
    var reads: [Result<TerminalRead, TerminalError>] = []
    while true {
      do throws(TerminalError) {
        let read = try await terminal.read(timeout: timeout)
        reads.append(.success(read))
        if read == .closed || read == .timedOut {
          return reads
        }
      } catch {
        reads.append(.failure(error))
      }
    }
  }

  @Test
  func `a timed read times out at once in silence and the bytes after it come next`()
    async
  {
    var terminal = ScriptedTerminal(steps: [.bytes([0x61]), .quiet, .bytes([0x62])])
    var reads = await Self.readAll(&terminal, timeout: .milliseconds(30))
    reads += await Self.readAll(&terminal, timeout: .milliseconds(30))
    expectNoDifference(
      reads,
      [
        .success(.bytes([0x61])), .success(.timedOut), .success(.bytes([0x62])),
        .success(.timedOut),
      ])
  }

  @Test func `an unbounded read waits through silence and ends with the script`() async {
    var terminal = ScriptedTerminal(
      steps: [.quiet, .failure(.system(.read, code: 5)), .bytes([0x61])])
    let reads = await Self.readAll(&terminal, timeout: nil)
    expectNoDifference(
      reads,
      [.failure(.system(.read, code: 5)), .success(.bytes([0x61])), .success(.closed)])
  }

  @Test func `a wake while no read waits ends the next read, once`() async throws {
    var terminal = ScriptedTerminal(steps: [.bytes([0x61])], wakes: true)
    let scriptedWaker = terminal.waker
    let waker = try #require(scriptedWaker)
    waker.wake()
    waker.wake()
    let reads = await Self.readAll(&terminal, timeout: .zero)
    expectNoDifference(
      reads, [.success(.woken), .success(.bytes([0x61])), .success(.timedOut)])
  }

  @Test func `a wake from another task ends an unbounded wait`() async throws {
    var terminal = ScriptedTerminal(wakes: true)
    let scriptedWaker = terminal.waker
    let waker = try #require(scriptedWaker)
    let waking = Task.detached {
      try await Task.sleep(for: .milliseconds(10))
      waker.wake()
    }
    let read = try await terminal.read(timeout: nil)
    try await waking.value
    #expect(read == .woken)
  }

  @Test func `a refused write is refused once and logged, and a restore is logged once`()
    async
  {
    var terminal = ScriptedTerminal.answeringFirstQuery(
      with: [.bytes([0x72])], refusing: [Array("\u{1B}_tsp;q;".utf8)])
    let log = terminal.log
    let query = Array("\u{1B}_tsp;q;{}\u{1B}\\".utf8)
    var refusals: [TerminalError] = []
    for _ in 0..<2 {
      do throws(TerminalError) {
        try await terminal.write(query)
      } catch {
        refusals.append(error)
      }
    }
    terminal.noteModes([.bracketedPaste, .kittyKeyboard])
    let reads = await Self.readAll(&terminal, timeout: .zero)
    try? terminal.restore()
    try? terminal.restore()
    expectNoDifference(refusals, [.system(.write, code: 5)])
    expectNoDifference(reads, [.success(.bytes([0x72])), .success(.timedOut)])
    expectNoDifference(
      log.entries,
      [
        .refused(query), .wrote(query), .modes([.bracketedPaste, .kittyKeyboard]),
        .restored,
      ])
  }
}
