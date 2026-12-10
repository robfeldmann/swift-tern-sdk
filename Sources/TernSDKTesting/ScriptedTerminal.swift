import Synchronization
public import TernSDK

/// A terminal a test scripts, which a session reads from and writes to as it would a tty.
///
/// Its input is a list of ``Step``s, which reads take in order. Every write is kept in
/// the ``Log``, which the test holds after the session takes the terminal; a write that
/// begins with one of the refused prefixes is refused once, and a write the terminal
/// takes may queue an answer. The steps and the refused prefixes still to come are
/// ``Pending``, which the test adds to while the session holds the terminal. A terminal
/// dropped unrestored restores itself, as a tty's own end does.
///
/// Time is the terminal's own, a ``ManualClock`` the test holds too, and only a read
/// moves it: a timed read that meets ``Step/quiet`` or the end of the script moves it on
/// by the read's timeout and times out, a step's delay moves it on by that delay (or by
/// the timeout, when that is shorter, and the rest of the delay waits for the next
/// read), and a wake from another task moves it not at all. A session over the terminal
/// reads that time and no other, through ``now``, so every wait runs at once, and the
/// clock still says how long each took.
///
/// A read with no timeout waits through ``Step/quiet``. At the end of the script it waits
/// for a wake when the terminal has a waker, and finds the input ended when it has none,
/// since nothing could end its wait. A task cancelled while it waits for a wake, as a
/// test's time limit cancels one, finds its read woken, and every later read with no
/// timeout returns woken at once, so a wake that never comes fails the test instead of
/// hanging it.
public struct ScriptedTerminal: Terminal, ~Copyable {
  /// One thing the terminal does when the program reads.
  public enum Step: Equatable, Sendable {
    /// The terminal writes these bytes once `after` has passed.
    case bytes([UInt8], after: Duration = .zero)
    /// The input ends; every later read finds it ended.
    case closed
    /// The read fails, which ends the input as ``closed`` does.
    case failure(TerminalError)
    /// The read gives ``TerminalRead/timedOut`` once `after` has passed, before its
    /// timeout, as a tty interrupted by a signal does.
    case interrupted(after: Duration)
    /// The read gives ``TerminalRead/woken`` once `after` has passed, before its
    /// timeout, as a wake from another task does while the read waits.
    case woken(after: Duration)
    /// Nothing comes for as long as one read with a timeout waits.
    case quiet
  }

  /// What the program did to the terminal, in order, shared between the terminal and the
  /// test.
  public final class Log {
    /// One thing the program did.
    public enum Entry: Equatable, Sendable {
      /// The terminal took a write, the resets a restore writes included.
      case wrote([UInt8])
      /// The terminal refused a write.
      case refused([UInt8])
      /// The program noted the input modes it turned on.
      case modes(TerminalModes)
      /// The program restored the terminal.
      case restored
    }

    /// Everything the program did, in order.
    public internal(set) var entries: [Entry] = []

    /// Every byte the terminal took, in order.
    public var written: [UInt8] {
      entries.flatMap { entry -> [UInt8] in
        if case .wrote(let bytes) = entry {
          return bytes
        }
        return []
      }
    }

    init() {}
  }

  /// What the terminal has yet to do, shared between the terminal and the test, which
  /// adds to it while the program holds the terminal.
  public final class Pending {
    /// The steps the next reads take, in order.
    public var steps: [Step]
    /// The prefixes of the writes the terminal refuses, each once.
    public var refusals: [[UInt8]]

    init(steps: [Step], refusals: [[UInt8]]) {
      self.steps = steps
      self.refusals = refusals
    }
  }

  /// What the program did to the terminal.
  public let log = Log()

  /// What the terminal has yet to do.
  public let pending: Pending

  /// The clock the terminal's reads move, and whose time ``now`` tells.
  public let clock: ManualClock

  /// The time of ``clock``, which a session over the terminal keeps its waits by.
  public var now: ManualClock.Instant {
    clock.now
  }

  /// The terminal's size.
  public let size: TerminalSize?

  private let wake: ScriptedWaker?
  private let answer: ([UInt8]) -> [Step]
  private var modes: TerminalModes = []
  private var restored = false

  private var steps: [Step] {
    get { pending.steps }
    nonmutating set { pending.steps = newValue }
  }

  private var refusals: [[UInt8]] {
    get { pending.refusals }
    nonmutating set { pending.refusals = newValue }
  }

  /// The waker that ends this terminal's reads, when it has one.
  public var waker: (any TerminalWaker)? {
    wake
  }

  /// A terminal whose reads take `steps` and move `clock`, which refuses once each write
  /// that begins with one of `refusing`, and which adds what `answer` gives for a write
  /// it takes to the end of its steps. With `wakes` it has a waker.
  public init(
    steps: [Step] = [],
    refusing: [[UInt8]] = [],
    size: TerminalSize? = nil,
    wakes: Bool = false,
    clock: ManualClock = ManualClock(),
    answer: @escaping ([UInt8]) -> [Step] = { _ in [] }
  ) {
    self.pending = Pending(steps: steps, refusals: refusing)
    self.size = size
    self.wake = wakes ? ScriptedWaker() : nil
    self.clock = clock
    self.answer = answer
  }

  /// A terminal that answers the first query the program writes (`ESC _ tsp;q;`) with
  /// `answer`, as Tern answers `hello`, after `steps`.
  public static func answeringFirstQuery(
    with answer: [Step],
    after steps: [Step] = [],
    refusing: [[UInt8]] = [],
    size: TerminalSize? = nil,
    wakes: Bool = false,
    clock: ManualClock = ManualClock()
  ) -> Self {
    let query = Array("\u{1B}_tsp;q;".utf8)
    var answered = false
    return Self(
      steps: steps, refusing: refusing, size: size, wakes: wakes, clock: clock
    ) { bytes in
      guard !answered, contains(bytes, query) else {
        return []
      }
      answered = true
      return answer
    }
  }

  /// Logs the resets of `modes`, if any, and the restore.
  private static func leave(_ modes: TerminalModes, log: Log) {
    if !modes.isEmpty {
      log.entries.append(.wrote(modes.resets))
    }
    log.entries.append(.restored)
  }

  /// Takes `bytes`, or refuses them when they begin with a refused prefix.
  public mutating func write(_ bytes: [UInt8]) async throws(TerminalError) {
    if let index = refusals.firstIndex(where: { bytes.starts(with: $0) }) {
      refusals.remove(at: index)
      log.entries.append(.refused(bytes))
      throw .system(.write, code: 5)
    }
    log.entries.append(.wrote(bytes))
    steps += answer(bytes)
  }

  /// Takes the next step, as the type's summary says.
  public mutating func read(timeout: Duration?) async throws(TerminalError)
    -> TerminalRead
  {
    if let wake, wake.takeWake() {
      return .woken
    }
    while let step = steps.first {
      switch step {
      case .bytes(let bytes, let delay):
        guard waits(delay, within: timeout) else {
          steps[0] = .bytes(bytes, after: delay - (timeout ?? .zero))
          return .timedOut
        }
        steps.removeFirst()
        return .bytes(bytes)
      case .closed:
        return .closed
      case .failure(let error):
        steps = [.closed]
        throw error
      case .interrupted(let delay):
        guard waits(delay, within: timeout) else {
          steps[0] = .interrupted(after: delay - (timeout ?? .zero))
          return .timedOut
        }
        steps.removeFirst()
        return .timedOut
      case .woken(let delay):
        guard waits(delay, within: timeout) else {
          steps[0] = .woken(after: delay - (timeout ?? .zero))
          return .timedOut
        }
        steps.removeFirst()
        return .woken
      case .quiet:
        steps.removeFirst()
        if let timeout {
          clock.advance(by: timeout)
          return .timedOut
        }
      }
    }
    if let timeout {
      clock.advance(by: timeout)
      return .timedOut
    }
    guard let wake else {
      return .closed
    }
    await wake.waitForWake()
    return .woken
  }

  /// Logs the modes, which a restore turns off.
  public mutating func noteModes(_ modes: TerminalModes) {
    self.modes = modes
    log.entries.append(.modes(modes))
  }

  /// Logs the resets of the modes last noted, if any, and the first restore; later ones
  /// do nothing, as the protocol asks.
  public mutating func restore() throws(TerminalError) {
    guard !restored else {
      return
    }
    restored = true
    Self.leave(modes, log: log)
  }

  /// Moves the clock on by `delay` and says so when a read with `timeout` lasts that
  /// long; otherwise moves it on by the whole timeout and says not.
  private func waits(_ delay: Duration, within timeout: Duration?) -> Bool {
    guard let timeout, timeout < delay else {
      clock.advance(by: delay)
      return true
    }
    clock.advance(by: timeout)
    return false
  }

  /// A terminal dropped unrestored restores itself, as a tty's own end does.
  deinit {
    if !restored {
      Self.leave(modes, log: log)
    }
  }
}

/// Whether `bytes` holds `part` anywhere.
private func contains(_ bytes: [UInt8], _ part: [UInt8]) -> Bool {
  guard !part.isEmpty, bytes.count >= part.count else {
    return part.isEmpty
  }
  return (0...(bytes.count - part.count)).contains { start in
    bytes[start..<(start + part.count)].elementsEqual(part)
  }
}

/// A scripted terminal's waker: a wake while no read waits is kept for the next read, a
/// read that finds none waits for one, and its task's cancellation ends that wait as a
/// wake that stays set, ending every later wait at once.
///
/// A client's own terminal gives a cancelled `next` the same empty answer without this:
/// the driver wakes the terminal's waker when its task is cancelled, so the terminal
/// must end a read that waits with ``TerminalRead/woken`` on a wake, and return it at
/// once from the next read when the wake came while none waited, never `closed`.
private final class ScriptedWaker: TerminalWaker {
  /// A wake not yet taken, whether a waiting read's task was cancelled, and the read that
  /// waits for a wake.
  private struct State: ~Copyable {
    var woken = false
    var cancelled = false
    var waiting: CheckedContinuation<Void, Never>?
  }

  private let state = Mutex(State())

  /// Ends the waiting read, or keeps the wake for the next one; once cancelled, every
  /// wait ends at once already, so the wake is not kept for a timed read to find.
  func wake() {
    let waiting = state.withLock { state -> CheckedContinuation<Void, Never>? in
      guard let waiting = state.waiting else {
        if !state.cancelled {
          state.woken = true
        }
        return nil
      }
      state.waiting = nil
      return waiting
    }
    waiting?.resume()
  }

  /// Whether a wake came since the last one taken; takes it.
  func takeWake() -> Bool {
    state.withLock { state in
      defer {
        state.woken = false
      }
      return state.woken
    }
  }

  /// Returns at the next wake or the waiting task's cancellation, and at once for a wake
  /// not yet taken or a cancellation already seen.
  func waitForWake() async {
    await withTaskCancellationHandler {
      await withCheckedContinuation { continuation in
        state.withLock { state in
          if state.woken || state.cancelled {
            state.woken = false
            continuation.resume()
          } else {
            state.waiting = continuation
          }
        }
      }
    } onCancel: {
      let waiting = state.withLock { state -> CheckedContinuation<Void, Never>? in
        state.cancelled = true
        defer {
          state.waiting = nil
        }
        return state.waiting
      }
      waiting?.resume()
    }
  }
}
