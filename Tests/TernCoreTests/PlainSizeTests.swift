import TernComputeBound
import TernGrowth
import Testing

@testable import TernCore

/// `plain` strips a string in time that grows with its length, not its square, however
/// many sequences it opens and never ends.
@Suite(.timeLimit(.minutes(5)))
struct PlainSizeTests {
  /// The size of a string at the small end, in repeats; the large end is eight times it.
  private static let count = 100_000

  /// Whether stripping `text(size)` takes time that grows with `size`, not its square,
  /// and writes what `expected` says at both sizes.
  private static func stripsLinearly(
    text: @escaping @Sendable (_ size: Int) -> String,
    expected: @escaping @Sendable (_ size: Int) -> String
  ) async -> GrowthCheck.Outcome {
    await GrowthCheck.isLinear(at: count, hangLimit: .seconds(30)) { size in
      let input = text(size)
      let output = Array(expected(size).unicodeScalars)
      return { Array(PlainText.strip(input).unicodeScalars) == output }
    }
  }

  @Test(.computeBound)
  func `an 8-bit OSC introducer repeated, with nothing to end it, strips in linear time`()
    async
  {
    let linear = await Self.stripsLinearly(
      text: { String(repeating: "\u{9D}", count: $0) }, expected: { _ in "" })

    #expect(linear.isLinear, "\(linear)")
  }

  @Test(.computeBound)
  func
    `a DCS introducer and a letter repeated, with nothing to end them, strip in linear time`()
    async
  {
    let linear = await Self.stripsLinearly(
      text: { String(repeating: "\u{90}x", count: $0) },
      expected: { String(repeating: "x", count: $0) })

    #expect(linear.isLinear, "\(linear)")
  }

  @Test(.computeBound)
  func
    `an APC introducer repeated and an ESC with no backslash after it strip in linear time`()
    async
  {
    let linear = await Self.stripsLinearly(
      text: { String(repeating: "\u{9F}", count: $0) + "\u{1B}!" },
      expected: { _ in "!" })

    #expect(linear.isLinear, "\(linear)")
  }
}
