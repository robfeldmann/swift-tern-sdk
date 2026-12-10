import Foundation
import Synchronization
import TernGrowth
import Testing

/// `GrowthCheck` gives up on work that does not end, and says what it measured.
@Suite(.timeLimit(.minutes(1)))
struct GrowthCheckTests {
  private final class Flag: Sendable {
    let value = Atomic<Bool>(false)
  }

  @Test
  func `work that never ends is given up on, and the outcome says how long it ran`()
    async
  {
    let stop = Flag()
    let outcome = await GrowthCheck.isLinear(at: 1, hangLimit: .seconds(1)) { _ in
      { [stop] in
        while !stop.value.load(ordering: .relaxed) {}
        return true
      }
    }
    stop.value.store(true, ordering: .relaxed)

    #expect(!outcome.isLinear)
    #expect(outcome.description.contains("first small: not ended after"))
  }

  @Test
  func
    `work that blocks without using the processor is given up on at the wall backstop`()
    async
  {
    let stop = Flag()
    let outcome = await GrowthCheck.isLinear(at: 1, hangLimit: .milliseconds(200)) { _ in
      { [stop] in
        while !stop.value.load(ordering: .relaxed) {
          Thread.sleep(forTimeInterval: 0.01)
        }
        return true
      }
    }
    stop.value.store(true, ordering: .relaxed)

    #expect(!outcome.isLinear)
    #if canImport(Darwin)
      #expect(outcome.description.contains("wall backstop"), "\(outcome)")
    #else
      // Where the processor time of the thread cannot be read, the limit stretches
      // by what the runs show, which is nothing before the first ends.
      #expect(
        outcome.description.contains("over the hang limit of 0.200 s"), "\(outcome)")
    #endif
  }

  #if canImport(Darwin)
    @Test
    func `work that spins is given up on at its processor time, not the wall backstop`()
      async
    {
      let stop = Flag()
      let outcome = await GrowthCheck.isLinear(
        at: 1, hangLimit: .milliseconds(500), stretchLimit: 10_000
      ) { _ in
        { [stop] in
          while !stop.value.load(ordering: .relaxed) {}
          return true
        }
      }
      stop.value.store(true, ordering: .relaxed)

      #expect(!outcome.isLinear)
      #expect(
        outcome.description.contains("of processor time without ending"), "\(outcome)")
    }
  #endif

  @Test
  func `work that is linear is accepted`() async {
    let outcome = await GrowthCheck.isLinear(at: 10_000) { size in
      {
        var sum = 0
        for index in 0..<size { sum &+= index }
        return sum != 0
      }
    }

    #expect(outcome.isLinear, "\(outcome)")
  }

  @Test
  func `work that is quadratic is refused, and the outcome says the ratio`() async {
    let outcome = await GrowthCheck.isLinear(at: 300) { size in
      {
        var sum = 0
        for outer in 0..<size { for inner in 0..<size { sum &+= outer ^ inner } }
        return sum != 0
      }
    }

    #expect(!outcome.isLinear)
    #expect(outcome.description.contains("a ratio of"), "\(outcome)")
  }
}
