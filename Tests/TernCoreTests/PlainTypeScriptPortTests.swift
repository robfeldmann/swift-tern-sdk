import TernCore
import TernWire
import Testing

/// What the TypeScript SDK's tests of `plain` assert, for the views they build, given as
/// the wire's nodes.
struct PlainTypeScriptPortTests {
  /// Follows the TypeScript test `plain > el children dispatch native kinds through the
  /// fallback renderer`: an el holding a bar and a spinner.
  ///
  /// TypeScript's text differs from Rust's in its case: TypeScript's bar is 20 cells
  /// wide, Rust's 10. `plain` follows Rust, so the test holds Rust's text.
  @Test
  func `plain writes an el's native children through the same renderer`() throws {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "el",
              "p": {"tag": "div"},
              "c": [
                {"k": "progress", "p": {"value": 0.5}},
                {"k": "spinner", "p": {"label": "Working"}}
              ]
            }
          }
        """#, columns: 80,
      lines: ["[#####-----] 50%", "Working"])
  }

  /// Follows the TypeScript test `plain > cards, rows, kv, tables, progress and lists
  /// read as text`: a card, a row, a kv, a table, a bar and a list.
  ///
  /// TypeScript's text differs from Rust's in its case: TypeScript's bar is 20 cells wide
  /// (Rust's 10), puts two spaces between an item's label and its details (`- one
  /// first`, Rust one) and writes a duration as `1m 05s` (Rust `1m 5s`). `plain` follows
  /// Rust, so the test holds Rust's text.
  @Test
  func
    `plain reads the TypeScript SDK's cards, rows, kv, tables, bars and lists as text`()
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
                  "p": {"head": "Deploy", "status": "done"},
                  "c": [
                    {
                      "k": "kv",
                      "p": {
                        "items": [
                          {"k": "service", "v": "api"},
                          {"k": "region", "v": "eu-west-1"}
                        ]
                      }
                    },
                    {"k": "progress", "p": {"value": 0.5, "label": "uploading"}}
                  ]
                },
                {
                  "k": "row",
                  "c": [
                    {"k": "badge", "p": {"text": "v2"}},
                    {"k": "text", "p": {"text": "ready"}}
                  ]
                },
                {
                  "k": "table",
                  "p": {
                    "cols": [
                      {"id": "n", "head": "Name"},
                      {"id": "s", "head": "Size", "align": "end"}
                    ],
                    "rows": [
                      {"id": "a", "cells": {"n": "Cargo.toml", "s": "2.1K"}},
                      {"id": "b", "cells": {"n": "build.rs", "s": "312"}}
                    ]
                  }
                },
                {
                  "k": "list",
                  "c": [{"k": "item", "p": {"label": "one", "detail": "first"}}]
                },
                {"k": "spinner", "p": {"label": "Waiting"}},
                {"k": "elapsed", "p": {"age": 65000}}
              ]
            }
          }
        """#, columns: 80,
      lines: [
        "Deploy (done)",
        "  service  api",
        "  region   eu-west-1",
        "  [#####-----] 50% uploading",
        "[v2] ready",
        "Name        Size",
        "Cargo.toml  2.1K",
        "build.rs     312",
        "- one first",
        "Waiting",
        "1m 5s",
      ])
  }

  /// Follows the TypeScript test `plain > el block tags take lines of their own, inline
  /// tags join them`: an el form's block and inline tags.
  ///
  /// TypeScript's text differs from Rust's in its case: TypeScript writes a `ul`'s items
  /// without an indent, Rust indents them by two. `plain` follows Rust, so the test holds
  /// Rust's text.
  @Test
  func `plain gives an el's block tags their own lines and joins its inline tags`() throws
  {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "el",
              "p": {"tag": "form"},
              "c": [
                {
                  "k": "el",
                  "p": {"tag": "p", "text": "Which "},
                  "c": [
                    {"k": "el", "p": {"tag": "strong", "text": "size"}},
                    {"k": "el", "p": {"tag": "span", "text": "?"}}
                  ]
                },
                {
                  "k": "el",
                  "p": {"tag": "label"},
                  "c": [
                    {"k": "el", "p": {"tag": "input", "type": "radio", "checked": true}},
                    {"k": "el", "p": {"tag": "span", "text": "Large"}}
                  ]
                },
                {
                  "k": "el",
                  "p": {"tag": "ul"},
                  "c": [
                    {"k": "el", "p": {"tag": "li", "text": "one"}},
                    {"k": "el", "p": {"tag": "li", "text": "two"}}
                  ]
                },
                {"k": "el", "p": {"tag": "button", "text": "Create"}}
              ]
            }
          }
        """#, columns: 80,
      lines: ["Which size ?", "(*) Large", "  - one", "  - two", "[ Create ]"])
  }

  /// Follows the TypeScript test `plain > ansi escapes are stripped`: an ansi text
  /// loses its escapes and a carriage return.
  @Test
  func `plain strips an ansi's escapes and its carriage return`() throws {
    try PlainPort.expect(
      view: #"{"main": {"k": "ansi", "p": {"text": "\u001b[31mred\u001b[0m\r\nnext"}}}"#,
      columns: 80,
      lines: ["red", "next"])
  }

  /// Follows the TypeScript test `panels, buttons and rich tables > stats and rich
  /// table cells have plain fallbacks`: stats, rich table cells and an empty table.
  ///
  /// TypeScript's text differs from Rust's in the case "cells": TypeScript writes a dot
  /// cell as `●` before its text and a badge cell without brackets (`new`), Rust writes
  /// the dot cell's text alone and the badge as `[new]`. `plain` follows Rust, so the
  /// test holds Rust's text.
  @Test(arguments: [
    PlainPort.Case(
      "stats", columns: 80,
      view: #"""
          {
            "main": {
              "k": "stats",
              "p": {
                "items": [
                  {"label": "Builds", "value": "42", "sub": "+3"},
                  {"label": "Failed", "value": "2"}
                ]
              }
            }
          }
        """#,
      lines: ["Builds: 42 (+3)  ·  Failed: 2"]),
    PlainPort.Case(
      "cells", columns: 80,
      view: #"""
          {
            "main": {
              "k": "table",
              "p": {
                "cols": [{"id": "s"}, {"id": "b"}, {"id": "x"}, {"id": "k"}],
                "rows": [
                  {
                    "id": "r",
                    "cells": {
                      "s": {"text": "ok", "dot": "success"},
                      "b": {"badge": {"text": "new"}},
                      "x": {"button": {"text": "Approve", "act": "approve"}},
                      "k": {"spark": {"values": [0, 7]}}
                    }
                  }
                ]
              }
            }
          }
        """#,
      lines: ["ok  [new]  [Approve]  ▁█"]),
    PlainPort.Case(
      "empty", columns: 80,
      view: #"""
          {
            "main": {
              "k": "table",
              "p": {"cols": [{"id": "a", "head": "A"}], "empty": "No jobs"}
            }
          }
        """#,
      lines: ["A", "No jobs"]),
  ])
  func `plain writes stats and rich table cells as text as the TypeScript test has them`(
    _ plainCase: PlainPort.Case
  ) throws {
    try plainCase.expect()
  }

  /// Follows the TypeScript test `controls, chat and work kinds > new kinds have plain
  /// fallbacks`: each new kind, one case each.
  ///
  /// TypeScript's text differs from Rust's in the cases "nav" (TypeScript joins a nav's
  /// items with ` | `, Rust with two spaces) and "rule" (TypeScript's rule is at most 40
  /// columns wide, so at 80 its dashes round the label are fewer than Rust's, which spans
  /// the width up to 80). `plain` follows Rust, so the test holds Rust's text.
  @Test(arguments: [
    PlainPort.Case(
      "select", columns: 80,
      view: #"""
          {
            "main": {
              "k": "select",
              "p": {
                "label": "Model",
                "value": "opus",
                "options": ["haiku", {"value": "opus", "label": "Opus 4"}]
              }
            }
          }
        """#,
      lines: ["Model: Opus 4"]),
    PlainPort.Case(
      "select placeholder", columns: 80,
      view: #"{"main": {"k": "select", "p": {"placeholder": "Pick one"}}}"#,
      lines: ["Pick one"]),
    PlainPort.Case(
      "switch", columns: 80,
      view: #"{"main": {"k": "switch", "p": {"on": true, "label": "Wrap"}}}"#,
      lines: ["[x] Wrap"]),
    PlainPort.Case(
      "slider", columns: 80,
      view: #"""
          {"main": {"k": "slider", "p": {"label": "Opacity", "value": 72, "unit": "%"}}}
        """#,
      lines: ["Opacity: 72%"]),
    PlainPort.Case(
      "slider range", columns: 80,
      view: #"{"main": {"k": "slider", "p": {"value": [2, 8], "unit": "px"}}}"#,
      lines: ["2–8 px"]),
    PlainPort.Case(
      "field", columns: 80,
      view: #"""
          {
            "main": {
              "k": "field",
              "p": {
                "label": "Name",
                "required": true,
                "error": "Required",
                "hint": "Your name"
              },
              "c": [{"k": "input", "p": {"text": "x"}}]
            }
          }
        """#,
      lines: ["Name *", "x", "Required"]),
    PlainPort.Case(
      "otp", columns: 80,
      view: #"{"main": {"k": "otp", "p": {"text": "12", "length": 4}}}"#,
      lines: ["12__"]),
    PlainPort.Case(
      "otp masked", columns: 80,
      view: #"{"main": {"k": "otp", "p": {"text": "12", "length": 4, "mask": true}}}"#,
      lines: ["••__"]),
    PlainPort.Case(
      "buttons", columns: 80,
      view: #"""
          {
            "main": {
              "k": "buttons",
              "c": [
                {"k": "button", "p": {"text": "Undo"}},
                {"k": "button", "p": {"text": "Redo"}}
              ]
            }
          }
        """#,
      lines: ["[Undo] [Redo]"]),
    PlainPort.Case(
      "avatar", columns: 80,
      view: #"{"main": {"k": "avatar", "p": {"text": "Ana"}}}"#,
      lines: ["Ana"]),
    PlainPort.Case(
      "avatars", columns: 80,
      view: #"""
          {
            "main": {
              "k": "avatars",
              "p": {"items": [{"text": "Ana"}, {"text": "Ben"}], "label": "reviewing"}
            }
          }
        """#,
      lines: ["Ana, Ben reviewing"]),
    PlainPort.Case(
      "breadcrumb", columns: 80,
      view: #"""
          {
            "main": {
              "k": "breadcrumb",
              "p": {"items": [{"id": "home", "label": "Home"}, {"id": "docs"}]}
            }
          }
        """#,
      lines: ["Home › docs"]),
    PlainPort.Case(
      "breadcrumb path", columns: 80,
      view: #"""
          {
            "main": {
              "k": "breadcrumb",
              "p": {"variant": "path", "items": [{"id": "src"}, {"id": 7}]}
            }
          }
        """#,
      lines: ["src / 7"]),
    PlainPort.Case(
      "pager", columns: 80,
      view: #"{"main": {"k": "pager", "p": {"page": 2, "total": 312, "size": 50}}}"#,
      lines: ["Page 2 of 7"]),
    PlainPort.Case(
      "pager alone", columns: 80,
      view: #"{"main": {"k": "pager", "p": {"page": 3}}}"#,
      lines: ["Page 3"]),
    PlainPort.Case(
      "empty", columns: 80,
      view: #"""
          {
            "main": {
              "k": "empty",
              "p": {"title": "No jobs", "text": "Start one"},
              "c": [{"k": "button", "p": {"text": "New"}}]
            }
          }
        """#,
      lines: ["No jobs", "Start one", "[New]"]),
    PlainPort.Case(
      "skeleton", columns: 80,
      view: #"{"main": {"k": "skeleton", "p": {"shape": "rows"}}}"#,
      lines: []),
    PlainPort.Case(
      "calendar range", columns: 80,
      view: #"""
          {
            "main": {
              "k": "calendar",
              "p": {"range": true, "value": ["2026-10-19", "2026-10-30"]}
            }
          }
        """#,
      lines: ["2026-10-19 – 2026-10-30"]),
    PlainPort.Case(
      "date placeholder", columns: 80,
      view:
        #"{"main": {"k": "date", "p": {"range": true, "placeholder": "Pick dates"}}}"#,
      lines: ["Pick dates"]),
    PlainPort.Case(
      "calendar range waiting", columns: 80,
      view: #"""
          {
            "main": {"k": "calendar", "p": {"range": true, "value": ["2026-10-19", null]}}
          }
        """#,
      lines: ["2026-10-19"]),
    PlainPort.Case(
      "menu", columns: 80,
      view: #"{"main": {"k": "menu", "p": {"text": "Sort", "items": ["name"]}}}"#,
      lines: ["[Sort]"]),
    PlainPort.Case(
      "menubar", columns: 80,
      view: #"""
          {
            "main": {
              "k": "menubar",
              "p": {
                "menus": [
                  {"id": "file", "label": "File", "items": []},
                  {"id": "edit", "items": []}
                ]
              }
            }
          }
        """#,
      lines: ["File  edit"]),
    PlainPort.Case(
      "nav", columns: 80,
      view: #"""
          {
            "main": {
              "k": "nav",
              "p": {
                "active": "b",
                "items": [{"id": "a", "label": "Home"}, {"id": "more", "items": [{"id": "b"}]}]
              }
            }
          }
        """#,
      lines: ["Home  [more]"]),
    PlainPort.Case(
      "split", columns: 80,
      view: #"""
          {
            "main": {
              "k": "split",
              "c": [
                {"k": "text", "p": {"text": "left"}},
                {"k": "text", "p": {"text": "right"}}
              ]
            }
          }
        """#,
      lines: ["left", "right"]),
    PlainPort.Case(
      "scroll", columns: 80,
      view: #"""
          {
            "main": {
              "k": "scroll",
              "p": {"stick": "end"},
              "c": [{"k": "text", "p": {"text": "log"}}]
            }
          }
        """#,
      lines: ["log"]),
    PlainPort.Case(
      "carousel", columns: 80,
      view: #"""
          {
            "main": {
              "k": "carousel",
              "p": {"index": 1},
              "c": [{"k": "text", "p": {"text": "one"}}, {"k": "text", "p": {"text": "two"}}]
            }
          }
        """#,
      lines: ["two"]),
    PlainPort.Case(
      "message", columns: 80,
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "message",
                  "p": {
                    "key": "m",
                    "author": "Ana",
                    "time": "14:02",
                    "avatar": "main.m.avatar",
                    "reactions": [{"text": "👍", "count": 2}, {"text": "🎉"}],
                    "status": "Read 14:03"
                  },
                  "c": [
                    {"k": "md", "p": {"text": "Ship it"}},
                    {"k": "avatar", "p": {"key": "avatar", "text": "Ana"}}
                  ]
                }
              ]
            }
          }
        """#,
      lines: ["Ana 14:02", "  Ship it", "  👍 2  🎉", "  Read 14:03"]),
    PlainPort.Case(
      "attachment", columns: 80,
      view: #"""
          {
            "main": {"k": "attachment", "p": {"name": "report.pdf", "state": "uploading"}}
          }
        """#,
      lines: ["[attachment: report.pdf]"]),
    PlainPort.Case(
      "trace", columns: 80,
      view: #"""
          {
            "main": {
              "k": "trace",
              "p": {
                "title": "Fixing",
                "status": "running",
                "lines": [
                  {"id": "diff", "title": "Ran", "target": "git diff", "status": "done"},
                  {"title": "Searching", "status": "running"}
                ]
              },
              "c": [
                {"k": "text", "p": {"text": "Lockfile out of date"}},
                {"k": "text", "p": {"text": "2 files changed", "key": "diff"}}
              ]
            }
          }
        """#,
      lines: [
        "Fixing (running)",
        "- Ran git diff (done)",
        "    2 files changed",
        "- Searching (running)",
        "Lockfile out of date",
      ]),
    PlainPort.Case(
      "stacktrace", columns: 80,
      view: #"""
          {
            "main": {
              "k": "stacktrace",
              "p": {
                "error": {"type": "TypeError", "message": "x is undefined"},
                "frames": [{"fn": "run", "file": "src/a.ts", "line": 3, "col": 7}, {"app": false}]
              }
            }
          }
        """#,
      lines: ["TypeError: x is undefined", "  at run (src/a.ts:3:7)", "  at <anonymous>"]),
    PlainPort.Case(
      "shell", columns: 80,
      // swiftlint:disable no_print
      view: #"""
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
        """#,
      // swiftlint:enable no_print
      // swiftlint:disable:next no_print
      lines: ["print(\"ready\")  ‹result = ready›  8ms", "×   false  exit 1"]),
    PlainPort.Case(
      "suggestions", columns: 80,
      view: #"""
          {
            "main": {"k": "suggestions", "p": {"items": [{"text": "Explain"}, {"text": "Fix"}]}}
          }
        """#,
      lines: ["- Explain", "- Fix"]),
    PlainPort.Case(
      "questions", columns: 80,
      view: #"""
          {
            "main": {
              "k": "questions",
              "p": {
                "items": [
                  {
                    "id": "size",
                    "prompt": "Which size?",
                    "choices": ["S", {"value": "l", "label": "Large"}]
                  }
                ]
              }
            }
          }
        """#,
      lines: ["Which size?", "  - S", "  - Large"]),
    PlainPort.Case(
      "secret input", columns: 80,
      view: #"{"main": {"k": "input", "p": {"text": "hunter2", "secret": true}}}"#,
      lines: ["•••••••"]),
    PlainPort.Case(
      "rule", columns: 80,
      view: #"{"main": {"k": "rule", "p": {"label": "Checkpoint", "time": "14:02"}}}"#,
      lines: [
        "------------------------------ Checkpoint · 14:02 ------------------"
          + "------------"
      ]),
    PlainPort.Case(
      "line chart", columns: 80,
      view: #"{"main": {"k": "chart", "p": {"kind": "line", "series": [0, null, 7]}}}"#,
      lines: ["▁█"]),
    PlainPort.Case(
      "donut", columns: 80,
      view: #"""
          {
            "main": {
              "k": "chart",
              "p": {
                "kind": "donut",
                "unit": "%",
                "series": [{"value": 60, "label": "Hit"}, 40]
              }
            }
          }
        """#,
      lines: ["Hit 60%  40%"]),
  ])
  func `plain writes the TypeScript SDK's new kinds as text`(_ plainCase: PlainPort.Case)
    throws
  {
    try plainCase.expect()
  }
}
