import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// What the ports' tests of the input kinds assert, as the SDK's builders write them.
struct InputPortTests {
  /// Follows the Rust, Go and Python tests of the controls and the field addons: a select's
  /// plain and detailed options, search, cursor and menu state; a switch's states and
  /// labels; a slider's range, bounds, ticks and format; a field's flags, label width and
  /// variant, holding nodes; an otp's mask, cursor and state; a group of buttons; a
  /// calendar's and a date field's values, marks and presets; an input's icon, keys, clear,
  /// stepper, unit, prefix, secret and reveal flags and buttons; and an editor's variant
  /// and buttons. A plain option and a toneless mark go out as the bare string the
  /// reference takes.
  @Test
  func `the controls and the field addons go out as written`() {
    let select = Select<SampleAction>(
      [
        SelectOption("opus", group: "Large"),
        SelectOption("haiku", label: "Haiku 4.5", detail: "200k", group: "Fast"),
      ], selection: "haiku"
    ).label("Model").variant(.quiet).search().cursor(0).open()
    expectNoDifference(
      Port.props(select),
      [
        "label": "Model", "value": "haiku", "variant": "quiet", "search": true,
        "cursor": 0,
        "open": true,
        "options": [
          ["value": "opus", "group": "Large"],
          ["value": "haiku", "label": "Haiku 4.5", "detail": "200k", "group": "Fast"],
        ],
      ])

    expectNoDifference(
      Port.json(
        Switch<SampleAction>("Theme", isOn: true).variant(.segment)
          .labels(off: "Light", on: "Dark").disabled(reason: "locked")),
      [
        "k": "switch",
        "p": [
          "label": "Theme", "on": true, "variant": "segment",
          "labels": ["Light", "Dark"],
          "disabled": "locked",
        ],
      ])

    expectNoDifference(
      Port.props(
        Slider<SampleAction>(values: 200...1_200, in: 0...2_000, step: 100).unit("ms")
          .format(.duration).ticks(.divisions(4))),
      [
        "value": [200.0, 1_200.0], "min": 0.0, "max": 2_000.0, "step": 100.0, "ticks": 4,
        "unit": "ms",
        "format": "duration",
      ])
    expectNoDifference(
      Port.props(Slider<SampleAction>(value: 0).ticks(.hidden)),
      ["value": 0.0, "ticks": false])

    let field = Field<SampleAction>("Port", variant: .grid) { Input("0") }
      .error("Must be 1–65535").required().labelWidth(.characters(14))
    expectNoDifference(
      Port.json(field),
      [
        "k": "field",
        "p": [
          "label": "Port", "variant": "grid", "error": "Must be 1–65535",
          "required": true,
          "labelWidth": "14ch",
        ],
        "c": [["k": "input", "p": ["text": "0"]]],
      ])

    // Python's own values: the whole node of each, a field's child included.
    expectNoDifference(
      Port.json(
        Select<SampleAction>(
          ["opus", SelectOption("haiku", label: "Haiku 4.5", group: "Fast")],
          selection: "opus"
        ).open()),
      [
        "k": "select",
        "p": [
          "options": [
            "opus", ["value": "haiku", "label": "Haiku 4.5", "group": "Fast"],
          ],
          "value": "opus", "open": true,
        ],
      ])
    expectNoDifference(
      Port.props(Switch<SampleAction>("Wrap", isOn: true).labels(off: "Off", on: "On")),
      ["label": "Wrap", "on": true, "labels": ["Off", "On"]])
    expectNoDifference(
      Port.props(Slider<SampleAction>(values: 200...1_200, in: 0...2_000).unit("ms")),
      ["value": [200.0, 1_200.0], "min": 0.0, "max": 2_000.0, "unit": "ms"])
    expectNoDifference(
      Port.json(
        Field<SampleAction>("Name", variant: .grid) { Input("x") }.error()
          .labelWidth(.characters(14))),
      [
        "k": "field",
        "p": ["label": "Name", "error": true, "labelWidth": "14ch", "variant": "grid"],
        "c": [["k": "input", "p": ["text": "x"]]],
      ])
    expectNoDifference(
      Port.props(
        Otp<SampleAction>("12", length: 4).withoutCursor().mask(.character("*"))),
      ["text": "12", "length": 4, "cursor": false, "mask": "*"])
    expectNoDifference(
      Port.props(Field<SampleAction> { Switch("", isOn: false) }.warning()),
      ["warning": true])
    #expect(
      Port.node(
        Field<SampleAction> {
          Switch("", isOn: false)
          Button("Go")
        }
      ).children.count == 2)

    expectNoDifference(
      Port.props(
        Otp<SampleAction>("12", length: 6).group(0).withoutCursor().mask(.character("*"))
          .state(.error)),
      [
        "text": "12", "length": 6, "group": 0, "cursor": false, "mask": "*",
        "state": "error",
      ])
    expectNoDifference(
      Port.props(Otp<SampleAction>().cursor(2).mask(.dot)), ["cursor": 2, "mask": true])
    expectNoDifference(
      Port.props(
        Buttons<SampleAction>(label: "Deploy") {}.variant(.split).controlSize(.sm)),
      ["label": "Deploy", "size": "sm", "variant": "split"])

    expectNoDifference(
      Port.props(
        CalendarView<SampleAction>(.range("2026-10-19", nil)).range()
          .weekStart(.sun).marks([CalendarMark("2026-10-20", tone: .error)])
          .presets([CalendarPreset("7d")])),
      [
        "value": ["2026-10-19", .null], "range": true, "weekStart": "sun",
        "marks": [["date": "2026-10-20", "tone": "error"]], "presets": [["id": "7d"]],
      ])
    expectNoDifference(
      Port.props(DateView<SampleAction>(.range("2026-10-19", "2026-10-30")).open()),
      ["value": ["2026-10-19", "2026-10-30"], "open": true])
    expectNoDifference(
      Port.props(CalendarView<SampleAction>(.day("2026-10-30")).earliest("2026-10-01")),
      ["value": "2026-10-30", "min": "2026-10-01"])
    expectNoDifference(
      Port.props(
        Select<SampleAction>(
          ["opus", SelectOption("haiku", label: "Haiku", detail: "200k", group: "Fast")],
          selection: "haiku"
        ).label("Model").search())["options"],
      ["opus", ["value": "haiku", "label": "Haiku", "detail": "200k", "group": "Fast"]])
    expectNoDifference(
      Port.props(
        Slider<SampleAction>(values: 200...1_200, in: 0...2_000).ticks(.divisions(4))
          .unit("ms")),
      ["value": [200.0, 1_200.0], "min": 0.0, "max": 2_000.0, "ticks": 4, "unit": "ms"])
    expectNoDifference(
      Port.props(
        Field<SampleAction>("Name") { Input() }.required().error().labelWidth(
          .characters(14))),
      ["label": "Name", "required": true, "error": true, "labelWidth": "14ch"])
    expectNoDifference(
      Port.props(
        Otp<SampleAction>("12", length: 6).mask(.character("*")).withoutCursor()),
      ["text": "12", "length": 6, "mask": "*", "cursor": false])
    expectNoDifference(
      Port.props(
        CalendarView<SampleAction>(.range("2026-10-19", nil)).range().weekStart(.sun)
          .marks([CalendarMark("2026-10-20"), CalendarMark("2026-10-21", tone: .error)]))[
          "marks"],
      ["2026-10-20", ["date": "2026-10-21", "tone": "error"]])
    expectNoDifference(
      Port.props(
        Input<SampleAction>("s3cr3t").variant(.field).secret().clear().stepper().unit(
          "bytes"
        )
        .keyboardShortcut("cmd", "f").icon("search")
        .buttons([EditorButton("copy", icon: "copy").help("Copy token")])),
      [
        "text": "s3cr3t", "variant": "field", "secret": true, "clear": true,
        "stepper": true,
        "unit": "bytes", "keys": ["cmd", "f"], "icon": "search",
        "buttons": [["act": "copy", "icon": "copy", "title": "Copy token"]],
      ])
    expectNoDifference(
      Port.props(
        Input<SampleAction>("hunter2").secret().reveal(false).prefix("https://")
          .keyboardShortcut("/").buttons([EditorButton("copy", icon: "copy")])),
      [
        "text": "hunter2", "secret": true, "reveal": false, "prefix": "https://",
        "keys": "/",
        "buttons": [["act": "copy", "icon": "copy"]],
      ])
    expectNoDifference(
      Port.props(
        Editor<SampleAction>("a").variant(.field).buttons([
          EditorButton("send", text: "Send").variant(.primary).keyboardShortcut(["enter"])
        ])),
      [
        "text": "a", "variant": "field",
        "buttons": [
          ["act": "send", "text": "Send", "variant": "primary", "keys": ["enter"]]
        ],
      ])
    expectNoDifference(
      Port.props(
        DateView<SampleAction>(.day("2026-10-30")).open().earliest("2026-01-01")),
      ["value": "2026-10-30", "open": true, "min": "2026-01-01"])
    let group = Port.node(
      Buttons<SampleAction> {
        Button("Undo")
        Button("Redo")
      }.variant(.joined)
        .controlSize(.sm))
    expectNoDifference(group.props, ["variant": "joined", "size": "sm"])
    #expect(group.children.count == 2)
  }

  /// Follows the Python test of the input and editor addons: an input's secret, clear,
  /// stepper, unit, keys, icon and buttons, a revealed secret with a prefix, an editor's
  /// variant and a button of text, and a date field's open state and least date.
  @Test
  func `an input's addons, an editor's buttons and a date field go out as written`() {
    expectNoDifference(
      Port.props(
        Input<SampleAction>("s3cr3t").variant(.field).secret().clear().stepper().unit(
          "bytes"
        )
        .keyboardShortcut("cmd", "f").icon("search")
        .buttons([EditorButton("copy", icon: "copy").help("Copy token")])),
      [
        "text": "s3cr3t", "variant": "field", "secret": true, "clear": true,
        "stepper": true,
        "unit": "bytes", "keys": ["cmd", "f"], "icon": "search",
        "buttons": [["act": "copy", "icon": "copy", "title": "Copy token"]],
      ])
    expectNoDifference(
      Port.props(
        Input<SampleAction>("hunter2").secret().reveal(false).prefix("https://")
          .keyboardShortcut("/").buttons([EditorButton("copy", icon: "copy")])),
      [
        "text": "hunter2", "secret": true, "reveal": false, "prefix": "https://",
        "keys": "/",
        "buttons": [["act": "copy", "icon": "copy"]],
      ])
    expectNoDifference(
      Port.props(
        Editor<SampleAction>("a").variant(.field).buttons([
          EditorButton("send", text: "Send").variant(.primary).keyboardShortcut(["enter"])
        ])),
      [
        "text": "a", "variant": "field",
        "buttons": [
          ["act": "send", "text": "Send", "variant": "primary", "keys": ["enter"]]
        ],
      ])
    expectNoDifference(
      Port.props(
        DateView<SampleAction>(.day("2026-10-30")).open().earliest("2026-01-01")),
      ["value": "2026-10-30", "open": true, "min": "2026-01-01"])
  }

  /// Follows the Python test that an editor's handlers route by event: a handler of an act
  /// and a handler of an edit add nothing to the editor's `actions`, each answers its own
  /// event, and a `send` event, which no handler takes, answers nothing.
  @Test
  func `an editor's handlers answer their own events and add no actions`() {
    let editor = Editor<SampleAction>().onAction("go", action: "go").onEdit { _ in "edit"
    }
    #expect(Port.props(editor)["actions"] == nil)
    let page = Page(main: editor)
    #expect(
      Port.route(
        page, .action(ActionEvent(surface: "s1", id: "main", act: "go")), on: "main")
        == "go")
    #expect(
      Port.route(
        page,
        .edit(
          EditEvent(
            surface: "s1", id: "main", from: 0, to: 0, text: "x", cursor: 1, length: 0)),
        on: "main") == "edit")
    #expect(
      Port.route(page, .send(SendEvent(surface: "s1", id: "main", text: "x")), on: "main")
        == nil)
  }
}
