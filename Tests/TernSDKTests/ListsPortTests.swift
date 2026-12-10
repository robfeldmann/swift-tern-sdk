import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// What the ports' tests of the lists page's kinds assert, as the SDK's builders write them.
struct ListsPortTests {
  /// Follows the Go, Python and Rust tests of the navigation kinds: a breadcrumb's items,
  /// limit, open state and variant, a pager's page, total, size and loading, a nav's counts
  /// and sub-items, a menu's headers, radios, separators, submenus, dangers and keys and
  /// the action it answers, a menubar, and the menu of a text's actions.
  @Test
  func `a breadcrumb, a pager, a nav, a menu and a menubar go out as written`() {
    expectNoDifference(
      Port.props(
        Breadcrumb<SampleAction>([
          BreadcrumbItem("acme", id: "acme", icon: .folder),
          BreadcrumbItem("prod", id: "prod", href: "https://x.dev"),
        ]).variant(.path).max(4).open().active("acme")),
      [
        "items": [
          ["id": "acme", "label": "acme", "icon": "folder"],
          ["id": "prod", "label": "prod", "href": "https://x.dev"],
        ],
        "variant": "path", "max": 4, "open": true, "active": "acme",
      ])
    expectNoDifference(
      Port.props(
        Pager<SampleAction>(page: 2, total: 312, size: 25, label: "rows").loading()),
      ["page": 2, "total": 312, "size": 25, "label": "rows", "loading": true])
    expectNoDifference(
      Port.props(
        Nav<SampleAction>(
          [
            NavItem("docs", id: "docs").count("3").items([
              NavSubitem("API", id: "api").detail("v2")
            ])
          ], active: "api"
        ).variant(.links)),
      [
        "items": [
          [
            "id": "docs", "label": "docs", "count": "3",
            "items": [["id": "api", "label": "API", "detail": "v2"]],
          ]
        ],
        "active": "api", "variant": "links",
      ])

    // Python's crumb id and a nav entry's detail are whole numbers.
    expectNoDifference(
      Port.props(
        Breadcrumb<SampleAction>([
          BreadcrumbItem("repo", id: "root"), BreadcrumbItem("src", id: 2),
        ]).variant(.path).max(3)),
      [
        "items": [["id": "root", "label": "repo"], ["id": 2, "label": "src"]],
        "variant": "path", "max": 3,
      ])
    expectNoDifference(
      Port.props(
        Nav<SampleAction>(
          [NavItem("docs", id: "docs").items([NavSubitem("API", id: "api").detail(3)])],
          active: "api"
        ).open("docs"))["items"],
      [
        [
          "id": "docs", "label": "docs",
          "items": [["id": "api", "label": "API", "detail": 3]],
        ]
      ])

    // A menu's action row answers an event that carries `checked: false`.
    let release = Menu<SampleAction>(
      "Release",
      items: [.header("Release"), MenuItem("follow").checked(), .separator, "drop"]
    ).caret().align(.end).onAction("follow") {
      SampleAction(stringLiteral: "follow \($0.checked == false)")
    }
    expectNoDifference(
      Port.props(release),
      [
        "text": "Release", "caret": true, "align": "end",
        "items": [
          ["header": "Release"], ["id": "follow", "checked": true], "-", "drop",
        ],
      ])
    let page = Page<SampleAction>(main: release)
    #expect(
      Port.route(
        page,
        .action(ActionEvent(surface: "s1", id: "main", act: "follow", checked: false)),
        on: "main") == "follow true")

    expectNoDifference(
      Port.props(
        Nav<SampleAction>([NavItem("docs", id: "docs")], active: "api").open("docs"))[
          "open"],
      "docs")

    let entries: [MenuItem] = [
      "open", .header("Danger"), .separator,
      MenuItem("trash", label: "Move to Trash", icon: .trash).keyboardShortcut(
        "cmd", "backspace"
      )
      .danger(),
      MenuItem("export", label: "Export").submenu([
        MenuItem("csv", label: "CSV").checked()
      ]),
    ]
    let expected: JSONValue = [
      "open", ["header": "Danger"], "-",
      [
        "id": "trash", "label": "Move to Trash", "icon": "trash",
        "keys": ["cmd", "backspace"],
        "danger": true,
      ],
      [
        "id": "export", "label": "Export",
        "items": [["id": "csv", "label": "CSV", "checked": true]],
      ],
    ]
    expectNoDifference(
      Port.props(Menu<SampleAction>("More", items: entries))["items"], expected)
    expectNoDifference(
      Port.props(Text<SampleAction>("log").gestures(menu: entries))["actions"],
      ["menu": expected])

    let sort = Menu<SampleAction>(
      "Sort",
      items: [
        .header("Order"),
        MenuItem("asc", label: "Ascending").radio("dir").checked().keyboardShortcut(
          "cmd", "1"),
        .separator, "reset",
        MenuItem("more", label: "More").danger().submenu(["x"]),
      ]
    ).trigger(.quiet).align(.end).caret().onAction("asc", action: "ascending")
    expectNoDifference(
      Port.props(sort),
      [
        "text": "Sort", "trigger": "quiet", "align": "end", "caret": true,
        "items": [
          ["header": "Order"],
          [
            "id": "asc", "label": "Ascending", "radio": "dir", "checked": true,
            "keys": ["cmd", "1"],
          ],
          "-", "reset",
          ["id": "more", "label": "More", "danger": true, "items": ["x"]],
        ],
      ])
    #expect(Port.answer(sort, "asc") == "ascending")

    expectNoDifference(
      Port.props(
        Menubar<SampleAction>([MenubarMenu("File", id: "file", items: ["new"])]).open(
          "file"
        )
        .variant(.pill)),
      [
        "menus": [["id": "file", "label": "File", "items": ["new"]]], "open": "file",
        "variant": "pill",
      ])
    expectNoDifference(
      Port.props(
        Menubar<SampleAction>([
          MenubarMenu(
            "File", id: "file",
            items: ["open", MenuItem("quit", label: "Quit").keyboardShortcut("cmd", "q")])
        ]).open("file"))["menus"],
      [
        [
          "id": "file", "label": "File",
          "items": ["open", ["id": "quit", "label": "Quit", "keys": ["cmd", "q"]]],
        ]
      ])
    expectNoDifference(
      Port.props(
        Text<SampleAction>("deploy.log").gestures(menu: [
          MenuItem("open", label: "Open", icon: .file).keyboardShortcut(["enter"]),
          .separator, "copy-path",
        ]))["actions"],
      [
        "menu": [
          ["id": "open", "label": "Open", "icon": "file", "keys": ["enter"]], "-",
          "copy-path",
        ]
      ])
  }

  /// Follows the Go test of a picker's actions and order: an empty query sent as it is, the
  /// groups and ids of the order, and a primary action.
  @Test
  func `a picker's empty query, its order and its primary action go out as written`() {
    expectNoDifference(
      Port.props(
        Picker<SampleAction>().query("")
          .order([.group("g", label: "Group", count: 2), "a"])
          .actions([PickerAction(nil, id: "open").primary()])),
      [
        "query": "",
        "order": [["group": "g", "label": "Group", "count": 2], "a"],
        "actions": [["id": "open", "primary": true]],
      ])
  }

  /// Follows the Go test that a prefs' control carries its kind: a switch, an action with
  /// nothing set, which is only its kind, and a choice among the rows of a section; and a
  /// second section whose action row names its act and label.
  @Test
  func `a prefs' rows carry the kind of their control`() {
    expectNoDifference(
      Port.props(
        Prefs<SampleAction>(sections: [
          PrefsSection(
            id: "s", title: nil,
            rows: [
              PrefsRow("a", label: nil, control: .switch(on: true)),
              PrefsRow("b", label: nil, control: .action()),
              PrefsRow(
                "c", label: nil,
                control: .choice(value: "x", options: [PrefsOption("x")])),
            ]),
          PrefsSection(
            id: "t", title: "T",
            rows: [PrefsRow("d", label: "D", control: .action(act: "go", label: "Go"))]),
        ]))["sections"],
      [
        [
          "id": "s",
          "rows": [
            ["id": "a", "control": ["k": "switch", "on": true]],
            ["id": "b", "control": ["k": "action"]],
            [
              "id": "c",
              "control": ["k": "choice", "value": "x", "options": [["value": "x"]]],
            ],
          ],
        ],
        [
          "id": "t", "title": "T",
          "rows": [
            [
              "id": "d", "label": "D",
              "control": ["k": "action", "act": "go", "label": "Go"],
            ]
          ],
        ],
      ])
  }

  /// Follows the Python test that handlers consume their events, through a session: a
  /// button's click, menu row and hold row, and a list's selected item are each taken by
  /// their own handler and answered with its action, and the one act no handler names is
  /// the only input that comes back as an event.
  @Test
  func `a button's click, menu and hold and a list's select answer their own events`()
    throws
  {
    var session = Port.connectedSession()
    let (surface, _) = try session.openSurface()
    _ = try session.render(
      Page<SampleAction>(
        main: Col {
          button { "Go" }.onClick("clicked").onMenu("rerun", action: "menu")
            .onHold("copy", action: "hold").id("go")
          List { Item("one").id("a") }.onSelect {
            SampleAction(stringLiteral: "picked " + $0)
          }.id("l")
        }), on: surface)
    func act(_ act: String) -> [UInt8] {
      Port.eventBytes(#"{"ev":"action","sf":"s1","id":"main.go","act":"\#(act)"}"#)
    }
    let response = session.read(
      act("click") + act("rerun") + act("copy")
        + Port.eventBytes(#"{"ev":"select","sf":"s1","id":"main.l","item":"main.l.a"}"#)
        + act("other"))

    var taken: [SampleAction] = []
    var left: [RoutedEvent] = []
    for input in response.inputs {
      switch input {
      case .action(let action, _): taken.append(action)
      case .closure(_, let event), .input(.event(let event)): left.append(event)
      case .input: break
      }
    }
    expectNoDifference(taken, ["clicked", "menu", "hold", "picked main.l.a"])
    expectNoDifference(
      left,
      [
        RoutedEvent(
          surface: surface, node: "main.go",
          event: .action(ActionEvent(surface: "s1", id: "main.go", act: "other")))
      ])
  }
}
