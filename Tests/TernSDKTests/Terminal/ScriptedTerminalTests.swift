import Clocks
import CustomDump
import TernSDK
import TernSDKTesting
import Testing

/// The rules of ``Terminal`` that the sessions' tests lean on, as ``ScriptedTerminal``
/// keeps them: only a read moves the clock, a read may time out or be woken early, the
/// end of the input is final, a wake is kept for the next read, a refused write is
/// refused once and logged, and a restore writes the resets of the modes last noted.
@Suite(.timeLimit(.minutes(1)))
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
  func `a timed read in silence moves the clock by its timeout, and the bytes come next`()
    async
  {
    var terminal = ScriptedTerminal(steps: [.bytes([0x61]), .quiet, .bytes([0x62])])
    let clock = terminal.clock
    var reads = await Self.readAll(&terminal, timeout: .milliseconds(30))
    reads += await Self.readAll(&terminal, timeout: .milliseconds(30))
    expectNoDifference(
      reads,
      [
        .success(.bytes([0x61])), .success(.timedOut), .success(.bytes([0x62])),
        .success(.timedOut),
      ])
    #expect(clock.now == .init(offset: .milliseconds(60)))
  }

  @Test func `bytes that take longer than a read's timeout come to a later read`() async {
    var terminal = ScriptedTerminal(steps: [.bytes([0x61], after: .milliseconds(50))])
    let clock = terminal.clock
    let first = await Self.readAll(&terminal, timeout: .milliseconds(30))
    let second = await Self.readAll(&terminal, timeout: .milliseconds(30))
    expectNoDifference(first, [.success(.timedOut)])
    expectNoDifference(second, [.success(.bytes([0x61])), .success(.timedOut)])
    #expect(clock.now == .init(offset: .milliseconds(80)))
  }

  @Test func `an interrupted read times out before its timeout`() async throws {
    var terminal = ScriptedTerminal(steps: [.interrupted(after: .milliseconds(5))])
    let clock = terminal.clock
    let read = try await terminal.read(timeout: .milliseconds(30))
    #expect(read == .timedOut)
    #expect(clock.now == .init(offset: .milliseconds(5)))
  }

  @Test func `a read woken after a while gives the wake once its time has passed`()
    async throws
  {
    var terminal = ScriptedTerminal(steps: [.woken(after: .milliseconds(20))])
    let clock = terminal.clock
    var reads: [TerminalRead] = []
    var instants: [TestClock<Duration>.Instant] = []
    for _ in 0..<2 {
      reads.append(try await terminal.read(timeout: .milliseconds(15)))
      instants.append(clock.now)
    }
    expectNoDifference(reads, [.timedOut, .woken])
    expectNoDifference(
      instants, [.init(offset: .milliseconds(15)), .init(offset: .milliseconds(20))])
  }

  @Test func `an unbounded read waits through silence, and a failed read ends the input`()
    async
  {
    var terminal = ScriptedTerminal(
      steps: [.quiet, .bytes([0x61]), .failure(.system(.read, code: 5)), .bytes([0x62])])
    let clock = terminal.clock
    let reads = await Self.readAll(&terminal, timeout: nil)
    expectNoDifference(
      reads,
      [.success(.bytes([0x61])), .failure(.system(.read, code: 5)), .success(.closed)])
    #expect(clock.now == .init(offset: .zero))
  }

  @Test func `every read after the input ended finds it ended`() async {
    var terminal = ScriptedTerminal(steps: [.closed, .bytes([0x61])], wakes: true)
    var reads: [Result<TerminalRead, TerminalError>] = []
    for timeout in [nil, .zero, .milliseconds(30)] as [Duration?] {
      reads += await Self.readAll(&terminal, timeout: timeout)
    }
    expectNoDifference(reads, [.success(.closed), .success(.closed), .success(.closed)])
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

  @Test func `a refused write is refused once, and a restore resets the modes once`()
    async
  {
    var terminal = ScriptedTerminal.answeringFirstQuery(
      with: [.bytes([0x72])], refusing: [Array("\u{1B}_tsp;q;".utf8)])
    let log = terminal.log
    let query = Array("\u{1B}_tsp;q;{}\u{1B}\\".utf8)
    var refusals: [TerminalError] = []
    var reads: [Result<TerminalRead, TerminalError>] = []
    for attempt in 0..<2 {
      do throws(TerminalError) {
        try await terminal.write(query)
      } catch {
        refusals.append(error)
      }
      if attempt == 0 {
        reads += await Self.readAll(&terminal, timeout: .zero)
      }
    }
    terminal.noteModes([.bracketedPaste, .kittyKeyboard])
    reads += await Self.readAll(&terminal, timeout: .zero)
    try? terminal.restore()
    try? terminal.restore()
    expectNoDifference(refusals, [.system(.write, code: 5)])
    expectNoDifference(
      reads, [.success(.timedOut), .success(.bytes([0x72])), .success(.timedOut)])
    expectNoDifference(
      log.entries,
      [
        .refused(query), .wrote(query), .modes([.bracketedPaste, .kittyKeyboard]),
        .wrote(Array("\u{1B}[<u\u{1B}[?2004l".utf8)), .restored,
      ])
  }

  @Test func `a restore after the modes were turned off writes no reset`() {
    var terminal = ScriptedTerminal()
    let log = terminal.log
    terminal.noteModes([.bracketedPaste])
    terminal.noteModes([])
    try? terminal.restore()
    expectNoDifference(log.entries, [.modes([.bracketedPaste]), .modes([]), .restored])
  }
}
