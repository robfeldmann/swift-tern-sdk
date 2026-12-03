import CustomDump
import Foundation
import TernWire
import Testing

/// In the recordings of programs on the Tern SDK (the elements program's and the examples'),
/// every prop that names a node by id names one the recording has added by then: a
/// `list`'s `selected` and an `overlay`'s `anchor.node`, which the program writes by hand,
/// so a renamed screen or key cannot leave them naming nothing, which a terminal draws as
/// no selection and a hidden overlay.
@Suite(.timeLimit(.minutes(1)))
struct NodeReferenceTests {
  /// The node ids a node's props name: a list's selected item, an overlay's anchor node.
  private static func references(_ kind: Kind, _ props: [String: JSONValue]) -> [String] {
    var ids: [String] = []
    if kind == "list", case .string(let id)? = props["selected"] {
      ids.append(id)
    }
    if kind == "overlay", case .object(let anchor)? = props["anchor"],
      case .string(let id)? = anchor["node"]
    {
      ids.append(id)
    }
    return ids
  }

  @Test(arguments: Recording.fixtureNames.filter { $0.hasPrefix("tern-sdk-") })
  func `every node id a list or an overlay names is a node the recording added`(
    name: String
  ) throws {
    let recording = try Recording(contentsOf: try Recording.fixture(name, "jsonl"))
    var kinds: [String: Kind] = [:]
    var dangling: [String] = []
    for message in recording.messages where message.verb == "f" {
      guard
        case .frame(let frame) = try ProgramMessage(
          verb: message.verb, parameters: message.parameters, body: message.body)
      else {
        continue
      }
      var named: [(id: String, by: String)] = []
      for operation in frame.operations {
        switch operation {
        case .add(_, _, _, let node):
          var pending = [node]
          while let next = pending.popLast() {
            kinds[next.id] = next.kind
            named += Self.references(next.kind, next.props).map { ($0, next.id) }
            pending.append(contentsOf: next.children)
          }
        case .set(let id, let props):
          if let kind = kinds[id] {
            named += Self.references(kind, props).map { ($0, id) }
          }
        default:
          break
        }
      }
      // A frame's references are checked once the whole frame applied.
      dangling += named.filter { kinds[$0.id] == nil }.map {
        "message \(message.number): \($0.by) names \($0.id)"
      }
    }

    #expect(!kinds.isEmpty, "\(name) adds no node")
    expectNoDifference(dangling, [])
  }
}
