import CustomDump
import Foundation
import TernWire
import Testing

/// Every kind of the element vocabulary is in a node some fixture recording adds, or
/// ``leftOut`` names it with the reason: test data for each kind comes from a recording of
/// a real program before the kind is drawn.
@Suite(.timeLimit(.minutes(1)))
struct KindCoverageTests {
  /// The kinds of the element vocabulary no fixture recording holds, each with the reason
  /// it has none. A kind leaves the table when a recording gains it.
  static let leftOut: [Kind: String] = [:]

  /// The kinds of the nodes the fixture recordings' frames add, subtrees included.
  private static func recordedKinds() throws -> Set<Kind> {
    var kinds: Set<Kind> = []
    for name in Recording.fixtureNames {
      let recording = try Recording(contentsOf: try Recording.fixture(name, "jsonl"))
      for message in recording.messages where message.verb == "f" {
        guard
          case .frame(let frame) = try ProgramMessage(
            verb: message.verb, parameters: message.parameters, body: message.body)
        else {
          continue
        }
        for case .add(_, _, _, let node) in frame.operations {
          var pending = [node]
          while let next = pending.popLast() {
            kinds.insert(next.kind)
            pending.append(contentsOf: next.children)
          }
        }
      }
    }
    return kinds
  }

  @Test func `every kind of the vocabulary is in a fixture recording, or left out`()
    throws
  {
    let recorded = try Self.recordedKinds()
    let missing = Kind.reference.filter {
      !recorded.contains($0) && Self.leftOut[$0] == nil
    }

    expectNoDifference(missing.map(\.rawValue), [])
  }

  @Test func `no kind left out is in a fixture recording, or outside the vocabulary`()
    throws
  {
    let recorded = try Self.recordedKinds()
    let stale = Self.leftOut.keys.filter {
      recorded.contains($0) || !Kind.reference.contains($0)
    }

    expectNoDifference(stale.map(\.rawValue).sorted(), [])
  }

  @Test func `the vocabulary names each kind once`() {
    #expect(Set(Kind.reference).count == Kind.reference.count)
  }
}
