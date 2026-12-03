import TernWire
import Testing

/// What Stencil's Python SDK tests of its wire module pin about writing a message, held
/// to the same shapes here.
@Suite
struct WireEncodingPortTests {
  @Test
  func `absent fields are omitted and null is kept where it means something`() throws {
    let open = ProgramMessage.open(Open(id: "s1"))
    let stylesheet = Stylesheet(surface: "s1", name: "main", css: nil)
    let add = FrameOperation.add(
      id: "a", parent: "main", before: nil, node: Node(id: "a", kind: "rule"))
    let frame = ProgramMessage.frame(Frame(surface: "s1", sequence: 1, operations: [add]))
    let close = ProgramMessage.close(Close(id: "s1", keep: false))

    #expect(try JSONValue(parsing: open.encodedBody()) == ["id": "s1"])
    #expect(stylesheet.json == ["sf": "s1", "name": "main"])
    #expect(FrameOperation.focus(id: nil).json == ["focus", nil])
    #expect(
      EncodedMessages.text(frame.encodedBody())
        == #"{"ops":[["add","a","main",null,{"id":"a","k":"rule"}]],"s":1,"sf":"s1"}"#)
    #expect(EncodedMessages.text(close.encodedBody()) == #"{"id":"s1","keep":false}"#)
  }

  @Test
  func `JSON is written compact, in UTF-8, with control characters escaped`() {
    let json: JSONValue = ["t": "é\u{1B}\n"]

    #expect(EncodedMessages.text(json.encoded()) == #"{"t":"é\u001b\n"}"#)
  }

  @Test
  func `every operation of a frame is an array that its name leads`() {
    let operations: [FrameOperation] = [
      .set(id: "a", props: ["x": nil]), .text(id: "a", mode: .append, text: "b"),
      .splice(id: "a", at: 1, delete: 2, text: "c"),
      .move(id: "a", parent: "p", before: nil),
      .delete(id: "a"), .settle(id: "a"), .reveal(id: "a", position: .nearest),
      .scroll(id: "a", by: .pageDown), .suspend, .resume,
    ]

    let names = operations.map { operation -> JSONValue? in
      guard case .array(let elements) = operation.json else {
        return nil
      }
      return elements.first
    }

    #expect(
      names
        == [
          "set", "text", "splice", "move", "del", "settle", "reveal", "scroll", "suspend",
          "resume",
        ]
        .map { JSONValue.string($0) })
    #expect(operations[6].json == ["reveal", "a", "nearest"])
  }

  @Test
  func `a frame over the negotiated limit is chunked at it`() throws {
    let text = String(repeating: "x", count: 500)
    let message = ProgramMessage.frame(
      Frame(
        surface: "s1", sequence: 1,
        operations: [
          .add(
            id: "a", parent: "main", before: nil,
            node: Node(id: "a", kind: "text", props: ["text": .string(text)]))
        ]))
    var encoder = ProgramMessageEncoder(limit: 64)

    let strings = EncodedMessages.strings(try encoder.chunker(for: message))
    let bytes = EncodedMessages.joined(strings)

    #expect(strings.count > 1)
    #expect(EncodedMessages.text(strings[0]).contains(";c=1;m=1;"))
    // A header is at most 40 bytes beside its piece.
    #expect(strings.allSatisfy { $0.count <= 64 + 40 })
    #expect(Stream.decode(bytes, in: .whole) == [.message(message)])
  }
}
