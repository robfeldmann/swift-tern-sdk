import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// What the ports' tests of the data page's kinds, and of kinds that several pages share,
/// assert, as the SDK's builders write it.
///
/// A run of spans without a style goes out as a bare string, a single citation as an
/// object and a chart's value as a bare number, where the Go, Python and Rust SDKs write
/// an object of `t`, a list and an object of `value`; the reference takes both forms.
struct DataPortTests {
  /// Follows the Rust test that a list prop appends and the Python test that tuples
  /// become lists and key-value pairs: a `kv`'s pairs, its value a string or spans, its
  /// layout, and a `kbd`'s keys.
  @Test
  func `a kv's pairs and a kbd's keys go out as written`() {
    expectNoDifference(
      Port.json(KV([KVItem("a", "1"), KVItem("b", TextSpan("2", .num).spans)])),
      [
        "k": "kv",
        "p": [
          "items": [["k": "a", "v": "1"], ["k": "b", "v": [["t": "2", "s": "num"]]]]
        ],
      ])
    expectNoDifference(
      Port.props(
        KV([KVItem("a", "1"), KVItem("b", TextSpan("2", .num).spans)], layout: .inline)),
      [
        "items": [["k": "a", "v": "1"], ["k": "b", "v": [["t": "2", "s": "num"]]]],
        "layout": "inline",
      ])
    expectNoDifference(Port.props(Kbd("cmd", "k")), ["keys": ["cmd", "k"]])
  }

  /// Follows the Rust, Python and Go tests that a `json` carries its value and its open
  /// levels: an object, a list holding a null, and the levels.
  @Test
  func `a json carries its value and its open levels`() {
    expectNoDifference(
      Port.json(JSON(["a": 1], open: 1)),
      ["k": "json", "p": ["value": ["a": 1], "open": 1]])
    expectNoDifference(
      Port.json(JSON(["a": [1, .null]], open: 1)),
      ["k": "json", "p": ["value": ["a": [1, .null]], "open": 1]])
    expectNoDifference(
      Port.props(JSON(["a": 1], open: 1)), ["open": 1, "value": ["a": 1]])
  }

  /// Follows the Rust test that a table's meter cells keep the wire's wrapper: a value, a
  /// title and a tone go out under `meter`, and a meter with none is an empty object.
  @Test
  func `a table's meter cells keep the wire's wrapper`() {
    let table = Table<SampleAction>(
      columns: [TableColumn("usage"), TableColumn("empty")],
      rows: [
        TableRow(
          "a",
          cells: [
            "usage": .meter(0.5, tone: .success, help: "Half"), "empty": .meter(),
          ])
      ])

    expectNoDifference(
      Port.props(table)["rows"],
      [
        [
          "id": "a",
          "cells": [
            "usage": ["meter": ["value": 0.5, "title": "Half", "tone": "success"]],
            "empty": ["meter": [:]],
          ],
        ]
      ])
  }

  /// Follows the Go test of the data and layout kinds: an avatar and its faces, a picker's
  /// mark, an attachment, a carousel in lines and in pixels, an empty state, a split, a
  /// scroll, a skeleton, a rule, a cited text, overlays by fraction and by size, a table's
  /// bar and sort, and a line, a donut and an area chart.
  @Test
  func
    `avatars, an attachment, a carousel, a split, a table's bar and charts go out as written`()
  {
    expectNoDifference(
      Port.props(
        Avatar<SampleAction>("Cara Alvarez", seed: "cara@acme.dev").variant(.square).size(
          .xs
        )
        .status(.success).help("Cara")),
      [
        "text": "Cara Alvarez", "seed": "cara@acme.dev", "variant": "square",
        "size": "xs",
        "status": "success", "title": "Cara",
      ])
    expectNoDifference(
      Port.props(
        Avatars<SampleAction>(
          [AvatarsItem("Ann"), AvatarsItem("Bo", icon: "provider:anthropic")],
          max: 4, label: "2 reviewers")),
      [
        "items": [["text": "Ann"], ["text": "Bo", "icon": "provider:anthropic"]],
        "max": 4, "label": "2 reviewers",
      ])
    expectNoDifference(
      Port.props(
        Picker<SampleAction>(
          items: [
            PickerItem("A", id: "a").mark(PickerMark("Ann", seed: "ann@x.dev"))
          ], selection: nil))["items"],
      [["id": "a", "label": "A", "mark": ["text": "Ann", "seed": "ann@x.dev"]]])
    expectNoDifference(
      Port.props(
        Attachment<SampleAction>("a.pdf", size: 2_400_000).state(.uploading).progress(
          0.62
        )
        .removable().actions([IconAct("open")]).link("https://x.dev/a.pdf")),
      [
        "name": "a.pdf", "size": 2_400_000, "state": "uploading", "progress": 0.62,
        "removable": true, "actions": [["act": "open"]], "href": "https://x.dev/a.pdf",
      ])
    expectNoDifference(
      Port.props(
        Carousel<SampleAction>(index: 2) {}.loop().variant(.strip).slideHeight(.lines(10))
      ),
      ["index": 2, "loop": true, "variant": "strip", "h": "10lines"])
    expectNoDifference(
      Port.props(Carousel<SampleAction> {}.slideHeight(.pixels(240))), ["h": 240])
    expectNoDifference(
      Port.props(
        Empty<SampleAction>("No deploys", icon: "") {}.variant(.inline).framed()),
      ["title": "No deploys", "icon": "", "variant": "inline", "frame": true])
    expectNoDifference(
      Port.props(
        Split<SampleAction>(.col, sizes: [2, 1]) {}.height(.lines(12))
          .minimums([.characters(20), nil]).active(0)),
      [
        "dir": "col", "sizes": [2.0, 1.0], "h": "12lines", "min": ["20ch", .null],
        "active": 0,
      ])
    expectNoDifference(
      Port.props(
        Scroll<SampleAction>(spacing: .sm) {}.stick(.end).pinned(false).noun(
          "entry", plural: "entries")),
      ["gap": "sm", "stick": "end", "pinned": false, "noun": ["entry", "entries"]])
    expectNoDifference(
      Port.props(Scroll<SampleAction> {}.bar(.always).noun("line")),
      ["bar": "always", "noun": "line"])
    expectNoDifference(
      Port.props(Skeleton<SampleAction>(.rows, variant: .wire).rows(8)),
      ["shape": "rows", "rows": 8, "variant": "wire"])
    expectNoDifference(
      Port.props(
        Rule<SampleAction>("Checkpoint", icon: "history", time: "14:02").variant(.note)),
      ["label": "Checkpoint", "icon": "history", "time": "14:02", "variant": "note"])
    expectNoDifference(
      Port.props(
        Text<SampleAction>(
          [TextSpan("Go 1.26").cite(Citation("https://go.dev", number: 1))]
        ).cite(.note).sources(false)),
      [
        "spans": [["t": "Go 1.26", "cite": ["href": "https://go.dev", "n": 1]]],
        "cite": "note",
        "sources": false,
      ])
    expectNoDifference(
      Port.props(
        Overlay<SampleAction>(
          side: .right, variant: .inset, size: OverlaySize.fraction(0.4)
        ) {}),
      ["side": "right", "variant": "inset", "size": 0.4])
    expectNoDifference(
      Port.props(Overlay<SampleAction>(side: .bottom, size: .lg) {}),
      ["side": "bottom", "size": "lg"])
    expectNoDifference(
      Port.props(
        Table<SampleAction>(columns: [TableColumn("age", sortable: true)], rows: [])
          .sort(TableSort("age", .descending)).multi().picked([]).variant(.bar)
          .bar([TableButton("Restart", act: "restart")])
          .hint([TextSpan("r restarts", .muted)])),
      [
        "cols": [["id": "age", "sortable": true]], "rows": [],
        "sort": ["col": "age", "dir": "desc"],
        "multi": true, "picked": [], "variant": "bar",
        "bar": [["act": "restart", "text": "Restart"]],
        "hint": [["t": "r restarts", "s": "muted"]],
      ])
    expectNoDifference(
      Port.props(
        Chart<SampleAction>(
          lines: [ChartSeries("p50", values: [1, nil, 3])]
        ).labels(["a", "", "c"]).unit("ms").last(false)),
      [
        "kind": "line", "labels": ["a", "", "c"], "unit": "ms", "last": false,
        "series": [["label": "p50", "values": [1.0, .null, 3.0]]],
      ])
    expectNoDifference(
      Port.props(
        Chart<SampleAction>(donut: [ChartSegment(3, label: "ok", token: .success)])
          .total("3").caption("runs")),
      [
        "kind": "donut", "series": [["value": 3.0, "label": "ok", "token": "success"]],
        "total": "3", "caption": "runs",
      ])
    expectNoDifference(
      Port.props(Chart<SampleAction>(area: []).last("now")),
      ["kind": "area", "series": [], "last": "now"])
  }

  /// Follows the Go test of the new kinds and cells: a button with a key, a variant, a size
  /// and a reason, one that is only disabled, stats, tabs of a variant, and a table of every
  /// kind of cell, a selection, an empty text, a monospaced column and a row's menu. Tabs
  /// of none still send their empty `items`. Go's button takes its key as a list, so a
  /// single key is a list of one; the call that gives one key goes out as a bare string
  /// today, which is a known issue until `Button` sends the list the reference asks for.
  @Test
  func `a button, stats, tabs and a table of every kind of cell go out as written`() {
    let go: [String: JSONValue] = [
      "text": "Go", "keys": ["r"], "variant": "primary", "size": "sm", "disabled": "busy",
    ]
    expectNoDifference(
      Port.props(
        Button<SampleAction>("Go").keyboardShortcut(["r"]).variant(.primary).controlSize(
          .sm
        )
        .disabled(reason: "busy")),
      go)
    withKnownIssue("a button's single key goes out as a bare string, not a list of one") {
      expectNoDifference(
        Port.props(
          Button<SampleAction>("Go").keyboardShortcut("r").variant(.primary).controlSize(
            .sm
          )
          .disabled(reason: "busy")),
        go)
    }
    expectNoDifference(
      Port.props(Button<SampleAction>("Go").disabled()), ["text": "Go", "disabled": true])
    expectNoDifference(
      Port.props(Stats<SampleAction>([StatsItem("Up", value: "3")])),
      ["items": [["label": "Up", "value": "3"]]])
    expectNoDifference(
      Port.props(Tabs<SampleAction>([], selection: nil).variant(.segmented)),
      ["items": [], "variant": "segmented"])
    expectNoDifference(
      Port.props(
        Table<SampleAction>(
          columns: [TableColumn("x", monospaced: true)],
          rows: [
            TableRow(
              "a",
              cells: [
                "b": .badge("ok", tone: .success),
                "c": .button(TableButton("Go", act: "go")),
                "s": .spark([1, 2], min: 0), "t": .text("api", dot: .error),
              ], menu: ["kill"]
            ).disabled()
          ]
        ).selectable().selected("a").empty("none")),
      [
        "cols": [["id": "x", "mono": true]], "selectable": true, "selected": "a",
        "empty": "none",
        "rows": [
          [
            "id": "a", "disabled": true, "menu": ["kill"],
            "cells": [
              "b": ["badge": ["text": "ok", "tone": "success"]],
              "c": ["button": ["act": "go", "text": "Go"]],
              "s": ["spark": ["values": [1.0, 2.0], "min": 0.0]],
              "t": ["text": "api", "dot": "error"],
            ],
          ]
        ],
      ])
  }

  /// Follows the Rust, Python and TypeScript tests of the extended kinds: a table's sort,
  /// multi-selection, picks, bar and hint, answering a sort; a chart's series of a line,
  /// an area and a donut; an input's icon, keys, clear, secret, prefix and buttons; an
  /// overlay's side, variant and size; a tool asking; a rule with an end slot, a variant
  /// and a time; a cited text; a select's query; a slider's tick marks; and a menu of
  /// headers, radios, separators and submenus. A switch given a string, which the
  /// TypeScript test expects to be refused, cannot be written: `isOn` is a `Bool`.
  @Test
  func
    `a table's bar, charts, an input's addons, an overlay, a tool asking and a rule go out`()
  {
    let table = Table<SampleAction>(
      columns: [TableColumn("name", head: "Name", sortable: true)], rows: []
    ).sort(TableSort("name", .descending)).multi().picked(["a"]).variant(.bar)
      .bar([TableButton("Restart", act: "restart", icon: "refresh").variant(.primary)])
      .hint("r restarts").onSort { SampleAction(stringLiteral: "sorted-" + $0.column) }
    expectNoDifference(
      Port.props(table),
      [
        "cols": [["id": "name", "head": "Name", "sortable": true]], "rows": [],
        "sort": ["col": "name", "dir": "desc"], "multi": true, "picked": ["a"],
        "variant": "bar",
        "bar": [
          ["act": "restart", "text": "Restart", "icon": "refresh", "variant": "primary"]
        ],
        "hint": "r restarts",
      ])
    #expect(
      Port.answer(table, "sort", value: ["col": "age", "dir": "asc"]) == "sorted-age")

    expectNoDifference(
      Port.props(
        Chart<SampleAction>(
          lines: [ChartSeries("p50", values: [1, nil, ChartValue(3, title: "peak")])]
        ).labels(["a", "b", "c"]).unit("ms").last(false)),
      [
        "kind": "line", "labels": ["a", "b", "c"], "unit": "ms", "last": false,
        "series": [
          ["label": "p50", "values": [1.0, .null, ["value": 3.0, "title": "peak"]]]
        ],
      ])
    expectNoDifference(
      Port.props(
        Chart<SampleAction>(
          areas: [
            ChartSeries("p50", values: [1, nil, ChartValue(3, title: "peak")]),
            ChartSeries("p95", token: .warning, values: [2, 4, 6]),
          ]
        ).labels(["a", "", "c"]).unit("ms"))["series"],
      [
        ["label": "p50", "values": [1.0, .null, ["value": 3.0, "title": "peak"]]],
        ["label": "p95", "token": "warning", "values": [2.0, 4.0, 6.0]],
      ])
    expectNoDifference(
      Port.props(
        Chart<SampleAction>(donut: [ChartSegment(3, label: "ok", token: .success)])
          .total("3").caption("runs")),
      [
        "kind": "donut", "series": [["value": 3.0, "label": "ok", "token": "success"]],
        "total": "3", "caption": "runs",
      ])

    expectNoDifference(
      Port.props(
        Input<SampleAction>("abc").icon("search").keyboardShortcut("cmd", "f").clear()
          .secret()
          .prefix("https://").buttons([EditorButton("copy", icon: "copy").help("Copy")])),
      [
        "text": "abc", "icon": "search", "keys": ["cmd", "f"], "clear": true,
        "secret": true,
        "prefix": "https://",
        "buttons": [["act": "copy", "icon": "copy", "title": "Copy"]],
      ])
    expectNoDifference(
      Port.props(
        Overlay<SampleAction>(side: .right, variant: .inset, size: .fraction(0.4)) {}),
      ["side": "right", "variant": "inset", "size": 0.4])
    expectNoDifference(
      Port.props(
        Overlay<SampleAction>(side: .bottom, variant: .inset, size: .fraction(0.4)) {}),
      ["side": "bottom", "variant": "inset", "size": 0.4])

    let ask = ToolAsk(
      "Run it?", scopes: [ToolScope("once", label: "Once")], scope: "once"
    ).withoutAlways()
    expectNoDifference(
      Port.props(
        Tool<SampleAction>("bash", status: .ask).confirm(.scopes).ask(ask).approved(
          .session)),
      [
        "name": "bash", "status": "ask", "confirm": "scopes", "approved": "session",
        "ask": [
          "text": "Run it?", "always": false,
          "scopes": [["id": "once", "label": "Once"]],
          "scope": "once",
        ],
      ])
    expectNoDifference(
      Port.props(Tool<SampleAction>("bash", status: .done).approved(.session)),
      ["name": "bash", "status": "done", "approved": "session"])

    let rule = Port.node(
      Rule<SampleAction>("Checkpoint", time: "14:02") { Button("Restore") }.variant(.pin)
        .id("r"))
    expectNoDifference(
      rule.props,
      [
        "key": "r", "label": "Checkpoint", "variant": "pin", "time": "14:02",
        "end": .string(rule.id + ".end"),
      ])
    expectNoDifference(
      Port.json(of: rule.children[0]),
      ["k": "button", "p": ["text": "Restore", "key": "end"]])
    expectNoDifference(
      Port.props(Rule<SampleAction>("Resumed", time: "14:02").variant(.note)),
      ["variant": "note", "label": "Resumed", "time": "14:02"])

    expectNoDifference(
      Port.props(
        Text<SampleAction>(
          [
            TextSpan("Rust 2024"),
            TextSpan("").cite(Citation("https://blog.rust-lang.org", number: 2)),
          ]
        ).cite(.note).sources()),
      [
        "cite": "note", "sources": true,
        "spans": [
          "Rust 2024",
          ["t": "", "cite": ["href": "https://blog.rust-lang.org", "n": 2]],
        ],
      ])

    expectNoDifference(
      Port.props(
        Select<SampleAction>(
          [
            "haiku",
            SelectOption("opus", label: "Opus 4", detail: "200k", group: "Claude"),
          ],
          selection: "opus"
        ).label("Model").variant(.quiet).search().query("op")),
      [
        "label": "Model", "value": "opus", "variant": "quiet", "search": true,
        "query": "op",
        "options": [
          "haiku",
          ["value": "opus", "label": "Opus 4", "detail": "200k", "group": "Claude"],
        ],
      ])
    expectNoDifference(
      Port.props(
        Slider<SampleAction>(values: 2...8, in: 0...10).ticks(.at([0, 5, 10]))),
      ["value": [2.0, 8.0], "min": 0.0, "max": 10.0, "ticks": [0.0, 5.0, 10.0]])
    expectNoDifference(
      Port.props(
        Menu<SampleAction>(
          "Sort",
          items: [
            .header("Sort by"),
            MenuItem("name", label: "Name").radio("sort").checked().keyboardShortcut(
              "cmd", "N"),
            .separator,
            MenuItem("export", label: "Export").submenu([
              MenuItem("csv", label: "CSV").disabled(reason: "Soon")
            ]),
          ])),
      [
        "text": "Sort",
        "items": [
          ["header": "Sort by"],
          [
            "id": "name", "label": "Name", "radio": "sort", "checked": true,
            "keys": ["cmd", "N"],
          ],
          "-",
          [
            "id": "export", "label": "Export",
            "items": [["id": "csv", "label": "CSV", "disabled": "Soon"]],
          ],
        ],
      ])
  }

  /// Follows the Python test of the layout and data kinds and the Rust test of kinds with
  /// their own limits, sizes, titles and actions: a split's direction, shares and least
  /// sizes, a scroll's noun, a carousel of an image, an empty state's title and line in
  /// spans beside a button, a skeleton's rows, an avatar and a stack of avatars with
  /// their limit, an attachment's actions, and a looping carousel's height.
  @Test
  func `a kind's own sizes, limits, titles and actions go out beside the common ones`() {
    expectNoDifference(
      Port.props(
        Split<SampleAction>(.col, sizes: [0.3, 0.7]) {
          Text("a")
          Text("b")
        }
        .minimums([.characters(20), nil]).id("panes")),
      ["dir": "col", "sizes": [0.3, 0.7], "min": ["20ch", .null], "key": "panes"])
    expectNoDifference(
      Port.props(
        Split<SampleAction>(sizes: [2, 1]) {}.minimums([.characters(20), nil])),
      ["min": ["20ch", .null], "sizes": [2.0, 1.0]])
    expectNoDifference(
      Port.props(
        Scroll<SampleAction> { Text("log") }.stick(.end).noun("entry", plural: "entries")),
      ["stick": "end", "noun": ["entry", "entries"]])
    let carousel = Port.node(
      Carousel<SampleAction>(index: 1) { Image(blob: "b1") }.loop().slideHeight(
        .lines(10)))
    expectNoDifference(carousel.props, ["index": 1, "loop": true, "h": "10lines"])
    #expect(carousel.children.map { $0.kind.rawValue } == ["image"])
    let empty = Port.node(
      Empty<SampleAction>("No runs", icon: "", text: TextSpan("Start one")) {
        Button("Retry")
      }.tone(.error))
    expectNoDifference(
      empty.props,
      ["title": "No runs", "text": ["Start one"], "icon": "", "tone": "error"])
    #expect(empty.children.map { $0.kind.rawValue } == ["button"])
    expectNoDifference(
      Port.props(Empty<SampleAction>(TextSpan("No runs", .strong)) {})["title"],
      [["t": "No runs", "s": "strong"]])
    expectNoDifference(
      Port.props(Skeleton<SampleAction>(.rows, variant: .pulse).rows(6)),
      ["shape": "rows", "rows": 6, "variant": "pulse"])
    expectNoDifference(
      Port.props(
        Avatar<SampleAction>("Ann Lee", seed: "ann@x.io").size(.sm).status(.success)),
      ["text": "Ann Lee", "seed": "ann@x.io", "size": "sm", "status": "success"])
    expectNoDifference(
      Port.props(
        Avatars<SampleAction>(
          [AvatarsItem("Ann"), AvatarsItem(nil, icon: "provider:anthropic")], max: 3,
          label: "reviewers")),
      [
        "items": [["text": "Ann"], ["icon": "provider:anthropic"]], "max": 3,
        "label": "reviewers",
      ])
    expectNoDifference(
      Port.props(Avatars<SampleAction>([AvatarsItem("Cara")], max: 4))["max"], 4)
    expectNoDifference(
      Port.props(
        Attachment<SampleAction>("plan.pdf").state(.uploading).progress(0.5).removable()
          .actions([IconAct("retry")])),
      [
        "name": "plan.pdf", "state": "uploading", "progress": 0.5, "removable": true,
        "actions": [["act": "retry"]],
      ])
    expectNoDifference(
      Port.props(
        Attachment<SampleAction>("a.png").actions([IconAct("open", icon: "eye")])),
      ["name": "a.png", "actions": [["act": "open", "icon": "eye"]]])
  }

  /// Follows the Go test of a heatmap's empty cells: a cell of zero is sent as `0`, and a
  /// cell with no value as `null`.
  @Test
  func `a heatmap's cells send zero as zero and an empty cell as null`() {
    expectNoDifference(
      Port.props(Chart<SampleAction>(heatmap: [[0, nil, 0.75]])),
      ["kind": "heatmap", "cells": [[0.0, .null, 0.75]]])
  }
}
