import TernCore
import TernWire
import Testing

/// What the Rust SDK's tests of `plain` assert, for the views they build, given as the
/// wire's nodes: `plain` writes the same text for the nodes a builder makes.
struct PlainRustPortTests {
  /// Follows the Rust test `bare_builder_infers_a_message_free_view`: a text alone as
  /// the main of a view writes as that text.
  @Test
  func `plain writes a bare builder's view as its text alone`() throws {
    try PlainPort.expect(
      view: #"{"main": {"k": "text", "p": {"text": "hello"}}}"#, columns: 80,
      lines: ["hello"])
  }

  /// Follows the Rust test `bars_clamp_and_round`: a bar below 0 reads 0%, one above 1
  /// reads 100%, and 0.44 reads 44%.
  @Test(arguments: [
    PlainPort.Case(
      "bar0", columns: 80,
      view: #"{"main": {"k": "progress", "p": {"value": -1}}}"#,
      lines: ["[----------] 0%"]),
    PlainPort.Case(
      "bar1", columns: 80,
      view: #"{"main": {"k": "progress", "p": {"value": 0.44}}}"#,
      lines: ["[####------] 44%"]),
    PlainPort.Case(
      "bar2", columns: 80,
      view: #"{"main": {"k": "progress", "p": {"value": 2}}}"#,
      lines: ["[##########] 100%"]),
  ])
  func `plain clamps a bar's value to 0 and 100 percent and rounds it`(
    _ plainCase: PlainPort.Case
  ) throws {
    try plainCase.expect()
  }

  /// Follows the Rust test `cards_tables_and_lists_read_as_text`: a card with its
  /// status, a table with an end column, and a list with details and a hidden item.
  @Test
  func `plain reads a card, a table and a list as text`() throws {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "card",
                  "p": {"head": "Build", "status": "done"},
                  "c": [{"k": "text", "p": {"text": "ok"}}]
                },
                {
                  "k": "table",
                  "p": {
                    "cols": [
                      {"id": "n", "head": "Name"},
                      {"id": "s", "head": "Size", "align": "end"}
                    ],
                    "rows": [
                      {"id": "a", "cells": {"n": "a.rs", "s": "12"}},
                      {"id": "b", "cells": {"n": "build.rs", "s": "3"}}
                    ]
                  }
                },
                {
                  "k": "list",
                  "c": [
                    {"k": "item", "p": {"label": "one"}},
                    {"k": "item", "p": {"label": "two", "value": "2"}}
                  ]
                }
              ]
            }
          }
        """#, columns: 40,
      lines: [
        "Build (done)",
        "  ok",
        "Name      Size",
        "a.rs        12",
        "build.rs     3",
        "- one",
        "- two 2",
      ])
  }

  /// Follows the Rust test `charts_and_cites_read_as_text`: line, area and donut charts
  /// with their sparks and labels, a summary, and cited spans.
  @Test
  func `plain reads charts and cites as text`() throws {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "chart",
                  "p": {"kind": "line", "series": [{"value": 0}, {"value": 7}]}
                },
                {
                  "k": "chart",
                  "p": {
                    "kind": "area",
                    "series": [{"values": [0, null, 1], "label": "p50"}, {"values": [1, 0]}]
                  }
                },
                {
                  "k": "chart",
                  "p": {
                    "kind": "donut",
                    "unit": "ms",
                    "series": [{"value": 120, "label": "api"}, {"value": 30}]
                  }
                },
                {
                  "k": "chart",
                  "p": {"kind": "donut", "unit": "%", "series": [{"value": 64}]}
                },
                {"k": "chart", "p": {"kind": "line", "summary": "p50 182 ms"}},
                {
                  "k": "text",
                  "p": {
                    "spans": [
                      {"t": "Rust"},
                      {"t": " ships", "cite": {"href": "https://a.dev"}},
                      {
                        "t": " yearly",
                        "cite": [{"href": "https://b.dev", "n": 1}, {"href": "https://a.dev"}]
                      }
                    ]
                  }
                }
              ]
            }
          }
        """#, columns: 80,
      lines: [
        "▁█",
        "p50 ▁█",
        "█▁",
        "api 120 ms  30 ms",
        "64%",
        "p50 182 ms",
        "Rust ships[2] yearly[1][2]",
      ])
  }

  /// Follows the Rust test `chat_and_work_kinds_read_as_text`: a message with its
  /// reactions, an attachment, a trace, a stacktrace, suggestions and questions.
  @Test
  func `plain reads the chat and work kinds as text`() throws {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "message",
                  "p": {
                    "key": "m",
                    "author": "Cara",
                    "time": "14:02",
                    "avatar": "main.m.avatar",
                    "reactions": [{"text": "👍", "count": 2}, {"text": "🎉", "count": 0}],
                    "status": "Read"
                  },
                  "c": [
                    {"k": "text", "p": {"text": "Shipped"}},
                    {"k": "avatar", "p": {"key": "avatar", "text": "Cara"}}
                  ]
                },
                {"k": "attachment", "p": {"name": "report.pdf"}},
                {
                  "k": "trace",
                  "p": {
                    "title": "Research",
                    "status": "done",
                    "lines": [
                      {
                        "id": "s1",
                        "title": "Searched",
                        "target": "tsp",
                        "status": "done"
                      }
                    ]
                  },
                  "c": [{"k": "text", "p": {"text": "3 hits", "key": "s1"}}]
                },
                {
                  "k": "stacktrace",
                  "p": {
                    "error": {"type": "TypeError", "message": "x is undefined"},
                    "frames": [
                      {"fn": "main", "file": "src/a.ts", "line": 3, "col": 7},
                      {"fn": "", "file": ""}
                    ]
                  }
                },
                {"k": "suggestions", "p": {"items": [{"text": "Explain this"}]}},
                {
                  "k": "questions",
                  "p": {
                    "items": [
                      {
                        "id": "db",
                        "prompt": "Which database?",
                        "choices": ["postgres", {"value": "sqlite", "label": "SQLite"}]
                      }
                    ]
                  }
                }
              ]
            }
          }
        """#, columns: 80,
      lines: [
        "Cara 14:02",
        "  Shipped",
        "  👍 2  🎉",
        "  Read",
        "[attachment: report.pdf]",
        "Research (done)",
        "- Searched tsp (done)",
        "    3 hits",
        "TypeError: x is undefined",
        "  at main (src/a.ts:3:7)",
        "  at <anonymous>",
        "- Explain this",
        "Which database?",
        "  - postgres",
        "  - SQLite",
      ])
  }

  /// Follows the Rust test `docs_read_as_their_source_without_comments`: a doc with a
  /// comment writes its source and no comment.
  @Test
  func `plain reads a doc as its source without its comments`() throws {
    try PlainPort.expect(
      view: ##"""
          {
            "main": {
              "k": "doc",
              "p": {
                "text": "# Plan\nShip it",
                "comments": [{"id": "c1", "quote": "Ship", "note": "when?"}]
              }
            }
          }
        """##, columns: 40,
      lines: ["# Plan", "Ship it"])
  }

  /// Follows the Rust test `doctest plain`: the doctest's bar with its label, and its
  /// text.
  @Test(arguments: [
    PlainPort.Case(
      "progress", columns: 80,
      view: #"{"main": {"k": "progress", "p": {"value": 0.5, "label": "half"}}}"#,
      lines: ["[#####-----] 50% half"]),
    PlainPort.Case(
      "text", columns: 80,
      view: #"{"main": {"k": "text", "p": {"text": "hello"}}}"#,
      lines: ["hello"]),
  ])
  func `plain writes the bar and the text of its doctest`(_ plainCase: PlainPort.Case)
    throws
  {
    try plainCase.expect()
  }

  /// Follows the Rust test `el_blocks_break_lines_and_ansi_loses_escapes`: an el form's
  /// blocks and controls take lines, and an ansi loses its escapes.
  @Test
  func `plain breaks an el's blocks into lines and loses an ansi's escapes`() throws {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "el",
              "p": {"tag": "form"},
              "c": [
                {"k": "el", "p": {"tag": "p", "text": "Which size?"}},
                {
                  "k": "el",
                  "p": {"tag": "label"},
                  "c": [
                    {
                      "k": "el",
                      "p": {
                        "tag": "input",
                        "type": "radio",
                        "name": "size",
                        "value": "s",
                        "checked": true
                      }
                    },
                    {"k": "el", "p": {"tag": "span", "text": "Small"}}
                  ]
                },
                {"k": "el", "p": {"tag": "button", "text": "Create"}}
              ]
            },
            "dock": {"k": "ansi", "p": {"text": "\u001b[1;32mok\u001b[0m done\r\n"}}
          }
        """#, columns: 40,
      lines: ["Which size?", "(*) Small", "[ Create ]", "ok done"])
  }

  /// Follows the Rust test `form_controls_read_as_text`: select, switch, slider, field,
  /// otp, input, date and button controls.
  @Test
  func `plain reads the form controls as text`() throws {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "select",
                  "p": {
                    "label": "Model",
                    "value": "haiku",
                    "options": [{"value": "haiku", "label": "Haiku"}]
                  }
                },
                {"k": "select", "p": {"placeholder": "Pick one"}},
                {"k": "switch", "p": {"label": "Wrap", "on": true}},
                {"k": "switch", "p": {"label": "Follow"}},
                {"k": "slider", "p": {"label": "Opacity", "value": 72, "unit": "%"}},
                {
                  "k": "slider",
                  "p": {"label": "Latency", "value": [200, 1200], "unit": "ms"}
                },
                {
                  "k": "field",
                  "p": {
                    "label": "Name",
                    "required": true,
                    "hint": "Shown to others",
                    "error": "Taken"
                  },
                  "c": [{"k": "input", "p": {"text": "cara"}}]
                },
                {"k": "otp", "p": {"length": 6, "text": "123"}},
                {"k": "otp", "p": {"length": 4, "text": "12", "mask": true}},
                {
                  "k": "calendar",
                  "p": {"value": ["2026-10-19", "2026-10-30"], "range": true}
                },
                {"k": "date", "p": {"placeholder": "Pick a date"}},
                {"k": "menu", "p": {"text": "Release"}},
                {"k": "input", "p": {"text": "hunter2", "secret": true, "reveal": true}}
              ]
            }
          }
        """#, columns: 80,
      lines: [
        "Model: Haiku",
        "Pick one",
        "[x] Wrap",
        "[ ] Follow",
        "Opacity: 72%",
        "Latency: 200–1200 ms",
        "Name *",
        "cara",
        "Taken",
        "123___",
        "••__",
        "2026-10-19 – 2026-10-30",
        "Pick a date",
        "[Release]",
        "•••••••",
      ])
  }

  /// Follows the Rust test `headed_statuses_use_parentheses`: a card, a section, an
  /// overlay, a tool and an agent write their status in parentheses, with the head or
  /// alone.
  @Test(arguments: [
    PlainPort.Case(
      "card-head", columns: 80,
      view: #"{"main": {"k": "card", "p": {"head": "cargo test", "status": "done"}}}"#,
      lines: ["cargo test (done)"]),
    PlainPort.Case(
      "card-bare", columns: 80,
      view: #"{"main": {"k": "card", "p": {"status": "done"}}}"#,
      lines: ["(done)"]),
    PlainPort.Case(
      "section-head", columns: 80,
      view: #"{"main": {"k": "section", "p": {"head": "cargo test", "status": "done"}}}"#,
      lines: ["cargo test (done)"]),
    PlainPort.Case(
      "section-bare", columns: 80,
      view: #"{"main": {"k": "section", "p": {"status": "done"}}}"#,
      lines: ["(done)"]),
    PlainPort.Case(
      "overlay-head", columns: 80,
      view: #"{"main": {"k": "overlay", "p": {"head": "cargo test", "status": "done"}}}"#,
      lines: ["cargo test (done)"]),
    PlainPort.Case(
      "overlay-bare", columns: 80,
      view: #"{"main": {"k": "overlay", "p": {"status": "done"}}}"#,
      lines: ["(done)"]),
    PlainPort.Case(
      "tool", columns: 80,
      view: #"{"main": {"k": "tool", "p": {"name": "cargo test", "status": "done"}}}"#,
      lines: ["cargo test (done)"]),
    PlainPort.Case(
      "agent", columns: 80,
      view: #"{"main": {"k": "agent", "p": {"name": "cargo test", "status": "done"}}}"#,
      lines: ["cargo test (done)"]),
  ])
  func `plain writes a headed status in parentheses`(_ plainCase: PlainPort.Case) throws {
    try plainCase.expect()
  }

  /// Follows the Rust test `meters_inline_pairs_and_blocked_items_read_as_text`: a
  /// meter, inline pairs, and a checklist's states, blocked ones included.
  @Test
  func `plain reads meters, inline pairs and blocked items as text`() throws {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "table",
                  "p": {
                    "cols": [{"id": "usage", "head": "Usage"}],
                    "rows": [{"id": "a", "cells": {"usage": {"meter": {"value": 0.5}}}}]
                  }
                },
                {
                  "k": "kv",
                  "p": {
                    "layout": "inline",
                    "items": [{"k": "branch", "v": "main"}, {"k": "ahead", "v": "2"}]
                  }
                },
                {
                  "k": "checklist",
                  "p": {
                    "phases": [
                      {
                        "items": [
                          {"text": "waiting", "status": "pending"},
                          {"text": "working", "status": "active"},
                          {"text": "stuck", "status": "blocked"},
                          {"text": "finished", "status": "done"},
                          {"text": "removed", "status": "dropped"}
                        ]
                      }
                    ]
                  }
                }
              ]
            }
          }
        """#, columns: 80,
      lines: [
        "Usage",
        "[#####-----] 50%",
        "branch main · ahead 2",
        "  [ ] waiting",
        "  [>] working",
        "  [!] stuck",
        "  [x] finished",
        "  [-] removed",
      ])
  }

  /// Follows the Rust test `navigation_people_and_groups_read_as_text`: breadcrumbs,
  /// tabs, a menubar, a pager, avatars, buttons, an empty state, a date range, a split
  /// and a rule.
  @Test
  func `plain reads navigation, people and groups as text`() throws {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "breadcrumb",
                  "p": {
                    "items": [{"id": "home", "label": "Home"}, {"id": "src", "label": "src"}]
                  }
                },
                {
                  "k": "nav",
                  "p": {
                    "active": "logs",
                    "items": [
                      {"id": "home", "label": "Home"},
                      {
                        "id": "ops",
                        "label": "Ops",
                        "items": [{"id": "logs", "label": "Logs"}]
                      }
                    ]
                  }
                },
                {
                  "k": "menubar",
                  "p": {
                    "menus": [{"id": "file", "label": "File"}, {"id": "edit", "label": "Edit"}]
                  }
                },
                {"k": "pager", "p": {"page": 2, "total": 312, "size": 50}},
                {
                  "k": "avatars",
                  "p": {"items": [{"text": "Ann"}, {"text": "Bo"}], "label": "2 reviewers"}
                },
                {
                  "k": "buttons",
                  "c": [
                    {"k": "button", "p": {"text": "Undo"}},
                    {"k": "button", "p": {"text": "Redo"}}
                  ]
                },
                {
                  "k": "empty",
                  "p": {"title": "No runs", "text": "Start one"},
                  "c": [{"k": "button", "p": {"text": "Run"}}]
                },
                {"k": "skeleton"},
                {
                  "k": "split",
                  "c": [
                    {"k": "text", "p": {"text": "left"}},
                    {"k": "text", "p": {"text": "right"}}
                  ]
                },
                {
                  "k": "carousel",
                  "p": {"index": 1},
                  "c": [
                    {"k": "text", "p": {"text": "one"}},
                    {"k": "text", "p": {"text": "two"}}
                  ]
                },
                {"k": "rule", "p": {"label": "Resumed", "time": "14:02"}}
              ]
            }
          }
        """#, columns: 24,
      lines: [
        "Home › src",
        "Home  [Ops]",
        "File  Edit",
        "Page 2 of 7",
        "Ann, Bo 2 reviewers",
        "[Undo] [Redo]",
        "No runs",
        "Start one",
        "[Run]",
        "left",
        "right",
        "two",
        "--- Resumed · 14:02 ---",
      ])
  }

  /// Follows the Rust test `panels_buttons_stats_and_rich_cells_read_as_text`: a card
  /// with a slot, stats, a table with rich cells and an empty table, and an overlay
  /// with a foot.
  @Test
  func `plain reads panels, buttons, stats and rich cells as text`() throws {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "card",
                  "p": {
                    "key": "jobs",
                    "head": "Jobs",
                    "meta": "3 running",
                    "end": "main.jobs.end"
                  },
                  "c": [
                    {
                      "k": "stats",
                      "p": {
                        "items": [
                          {"label": "Queued", "value": "4", "sub": "2 new"},
                          {"label": "Failed", "value": "1"}
                        ]
                      }
                    },
                    {
                      "k": "button",
                      "p": {"key": "end", "text": "Refresh", "keys": ["r"]}
                    }
                  ]
                },
                {
                  "k": "table",
                  "p": {
                    "cols": [
                      {"id": "n", "head": "Name"},
                      {"id": "s", "head": "State"},
                      {"id": "a", "head": "Act", "align": "end"},
                      {"id": "t", "head": "Load"}
                    ],
                    "rows": [
                      {
                        "id": "a",
                        "cells": {
                          "t": {"spark": {"values": [0, 1, 2], "min": 0, "max": 2}},
                          "n": {"text": "api", "dot": "success"},
                          "s": {"badge": {"text": "live"}},
                          "a": {"button": {"text": "Approve", "act": "approve"}}
                        }
                      }
                    ]
                  }
                },
                {
                  "k": "table",
                  "p": {"cols": [{"id": "n", "head": "Name"}], "empty": "No jobs"}
                },
                {
                  "k": "overlay",
                  "p": {"key": "o", "head": "Delete?", "foot": "main.o.foot"},
                  "c": [{"k": "button", "p": {"key": "foot", "text": "Delete"}}]
                }
              ]
            }
          }
        """#, columns: 80,
      lines: [
        "Jobs  3 running  [Refresh]",
        "  Queued: 4 (2 new)  ·  Failed: 1",
        "Name  State         Act  Load",
        "api   [live]  [Approve]  ▁▅█",
        "Name",
        "No jobs",
        "Delete?",
        "  [Delete]",
      ])
  }

  /// Follows the Rust test `shell_presentations_leave_success_unmarked`: the line of a
  /// successful command has no `×` or `✓`, and the line of a failed one, written in two
  /// syntax segments, has one `×`, ahead of the command.
  @Test
  func
    `plain leaves a successful shell presentation unmarked and marks a failed one once`()
    throws
  {
    let output = try PlainPort.text(
      // swiftlint:disable no_print
      #"""
        {
          "main": {
            "k": "shell",
            "p": {
              "presentation": {
                "preferences": {"view": "pseudo"},
                "rows": [
                  {
                    "id": "ok",
                    "depth": 0,
                    "node": "0:0:1",
                    "state": "ok",
                    "segments": [{"text": "print(\"ready\")\n"}],
                    "effects": [],
                    "annotations": [
                      {
                        "name": "result",
                        "value": "ready",
                        "node": "0:0:1",
                        "scopeId": "global:0",
                        "setterSeq": 1
                      }
                    ],
                    "meta": "8ms"
                  },
                  {
                    "id": "bad",
                    "depth": 1,
                    "node": "0:0:0",
                    "state": "fail",
                    "segments": [
                      {
                        "text": "fal",
                        "node": "0:0:3",
                        "executionNode": "0:0:2",
                        "state": "fail"
                      },
                      {
                        "text": "se",
                        "node": "0:0:4",
                        "executionNode": "0:0:2",
                        "state": "fail"
                      }
                    ],
                    "effects": [],
                    "meta": "exit 1"
                  }
                ],
                "original": [],
                "watches": [
                  {
                    "name": "result",
                    "value": "ready",
                    "node": "0:0:1",
                    "scopeId": "global:0",
                    "setterSeq": 1
                  }
                ],
                "output": "",
                "timeline": {"length": 0, "cursor": 0, "elapsedNs": 0, "durationNs": 0}
              }
            }
          }
        }
      """#, columns: 80)
    // swiftlint:enable no_print
    let lines = output.split(separator: "\n", omittingEmptySubsequences: true)
    // swiftlint:disable:next no_print
    let succeeded = try #require(lines.first { $0.contains("print(") })
    #expect(!succeeded.contains { $0 == "×" || $0 == "✓" })
    let failed = try #require(lines.first { $0.contains("false") })
    #expect(
      failed.filter { $0 == "×" }.count == 1, "one failure mark across both segments")
    let tokens = failed.split { $0.isWhitespace }
    #expect(tokens.first.map(String.init) == "×")
    #expect(
      tokens.dropFirst().first.map(String.init) == "false",
      "the mark precedes its command")
  }
}
