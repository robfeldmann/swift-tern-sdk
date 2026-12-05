import TernCore
import TernWire

/// Traps with `message` unless `condition` holds, so a build run on a WebAssembly
/// runtime fails where a result is wrong.
func expect(_ condition: Bool, _ message: StaticString) {
  if !condition {
    fatalError(message)
  }
}

// JSON is read and written back as it came.
let json = Array(#"{"a":[1,2],"b":"x"}"#.utf8)
expect((try? JSONValue(parsing: json))?.encoded() == json, "JSON did not round trip")

// A message is read by its verb, and what it writes reads as the same message.
let open = try? ProgramMessage(
  verb: "o", parameters: [], body: Array(#"{"id":"s1","mode":"flow"}"#.utf8))
expect(open != nil, "an `o` message was not read")
if let open {
  expect(
    (try? ProgramMessage(verb: "o", parameters: [], body: open.encodedBody())) == open,
    "an `o` message did not round trip")
}

// A small view is reconciled into the operations that draw it, and again into none.
let view = SurfaceRegions(
  main: Node(
    id: "", kind: .col,
    children: [Node(id: "", kind: .text, props: ["key": "t", "text": "count: 0"])]))
var reconciler = Reconciler(surface: "s1")
expect(
  (try? reconciler.reconcile(view))?.isEmpty == false, "a view drew no operations")
expect(
  reconciler.document.regions.main?.children.first?.id == "main.t",
  "a child was not given its id")
expect((try? reconciler.reconcile(view))?.isEmpty == true, "a view drew twice")

// A session starts, takes the terminal's `hello` reply, opens a surface and renders.
var session = ProgramSession(
  .init(hello: HelloQuery(versions: [1], app: "embedded-client")))
expect(!session.start().bytes.isEmpty, "the session sent no `hello` query")
let reply = Array(
  (#"{"r":"hello","v":1,"term":"tern","kinds":["col","text"],"credits":2}"#).utf8)
_ = session.read(
  Array("\u{1B}_tsp;r;".utf8) + reply + Array("\u{1B}\\".utf8))
expect(session.phase == .answered, "the session did not read the `hello` reply")
if let (surface, _) = try? session.openSurface(.init(mode: .flow)) {
  expect(
    (try? session.render(view, on: surface))?.bytes.isEmpty == false,
    "a render sent no frame")
} else {
  fatalError("a surface did not open")
}
