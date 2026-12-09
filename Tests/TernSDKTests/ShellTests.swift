import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// The `shell` kind, which is omp's and the SDKs' and not a page of the reference: the
/// node with every prop set, a prop left out, the node omp 19.4.1 sends for a `bash`
/// call, and the one event its controls send.
struct ShellTests {
  /// What the page sends.
  enum ShellAction: Equatable {
    case control(String?)
  }

  /// A presentation of sample text: one row of one command, as a producer's analysis
  /// of `ls` would make it.
  static let presentation: JSONValue = [
    "preferences": [
      "view": "pseudo", "split": false, "playing": false, "speed": 1,
      "expandedNodes": [],
    ],
    "rows": [
      [
        "id": "row-0", "depth": 0, "range": [0, 2], "state": "ok",
        "segments": [["text": "ls", "style": "cmd", "range": [0, 2]]], "effects": [],
      ]
    ],
    "original": [], "watches": [], "output": "a\nb\n", "running": false,
    "timeline": ["length": 1, "cursor": 1, "elapsedNs": 5, "durationNs": 5],
  ]

  // swiftlint:disable no_print
  /// The `shell` node omp 19.4.1 sends for a `bash` call whose command is still being
  /// written out (`omp-19.4.1-bash-running`, its first `shell` node): the command is
  /// sample text of the recording's script, and ids and timings are the script's.
  private static let sent = #"""
    {"id":"main/2/run/input","k":"shell","p":{"role":"omp.tool.bash.command",
    "presentation":{"preferences":{"view":"pseudo","layers":
    {"color":true,"inline":true,"idioms":true,"effects":true,
    "unwrap":true},"split":false,"playing":false,"speed":1,"expandedNodes":
    []},"rows":[{"id":"row-4294967295:1:2-0","depth":0,"node":
    "4294967295:1:2","range":[0,73],"active":false,"role":"head",
    "segments":[{"text":"for ","style":"kw","node":"4294967295:1:2",
    "range":[0,73]},{"text":"f","style":"var def","node":"4294967295:1:2",
    "range":[4,5]},{"text":" in ","style":"kw","node":"4294967295:1:2",
    "range":[0,73]},{"text":"[","style":"op","node":"4294967295:1:2",
    "range":[0,73]},{"text":"\"a\"","style":"str","node":"4294967295:1:3",
    "range":[9,10]},{"text":", ","style":"op","node":"4294967295:1:2",
    "range":[0,73]},{"text":"\"b\"","style":"str","node":"4294967295:1:4",
    "range":[11,12]},{"text":"]","style":"op","node":"4294967295:1:2",
    "range":[0,73]},{"text":":","style":"op","node":"4294967295:1:2",
    "range":[0,73]}],"effects":[],
    "detail":"for f in a b; do echo \"step $f\"; sleep 0.3; echo \"$f ok\"; sleep 0.3; done"}
    ,{"id":"row-4294967295:1:7-1","depth":1,"node":"4294967295:1:7",
    "range":[17,31],"active":false,"role":"stmt","segments":
    [{"text":"print(","style":"fn","node":"4294967295:1:7","range":
    [17,31]},{"text":"f\"step {f}\"","style":"str","node":"4294967295:1:9",
    "range":[22,31]},{"text":")","style":"op","node":"4294967295:1:7",
    "range":[17,31]}],"effects":[],"detail":"echo \"step $f\""}
    ,{"id":"row-4294967295:1:12-2","depth":1,"node":"4294967295:1:12",
    "range":[33,42],"active":false,"role":"stmt","segments":
    [{"text":"sleep","style":"cmd","node":"4294967295:1:13",
    "range":[33,38]},{"text":" ","node":"4294967295:1:12","range":
    [33,42]},{"text":"0.3","style":"arg","node":"4294967295:1:14",
    "range":[39,42]}],"effects":[],"detail":"sleep 0.3"},{"id":
    "row-4294967295:1:17-3","depth":1,"node":"4294967295:1:17",
    "range":[44,56],"active":false,"role":"stmt","segments":
    [{"text":"print(","style":"fn","node":"4294967295:1:17",
    "range":[44,56]},{"text":"f\"{f} ok\"","style":"str","node":
    "4294967295:1:19","range":[49,56]},{"text":")","style":"op",
    "node":"4294967295:1:17","range":[44,56]}],"effects":[],
    "detail":"echo \"$f ok\""},{"id":"row-4294967295:1:22-4",
    "depth":1,"node":"4294967295:1:22","range":[58,67],"active":
    false,"role":"stmt","segments":[{"text":"sleep","style":
    "cmd","node":"4294967295:1:23","range":[58,63]},{"text":
    " ","node":"4294967295:1:22","range":[58,67]},{"text":"0.3",
    "style":"arg","node":"4294967295:1:24","range":[64,67]}]
    ,"effects":[],"detail":"sleep 0.3"},{"id":"row-4294967295:1:26-5",
    "depth":1,"node":"4294967295:1:26","range":[77,86],"active":
    false,"role":"stmt","segments":[{"text":"&& ","style":"op",
    "node":"4294967295:1:25","range":[77,86]},{"text":"sleep",
    "style":"cmd","node":"4294967295:1:27","range":[77,82]},
    {"text":" ","node":"4294967295:1:26","range":[77,86]},{"text":
    "0.3","style":"arg","node":"4294967295:1:28","range":[83,
    86]}],"effects":[],"detail":"sleep 0.3"},{"id":"row-4294967295:1:30-6",
    "depth":1,"node":"4294967295:1:30","range":[90,99],"active":
    false,"role":"stmt","segments":[{"text":"&& ","style":"op",
    "node":"4294967295:1:29","range":[90,99]},{"text":"print(",
    "style":"fn","node":"4294967295:1:30","range":[90,99]},{
    "text":"\"done\"","style":"str","node":"4294967295:1:32",
    "range":[95,99]},{"text":")","style":"op","node":"4294967295:1:30",
    "range":[90,99]}],"effects":[],"detail":"echo done"}],"original":
    [],"output":"","running":false,"executing":true,"watches":
    [],"timeline":{"length":0,"cursor":0,"elapsedNs":0,"durationNs":
    0}},"lang":"bash","replayEpoch":0,"liveOrigin":false,"stream":
    true,"preview":{"lines":6},"steps":true,"focus":[]}}
    """#
  // swiftlint:enable no_print

  /// The page: a shell that answers the controls and a sibling that has no handlers.
  static func rendering() -> Rendering<ShellAction> {
    Page(
      main: Col {
        Shell(presentation)
          .onAction("shell-viz") { event in
            if case .string(let control)? = event.value {
              .control(control)
            } else {
              .control(nil)
            }
          }
          .id("shell")
        Shell(presentation).id("other")
      }
    )
    .render()
  }

  /// `event` on the node `node`.
  static func event(on node: String, _ event: Event) -> RoutedEvent {
    RoutedEvent(surface: nil, node: node, event: event)
  }

  @Test func `a shell lowers to the node with every prop set`() {
    let page = Page<Never>(
      main: Shell(Self.presentation)
        .inspector().replayEpoch(3).liveOrigin()
        .cwd("/work/app").language("zsh").preview(lines: 6)
    )

    expectNoDifference(
      page.render().regions.main,
      Node(
        id: "main", kind: "shell",
        props: [
          "presentation": Self.presentation, "inspector": true, "replayEpoch": 3,
          "liveOrigin": true, "cwd": "/work/app", "lang": "zsh",
          "preview": ["lines": 6],
        ]))
  }

  @Test func `a prop that is not set is left out, and a false flag goes out as written`()
  {
    expectNoDifference(
      Page<Never>(main: Shell(Self.presentation)).render().regions.main,
      Node(id: "main", kind: "shell", props: ["presentation": Self.presentation]))

    let node = Page<Never>(
      main: Shell(Self.presentation).inspector(false).liveOrigin(false)
        .cwd("/work/app").prop("cwd", nil)
    )
    .render().regions.main

    expectNoDifference(
      node,
      Node(
        id: "main", kind: "shell",
        props: [
          "presentation": Self.presentation, "inspector": false, "liveOrigin": false,
        ]))
  }

  @Test func `a shell built from the props omp's bash call sends writes the same props`()
    throws
  {
    let sent = try Node(json: JSONValue(parsing: Array(Self.sent.utf8)))
    let presentation = try #require(sent.props["presentation"])
    let page = Page<Never>(
      main: Shell(presentation)
        .role("omp.tool.bash.command")
        .language("bash").replayEpoch(0).liveOrigin(false)
        .prop("stream", true).preview(lines: 6)
        .prop("steps", true).prop("focus", [])
    )
    let built = try #require(page.render().regions.main)

    #expect(built.kind == sent.kind)
    expectNoDifference(built.props, sent.props)
  }

  @Test func `a shell gives the operation its controls send`() {
    let rendering = Self.rendering()
    let seek = ActionEvent(
      surface: "s1", id: "main.shell", act: "shell-viz", value: "seek:42")
    let missing = ActionEvent(surface: "s1", id: "main.shell", act: "shell-viz")
    let other = ActionEvent(
      surface: "s1", id: "main.shell", act: "shell-other", value: "play")

    #expect(
      rendering.action(for: Self.event(on: "main.shell", .action(seek)))
        == .control("seek:42"))
    #expect(
      rendering.action(for: Self.event(on: "main.shell", .action(missing)))
        == .control(nil))
    #expect(rendering.action(for: Self.event(on: "main.shell", .action(other))) == nil)
    #expect(rendering.action(for: Self.event(on: "main.other", .action(seek))) == nil)
  }

  @Test func `a shell answers none of another kind's events`() {
    let rendering = Self.rendering()
    let select = ItemEvent(surface: "s1", id: "main.shell", item: "select:0:0:31")

    #expect(rendering.action(for: Self.event(on: "main.shell", .select(select))) == nil)
    #expect(
      rendering.action(
        for: Self.event(
          on: "main.shell",
          .change(ChangeEvent(surface: "s1", id: "main.shell", value: "view:raw"))
        )) == nil)
  }
}
