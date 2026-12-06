import Foundation
import Synchronization
import TernWire
import Testing

/// Reading, writing, comparing and feeding a stream grow with a body's size, not its
/// square.
@Suite(.timeLimit(.minutes(1)))
struct SizeTests {
  /// Resumes a continuation once, with whichever result comes first.
  private final class First: Sendable {
    private let continuation: Mutex<CheckedContinuation<Bool, Never>?>

    init(_ continuation: CheckedContinuation<Bool, Never>) {
      self.continuation = Mutex(continuation)
    }

    func resume(_ result: Bool) {
      continuation.withLock { $0.take() }?.resume(returning: result)
    }
  }

  /// The size of a body at the small end, in elements; the large end is `growth` times it.
  private static let count = 25_000
  private static let growth = 8

  /// How much longer than the small size the large one may take: three times what a
  /// linear reader takes (`growth` times as long), and well under what a quadratic one
  /// does (`growth` squared, or more). A reader of arrays and objects already takes about
  /// `growth + 2` times as long, and a wall clock beside other tests adds to that, so the
  /// margin is wide. It catches a rescan, or a copy as large as the work beside it; a
  /// copy that is small beside a debug build's per-byte work belongs to a count, as in
  /// `GrowthOfBuffersTests`.
  private static let allowedRatio = Double(3 * growth)

  /// How long `work` runs, in the calling thread's processor time where the platform
  /// gives it without a pointer (Apple's), which other threads' use of the machine does
  /// not stretch as it does the wall clock; elsewhere in wall time.
  private static func measure(_ work: () -> Void) -> Duration {
    #if canImport(Darwin)
      let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
      work()
      return .nanoseconds(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start)
    #else
      return ContinuousClock().measure(work)
    #endif
  }

  /// Whether `work` reads a body of `growth * count` in at most `allowedRatio` times what
  /// it takes at `count`, and gives the right answer at both.
  ///
  /// A wall limit decides nothing on a machine of unknown speed, so this times one run
  /// against the other: the same work at two sizes. A slow or busy machine slows both,
  /// and the ratio stays. The sizes run alternately, up to three times each, and the
  /// quickest run of each counts, which drops a run a busy core held back, and the test
  /// ends once those fit the ratio. `make` builds the input for a size before the
  /// clock starts, and gives the work to time.
  ///
  /// The work runs on a thread of its own, and the test gives up on it after
  /// `hangLimit`, so a reader that is quadratic by far fails the test instead of hanging
  /// it. That limit only bounds a hang: it is no measure of speed.
  private static func growsLinearly(
    hangLimit: Duration = .seconds(45),
    _ make: (_ size: Int) -> @Sendable () -> Bool
  ) async -> Bool {
    let small = make(count)
    let large = make(Self.growth * count)
    return await withCheckedContinuation { continuation in
      let first = First(continuation)
      Thread {
        // The first run of a body is slower than the rest; the rounds time the rest.
        guard small() else {
          first.resume(false)
          return
        }
        var quickest = (small: Duration.seconds(1_000), large: Duration.seconds(1_000))
        for _ in 0..<3 {
          var isRight = false
          let smallTime = Self.measure { isRight = small() }
          let largeTime = Self.measure { isRight = isRight && large() }
          guard isRight else {
            first.resume(false)
            return
          }
          quickest = (min(quickest.small, smallTime), min(quickest.large, largeTime))
          if quickest.large <= quickest.small * Self.allowedRatio {
            first.resume(true)
            return
          }
        }
        first.resume(false)
      }.start()
      Task {
        try? await Task.sleep(for: hangLimit)
        first.resume(false)
      }
    }
  }

  @Test
  func `a long array reads, writes back and compares in linear time`() async {
    let linear = await Self.growsLinearly { size in
      let text = "[" + (0..<size).map(String.init).joined(separator: ",") + "]"
      let bytes = Array(text.utf8)
      return {
        guard let value = try? JSONValue(parsing: bytes) else {
          return false
        }
        return value.encoded() == bytes && value == (try? JSONValue(parsing: bytes))
      }
    }

    #expect(linear)
  }

  @Test
  func `an object of many keys reads, writes back and compares in linear time`() async {
    let linear = await Self.growsLinearly { size in
      let fields = (0..<size).map { #""k\#($0)":\#($0)"# }
      let bytes = Array(("{" + fields.joined(separator: ",") + "}").utf8)
      return {
        guard let value = try? JSONValue(parsing: bytes) else {
          return false
        }
        return (try? JSONValue(parsing: value.encoded())) == value
      }
    }

    #expect(linear)
  }

  @Test
  func `a node of many children reads and writes back in linear time`() async {
    let linear = await Self.growsLinearly { size in
      let children = (0..<size).map {
        JSONValue.object(["id": .string("c\($0)"), "k": "text"])
      }
      let json = JSONValue.object(["id": "main", "k": "col", "c": .array(children)])
      return {
        guard let node = try? Node(json: json) else {
          return false
        }
        return node.children.count == size && node.json == json
      }
    }

    #expect(linear)
  }

  /// Catches a join that copies its body on every chunk when chunks are many and small.
  /// Chunks this small fit in the slack of a large allocation, so they cannot show a
  /// join that reallocates for every large chunk; `GrowthOfBuffersTests` counts that.
  @Test
  func `a frame cut into many small chunks joins in linear time`() async {
    let linear = await Self.growsLinearly { size in
      // Spaces keep each cut's look for a parameter-shaped segment short.
      let text = String(repeating: "abc ", count: 5 * size)
      let body = Array(
        #"{"sf":"s1","s":1,"ops":[["text","a","append","\#(text)"]]}"#.utf8)
      let bytes = Stream.chunked("f", body, limit: 10)
      return {
        var decoder = ProgramStreamDecoder()
        let items = decoder.feed(bytes)
        guard items.count == 1, case .message(.frame(let frame)) = items.first,
          case .text(_, _, let joined) = frame.operations.first
        else {
          return false
        }
        return joined == text
      }
    }

    #expect(linear)
  }

  @Test
  func `a message and other bytes fed one byte at a time read in linear time`() async {
    let linear = await Self.growsLinearly { size in
      let text = String(repeating: "y", count: size)
      let message = Stream.message(
        #"f;{"sf":"s1","s":1,"ops":[["text","a","append","\#(text)"]]}"#)
      let other = Array(
        String(repeating: "\u{1B}[31mred\u{1B}[0m plain ", count: size / 2).utf8)
      let bytes = other + message + other
      return {
        var decoder = ProgramStreamDecoder()
        var messages = 0
        var otherCount = 0
        for index in bytes.indices {
          for item in decoder.feed(bytes.span.extracting(index..<index + 1)) {
            switch item {
            case .bytes(let bytes):
              otherCount += bytes.count
            case .failure:
              return false
            case .message:
              messages += 1
            }
          }
        }
        return messages == 1 && otherCount == other.count * 2
      }
    }

    #expect(linear)
  }
}
