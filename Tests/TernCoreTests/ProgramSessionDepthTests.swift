import Foundation
import TernCore
import TernScripts
import TernWire
import Testing

/// What a session does with a view nested past a surface's limit, ``TSPProtocol/depthLimit``
/// levels: it refuses the view as the reconciler does, and changes nothing.
struct ProgramSessionDepthTests {
  /// A session whose `hello` reply granted `credits`.
  private static func answered(credits: Int) -> ProgramSession {
    var session = ProgramSession(
      ProgramSession.Configuration(
        hello: HelloQuery(versions: [1], app: "test"), probe: .withDeviceAttributes,
        start: .afterReply(timeout: ProgramSession.helloTimeout)))
    _ = session.start()
    let body =
      #"{"r":"hello","v":1,"term":"tern","ver":"0.4.3","kinds":["col","text"],"#
      + #""features":["flow","styles"],"apc":65536,"credits":\#(credits),"cols":100,"#
      + #""dark":false,"reduceMotion":false}"#
    _ = session.read(Array("\u{1B}_tsp;r;\(body)\u{1B}\\".utf8))
    return session
  }

  /// A view whose `main` is a `col` holding one `text` node.
  private static func shallow(_ text: String) -> SurfaceRegions {
    SurfaceRegions(
      main: Node(
        id: "", kind: "col", props: [:],
        children: [
          Node(id: "", kind: "text", props: ["text": .string(text)], children: [])
        ]))
  }

  /// The sequence numbers and the operation names of the frames `response` writes.
  private static func frames(_ response: ProgramSessionResponse) -> [(Int, [String])] {
    SessionScripts.sent(response.writes).compactMap { entry in
      guard case .message("f", _, let body) = entry, case .object(let fields) = body,
        case .integer(let sequence)? = fields["s"], case .array(let ops)? = fields["ops"]
      else {
        return nil
      }
      return (
        sequence,
        ops.compactMap { op in
          if case .array(let parts) = op, case .string(let name)? = parts.first {
            name
          } else {
            nil
          }
        }
      )
    }
  }

  @Test
  func `a view nested past the limit is refused and the next one is the first frame`()
    throws
  {
    var session = Self.answered(credits: 2)
    let (surface, _) = try session.openSurface(.init(mode: .flow))
    let deeper = SurfaceRegions(
      layer: DeepViews.chain(levels: TSPProtocol.depthLimit))

    do {
      _ = try session.render(deeper, on: surface)
      Issue.record("a view nested past the limit was rendered")
    } catch {
      #expect(
        error
          == .view(
            .tooDeep(
              limit: TSPProtocol.depthLimit,
              parent: DeepViews.id("layer", level: TSPProtocol.depthLimit), key: "0")))
    }
    let notBlocked = !session.isBlocked(surface)
    #expect(notBlocked)

    let next = try session.render(Self.shallow("ok"), on: surface)
    let frames = Self.frames(next)
    #expect(frames.map(\.0) == [1], "the sequence the refused view did not spend")
    #expect(
      frames.first?.1 == ["add"], "the whole view, as if the refused one never came")
  }

  // An exit test starts a process of its own, which iOS does not allow.
  #if !os(iOS)
    @Test
    func `a view nested 100,000 deep is refused by a session on a stack of 512 KiB`()
      async
    {
      await #expect(processExitsWith: .success) {
        let passed = await DeepViews.onThread(stackKiB: 512) {
          var session = Self.answered(credits: 2)
          guard let (surface, _) = try? session.openSurface(.init(mode: .flow)) else {
            return false
          }
          var view = SurfaceRegions(dock: DeepViews.chain(levels: 100_000))
          var refused = false
          do throws(ProgramSessionError) {
            _ = try session.render(view, on: surface)
          } catch {
            refused =
              error
              == .view(
                .tooDeep(
                  limit: TSPProtocol.depthLimit,
                  parent: DeepViews.id("dock", level: TSPProtocol.depthLimit), key: "0"))
          }
          DeepViews.dismantle(&view)
          guard let next = try? session.render(Self.shallow("ok"), on: surface) else {
            return false
          }
          return refused && Self.frames(next).map(\.0) == [1]
        }
        if !passed {
          exit(EXIT_FAILURE)
        }
      }
    }
  #endif
}
