import TernCore
import TernWire
import Testing

/// What the Python SDK's tests of `plain` assert, for the views they build, given as the
/// wire's nodes.
struct PlainPythonPortTests {
  /// Follows the Python test `test_plain_covers_the_wave_two_kinds`: the second wave of
  /// kinds in one view, and a marker rule with an end slot.
  ///
  /// Python's text differs from Rust's in the case "wave two": Python joins a nav's items
  /// with ` | `, Rust with two spaces. `plain` follows Rust, so the test holds Rust's
  /// text.
  @Test(arguments: [
    PlainPort.Case(
      "wave two", columns: 80,
      // swiftlint:disable no_print
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "select",
                  "p": {
                    "options": ["opus", {"value": "haiku", "label": "Haiku 4.5"}],
                    "value": "haiku",
                    "label": "Model"
                  }
                },
                {"k": "switch", "p": {"label": "Wrap", "on": true}},
                {"k": "slider", "p": {"value": 72, "label": "Opacity", "unit": "%"}},
                {"k": "slider", "p": {"value": [200, 1200], "unit": "ms"}},
                {
                  "k": "field",
                  "p": {
                    "label": "Name",
                    "required": true,
                    "error": "Taken",
                    "hint": "Unique"
                  },
                  "c": [{"k": "input", "p": {"text": "ann"}}]
                },
                {"k": "otp", "p": {"text": "12", "length": 4, "mask": true}},
                {
                  "k": "buttons",
                  "c": [
                    {"k": "button", "p": {"text": "Undo"}},
                    {"k": "button", "p": {"text": "Redo"}}
                  ]
                },
                {
                  "k": "avatars",
                  "p": {"items": [{"text": "Ann"}, {"text": "Bo"}], "label": "reviewers"}
                },
                {
                  "k": "breadcrumb",
                  "p": {"items": [{"id": "r", "label": "repo"}, {"id": "s", "label": "src"}]}
                },
                {"k": "pager", "p": {"page": 2, "total": 30, "size": 12}},
                {
                  "k": "empty",
                  "p": {"title": "No runs", "text": "Start one"},
                  "c": [{"k": "button", "p": {"text": "Retry"}}]
                },
                {"k": "skeleton"},
                {
                  "k": "calendar",
                  "p": {"value": ["2026-10-01", "2026-10-07"], "range": true}
                },
                {"k": "date", "p": {"placeholder": "Pick a date"}},
                {"k": "menu", "p": {"items": [], "text": "Release"}},
                {
                  "k": "menubar",
                  "p": {
                    "menus": [
                      {"id": "file", "label": "File", "items": []},
                      {"id": "edit", "items": []}
                    ]
                  }
                },
                {
                  "k": "nav",
                  "p": {
                    "items": [
                      {"id": "a", "label": "Home"},
                      {"id": "b", "label": "Docs", "items": [{"id": "api"}]}
                    ],
                    "active": "api"
                  }
                },
                {
                  "k": "carousel",
                  "p": {"index": 5},
                  "c": [
                    {"k": "text", "p": {"text": "one"}},
                    {"k": "text", "p": {"text": "two"}}
                  ]
                },
                {
                  "k": "message",
                  "p": {
                    "key": "m",
                    "author": "Ann",
                    "time": "14:02",
                    "avatar": "main.m.avatar",
                    "reactions": [{"text": "👍", "count": 2}, {"text": "🎉", "count": 0}],
                    "status": "Read"
                  },
                  "c": [
                    {"k": "md", "p": {"text": "hi"}},
                    {"k": "avatar", "p": {"key": "avatar", "text": "Ann"}}
                  ]
                },
                {"k": "attachment", "p": {"name": "plan.pdf"}},
                {
                  "k": "trace",
                  "p": {
                    "title": "Worked",
                    "status": "done",
                    "lines": [
                      {
                        "id": "s1",
                        "title": "Searched",
                        "target": "tern",
                        "status": "done"
                      },
                      {"title": "Read"}
                    ]
                  },
                  "c": [
                    {"k": "text", "p": {"text": "3 hits", "key": "s1"}},
                    {"k": "text", "p": {"text": "tail"}}
                  ]
                },
                {
                  "k": "stacktrace",
                  "p": {
                    "frames": [{"fn": "main", "file": "a.py", "line": 3, "col": 5}, {"file": ""}],
                    "error": {"type": "KeyError", "message": "'x'"}
                  }
                },
                {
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
                },
                {"k": "suggestions", "p": {"items": [{"text": "Fix tests"}]}},
                {
                  "k": "questions",
                  "p": {
                    "items": [
                      {
                        "id": "size",
                        "prompt": "Which size?",
                        "choices": ["s", {"value": "m", "label": "Medium"}]
                      }
                    ]
                  }
                },
                {
                  "k": "text",
                  "p": {
                    "spans": [
                      {"t": "CI fails", "cite": {"href": "https://a"}},
                      {"t": " and "},
                      {
                        "t": "drifts",
                        "cite": [{"href": "https://b", "n": 1}, {"href": "https://a"}]
                      }
                    ]
                  }
                },
                {"k": "input", "p": {"text": "hunter2", "secret": true}},
                {"k": "chart", "p": {"kind": "line", "series": [1, null, 3]}},
                {
                  "k": "chart",
                  "p": {
                    "kind": "donut",
                    "series": [{"value": 3, "label": "ok"}, {"value": 1.0, "label": "err"}],
                    "unit": "%"
                  }
                },
                {
                  "k": "chart",
                  "p": {"kind": "area", "series": [1, 2], "summary": "p50 12 ms"}
                }
              ]
            }
          }
        """#,
      // swiftlint:enable no_print
      lines: [
        "Model: Haiku 4.5",
        "[x] Wrap",
        "Opacity: 72%",
        "200–1200 ms",
        "Name *",
        "ann",
        "Taken",
        "••__",
        "[Undo] [Redo]",
        "Ann, Bo reviewers",
        "repo › src",
        "Page 2 of 3",
        "No runs",
        "Start one",
        "[Retry]",
        "2026-10-01 – 2026-10-07",
        "Pick a date",
        "[Release]",
        "File  edit",
        "Home  [Docs]",
        "two",
        "Ann 14:02",
        "  hi",
        "  👍 2  🎉",
        "  Read",
        "[attachment: plan.pdf]",
        "Worked (done)",
        "- Searched tern (done)",
        "    3 hits",
        "- Read",
        "tail",
        "KeyError: 'x'",
        "  at main (a.py:3:5)",
        "  at <anonymous>",
        // swiftlint:disable:next no_print
        "print(\"ready\")  ‹result = ready›  8ms",
        "×   false  exit 1",
        "- Fix tests",
        "Which size?",
        "  - s",
        "  - Medium",
        "CI fails[2] and drifts[1][2]",
        "•••••••",
        "▁█",
        "ok 3%  err 1%",
        "p50 12 ms",
      ]),
    PlainPort.Case(
      "marker", columns: 24,
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "rule",
                  "p": {
                    "key": "r",
                    "label": "Checkpoint",
                    "variant": "pin",
                    "time": "14:02",
                    "end": "main.r.end"
                  },
                  "c": [{"k": "button", "p": {"key": "end", "text": "Restore"}}]
                }
              ]
            }
          }
        """#,
      lines: ["-- Checkpoint · 14:02 --"]),
  ])
  func `plain covers the second wave of kinds as the Python SDK's test does`(
    _ plainCase: PlainPort.Case
  ) throws {
    try plainCase.expect()
  }

  /// Follows the Python test `test_plain_fallbacks_for_new_kinds_and_cells`: a card
  /// with its end slot, a selectable table's rows and rich cells.
  ///
  /// Python's text differs from Rust's in its case: Python marks the selected row of a
  /// selectable table with `>` and writes a dot cell as `●` before its text, so its
  /// header is indented by the mark; Rust marks no row and writes the dot cell's text
  /// alone. `plain` follows Rust, so the test holds Rust's text.
  @Test
  func
    `plain writes the Python SDK's card with a slot, a selectable table and rich cells`()
    throws
  {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "card",
                  "p": {"key": "c", "head": "Jobs", "meta": "prod", "end": "main.c.end"},
                  "c": [
                    {
                      "k": "stats",
                      "p": {
                        "items": [
                          {"label": "Runs", "value": "12", "sub": "today"},
                          {"label": "Failed", "value": "1"}
                        ]
                      }
                    },
                    {
                      "k": "table",
                      "p": {
                        "cols": [
                          {"id": "n", "head": "Name"},
                          {"id": "s"},
                          {"id": "v"},
                          {"id": "a"}
                        ],
                        "rows": [
                          {
                            "id": "r1",
                            "cells": {
                              "n": {"text": "api", "dot": "success"},
                              "s": {"spark": {"values": [0, 1]}},
                              "v": {"badge": {"text": "v2"}},
                              "a": {"button": {"text": "Approve", "act": "approve"}}
                            }
                          }
                        ],
                        "selected": "r1"
                      }
                    },
                    {
                      "k": "table",
                      "p": {
                        "cols": [{"id": "n", "head": "Name"}],
                        "rows": [],
                        "empty": "No runs"
                      }
                    },
                    {"k": "button", "p": {"key": "end", "text": "Refresh"}}
                  ]
                }
              ]
            }
          }
        """#, columns: 80,
      lines: [
        "Jobs  prod  [Refresh]",
        "  Runs: 12 (today)  ·  Failed: 1",
        "  Name",
        "  api   ▁█  [v2]  [Approve]",
        "  Name",
        "  No runs",
      ])
  }

  /// Follows the Python test `test_doc_falls_back_to_its_source_without_comments`: a
  /// doc's source without its comment.
  @Test
  func
    `plain writes a doc's source with its comments left out as the Python test has it`()
    throws
  {
    try PlainPort.expect(
      view: ##"""
          {
            "main": {
              "k": "doc",
              "p": {
                "text": "# Plan\n\nShip it",
                "comments": [{"id": "c1", "quote": "Ship", "at": 8, "note": "when?"}]
              }
            }
          }
        """##, columns: 80,
      lines: ["# Plan", "", "Ship it"])
  }

  /// Follows the Python test `test_plain_layout_kinds`: the layout kinds in 20 columns.
  ///
  /// Python's text differs from Rust's in its case: Python puts two spaces between a list
  /// item's label and its value (`- one  1`), Rust one. `plain` follows Rust, so the test
  /// holds Rust's text.
  @Test
  func `plain writes the Python SDK's layout kinds in 20 columns`() throws {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "card",
                  "p": {"head": "Deploy", "status": "running"},
                  "c": [
                    {"k": "md", "p": {"text": "body\nmore"}},
                    {"k": "progress", "p": {"value": 0.25, "label": "uploading"}}
                  ]
                },
                {
                  "k": "row",
                  "c": [
                    {"k": "badge", "p": {"text": "v2"}},
                    {"k": "text", "p": {"spans": [{"t": "ok", "s": "success"}]}},
                    {"k": "kbd", "p": {"keys": ["cmd", "k"]}}
                  ]
                },
                {
                  "k": "kv",
                  "p": {
                    "items": [{"k": "service", "v": "api"}, {"k": "region", "v": "eu-west-1"}]
                  }
                },
                {"k": "rule", "p": {"label": "log"}},
                {"k": "ansi", "p": {"text": "\u001b[31mred\u001b[0m"}},
                {
                  "k": "list",
                  "c": [
                    {"k": "item", "p": {"label": "one", "value": "1"}},
                    {"k": "item", "p": {"label": "two"}}
                  ]
                },
                {"k": "meter", "p": {"value": 0.5, "label": "50%", "total": "200K"}},
                {"k": "spinner", "p": {"label": "Waiting"}}
              ]
            }
          }
        """#, columns: 20,
      lines: [
        "Deploy (running)",
        "  body",
        "  more",
        "  [###-------] 25% uploading",
        "[v2] ok cmd+k",
        "service  api",
        "region   eu-west-1",
        "------- log -------",
        "red",
        "- one 1",
        "- two",
        "[#####-----] 50% 50% 200K",
        "Waiting",
      ])
  }

  /// Follows the Python test `test_plain_tables_align_columns`: a table's columns and
  /// an el table's.
  @Test(arguments: [
    PlainPort.Case(
      "table", columns: 80,
      view: #"""
          {
            "main": {
              "k": "table",
              "p": {
                "cols": [
                  {"id": "n", "head": "Name"},
                  {"id": "s", "head": "Size", "align": "end"}
                ],
                "rows": [
                  {"id": "a", "cells": {"n": "Cargo.toml", "s": "2.1K"}},
                  {"id": "b", "cells": {"n": "x", "s": "14K"}}
                ]
              }
            }
          }
        """#,
      lines: ["Name        Size", "Cargo.toml  2.1K", "x            14K"]),
    PlainPort.Case(
      "el table", columns: 80,
      view: #"""
          {
            "main": {
              "k": "el",
              "p": {"tag": "table"},
              "c": [
                {
                  "k": "el",
                  "p": {"tag": "tr"},
                  "c": [
                    {"k": "el", "p": {"tag": "td", "text": "Cargo.toml"}},
                    {"k": "el", "p": {"tag": "td", "text": "2.1K"}}
                  ]
                },
                {
                  "k": "el",
                  "p": {"tag": "tr"},
                  "c": [
                    {"k": "el", "p": {"tag": "td", "text": "README.md"}},
                    {"k": "el", "p": {"tag": "td", "text": "14K"}}
                  ]
                }
              ]
            }
          }
        """#,
      lines: ["Cargo.toml  2.1K", "README.md   14K"]),
  ])
  func `plain aligns the columns of a table and of an el table as the Python test does`(
    _ plainCase: PlainPort.Case
  ) throws {
    try plainCase.expect()
  }

  /// Follows the Python test `test_plain_el_blocks_and_controls`: an el form's controls
  /// and a ul.
  ///
  /// Python's text differs from Rust's in the cases "form" (Python joins an el form's
  /// inline controls on one line, `( ) Small (*) Large [ Create ]`, Rust writes each on a
  /// line of its own) and "list" (Python writes a `ul`'s items without an indent, Rust
  /// indents them by two). `plain` follows Rust, so the test holds Rust's text.
  @Test(arguments: [
    PlainPort.Case(
      "form", columns: 80,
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
                      "p": {"tag": "input", "type": "radio", "name": "size", "value": "s"}
                    },
                    {"k": "el", "p": {"tag": "span", "text": "Small"}}
                  ]
                },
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
                        "value": "l",
                        "checked": true
                      }
                    },
                    {"k": "el", "p": {"tag": "span", "text": "Large"}}
                  ]
                },
                {"k": "el", "p": {"tag": "button", "text": "Create"}}
              ]
            }
          }
        """#,
      lines: ["Which size?", "( ) Small", "(*) Large", "[ Create ]"]),
    PlainPort.Case(
      "list", columns: 80,
      view: #"""
          {
            "main": {
              "k": "el",
              "p": {"tag": "ul"},
              "c": [
                {"k": "el", "p": {"tag": "li", "text": "a"}},
                {"k": "el", "p": {"tag": "li", "text": "b"}}
              ]
            }
          }
        """#,
      lines: ["  - a", "  - b"]),
  ])
  func `plain writes an el form's controls and a ul as the Python test does`(
    _ plainCase: PlainPort.Case
  ) throws {
    try plainCase.expect()
  }
}
