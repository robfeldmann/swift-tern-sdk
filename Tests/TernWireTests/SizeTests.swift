import TernComputeBound
import TernGrowth
import TernWire
import Testing

/// Reading, writing, comparing and feeding a stream grow with a body's size, not its
/// square.
@Suite(.timeLimit(.minutes(5)))
struct SizeTests {
  @Test(.computeBound)
  func `a long array reads, writes back and compares in linear time`() async {
    let linear = await GrowthCheck.isLinear(at: 25_000) { size in
      let text = "[" + (0..<size).map(String.init).joined(separator: ",") + "]"
      let bytes = Array(text.utf8)
      return {
        guard let value = try? JSONValue(parsing: bytes) else {
          return false
        }
        return value.encoded() == bytes && value == (try? JSONValue(parsing: bytes))
      }
    }

    #expect(linear.isLinear, "\(linear)")
  }

  @Test(.computeBound)
  func `an object of many keys reads, writes back and compares in linear time`() async {
    let linear = await GrowthCheck.isLinear(at: 25_000) { size in
      let fields = (0..<size).map { #""k\#($0)":\#($0)"# }
      let bytes = Array(("{" + fields.joined(separator: ",") + "}").utf8)
      return {
        guard let value = try? JSONValue(parsing: bytes) else {
          return false
        }
        return (try? JSONValue(parsing: value.encoded())) == value
      }
    }

    #expect(linear.isLinear, "\(linear)")
  }

  @Test(.computeBound)
  func `a node of many children reads and writes back in linear time`() async {
    let linear = await GrowthCheck.isLinear(at: 25_000) { size in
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

    #expect(linear.isLinear, "\(linear)")
  }

  /// Catches a join that copies its body on every chunk when chunks are many and small.
  /// Chunks this small fit in the slack of a large allocation, so they cannot show a
  /// join that reallocates for every large chunk; `GrowthOfBuffersTests` counts that.
  @Test(.computeBound)
  func `a frame cut into many small chunks joins in linear time`() async {
    let linear = await GrowthCheck.isLinear(at: 25_000) { size in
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

    #expect(linear.isLinear, "\(linear)")
  }

  @Test(.computeBound)
  func `a message and other bytes fed one byte at a time read in linear time`() async {
    let linear = await GrowthCheck.isLinear(at: 25_000) { size in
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

    #expect(linear.isLinear, "\(linear)")
  }
}
