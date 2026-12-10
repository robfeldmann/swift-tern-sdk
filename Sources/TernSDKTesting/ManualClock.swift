import Synchronization

/// A clock that moves only when a test or a ``ScriptedTerminal`` moves it, so that a wait
/// of any length runs at once and a test still sees how long it was. Copies share one
/// time.
public struct ManualClock: Clock {
  /// An instant of a manual clock: how far the clock has moved since it was made.
  public struct Instant: InstantProtocol {
    /// How far the clock had moved at this instant.
    public var offset: Duration

    /// The instant `offset` after the clock was made.
    public init(offset: Duration) {
      self.offset = offset
    }

    /// Whether `lhs` comes before `rhs`.
    public static func < (lhs: Self, rhs: Self) -> Bool {
      lhs.offset < rhs.offset
    }

    /// The instant `duration` after this one.
    public func advanced(by duration: Duration) -> Self {
      Self(offset: offset + duration)
    }

    /// How long from this instant to `other`, negative when `other` is earlier.
    public func duration(to other: Self) -> Duration {
      other.offset - offset
    }
  }

  /// The time every copy of the clock reads.
  private final class Storage: Sendable {
    let now = Mutex(Instant(offset: .zero))
  }

  private let storage = Storage()

  /// The clock's time now.
  public var now: Instant {
    storage.now.withLock { $0 }
  }

  /// The smallest step the clock takes: any.
  public var minimumResolution: Duration {
    .zero
  }

  /// A clock at its start, which moves only when it is told to.
  public init() {}

  /// Moves the clock to `deadline`, if that is later, and returns at once.
  public func sleep(until deadline: Instant, tolerance: Duration?) async throws {
    advance(to: deadline)
  }

  /// Moves the clock on by `duration`.
  public func advance(by duration: Duration) {
    storage.now.withLock { now in
      now = now.advanced(by: duration)
    }
  }

  /// Moves the clock to `instant`, if that is later.
  public func advance(to instant: Instant) {
    storage.now.withLock { now in
      now = max(now, instant)
    }
  }
}
