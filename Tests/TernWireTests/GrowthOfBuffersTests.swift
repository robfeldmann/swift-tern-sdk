import TernComputeBound
import Testing

@testable import TernWire

/// How the buffers that hold a body grow, counted rather than timed, since a debug build's
/// per-byte work hides a quadratic copy at any size a test can afford.
@Suite(.timeLimit(.minutes(1)))
struct GrowthOfBuffersTests {
  @Test(.computeBound)
  func `a joined body grows geometrically however large its chunks`() {
    let chunk = [UInt8](repeating: UInt8(ascii: "A"), count: 17 * 1_024)
    var body: [UInt8] = []
    var reallocations = 0

    for _ in 0..<1_000 {
      let capacity = body.capacity
      body.append(copying: chunk.span)
      if body.capacity != capacity {
        reallocations += 1
      }
    }

    #expect(body.count == chunk.count * 1_000)
    #expect(reallocations < 30)
  }

  @Test
  func `an encoded message reserves room for all of its framing`() {
    let message = TerminalMessage.event(.ack(AckEvent(surface: "s1", sequence: 1)))

    let framing =
      message.encoded().count - message.encodedBody().count - message.verb.utf8.count

    #expect(framing == TerminalMessage.framingCount)
  }
}
