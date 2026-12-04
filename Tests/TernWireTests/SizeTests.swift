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

  private static let count = 200_000

  /// Whether `work` finishes, and holds, within ten seconds: room for a slow machine, and
  /// still far short of what a quadratic reader takes at these sizes. Work that runs past
  /// the deadline is left on its thread, so a slow reader fails the test instead of
  /// hanging it.
  private static func finishesInTime(_ work: @escaping @Sendable () -> Bool) async -> Bool
  {
    await withCheckedContinuation { continuation in
      let first = First(continuation)
      Thread { first.resume(work()) }.start()
      Task {
        try? await Task.sleep(for: .seconds(10))
        first.resume(false)
      }
    }
  }

  @Test
  func `a long array reads, writes back and compares in linear time`() async {
    let text = "[" + (0..<Self.count).map(String.init).joined(separator: ",") + "]"
    let bytes = Array(text.utf8)

    let finished = await Self.finishesInTime {
      guard let value = try? JSONValue(parsing: bytes) else {
        return false
      }
      return value.encoded() == bytes && value == (try? JSONValue(parsing: bytes))
    }

    #expect(finished)
  }

  @Test
  func `an object of many keys reads, writes back and compares in linear time`() async {
    let fields = (0..<Self.count).map { #""k\#($0)":\#($0)"# }
    let bytes = Array(("{" + fields.joined(separator: ",") + "}").utf8)

    let finished = await Self.finishesInTime {
      guard let value = try? JSONValue(parsing: bytes) else {
        return false
      }
      return (try? JSONValue(parsing: value.encoded())) == value
    }

    #expect(finished)
  }

  @Test
  func `a node of many children reads and writes back in linear time`() async {
    let children = (0..<Self.count).map {
      JSONValue.object(["id": .string("c\($0)"), "k": "text"])
    }
    let json = JSONValue.object(["id": "main", "k": "col", "c": .array(children)])

    let finished = await Self.finishesInTime {
      guard let node = try? Node(json: json) else {
        return false
      }
      return node.children.count == Self.count && node.json == json
    }

    #expect(finished)
  }

  /// Catches a join that copies its body on every chunk when chunks are many and small.
  /// Chunks this small fit in the slack of a large allocation, so they cannot show a
  /// join that reallocates for every large chunk; `GrowthOfBuffersTests` counts that.
  @Test
  func `a frame cut into many small chunks joins in linear time`() async {
    // Spaces keep each cut's look for a parameter-shaped segment short.
    let text = String(repeating: "abc ", count: 1_000_000)
    let body = Array(#"{"sf":"s1","s":1,"ops":[["text","a","append","\#(text)"]]}"#.utf8)
    let bytes = Stream.chunked("f", body, limit: 10)

    let finished = await Self.finishesInTime {
      var decoder = ProgramStreamDecoder()
      let items = decoder.feed(bytes)
      guard items.count == 1, case .message(.frame(let frame)) = items.first,
        case .text(_, _, let joined) = frame.operations.first
      else {
        return false
      }
      return joined == text
    }

    #expect(finished)
  }

  @Test
  func `a message and other bytes fed one byte at a time read in linear time`() async {
    let text = String(repeating: "y", count: 250_000)
    let message = Stream.message(
      #"f;{"sf":"s1","s":1,"ops":[["text","a","append","\#(text)"]]}"#)
    let other = Array(
      String(repeating: "\u{1B}[31mred\u{1B}[0m plain ", count: 100_000).utf8)
    let bytes = other + message + other

    let finished = await Self.finishesInTime {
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

    #expect(finished)
  }
}
