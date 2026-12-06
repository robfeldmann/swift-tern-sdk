import TernCore
import TernWire
import Testing

/// What the Go SDK's tests of `plain` assert, for the nodes they build, given as the
/// wire's nodes.
struct PlainGoPortTests {
  /// Follows the Go test `TestPlain`: a view's kinds as lines.
  ///
  /// Go's text differs from Rust's in the cases "progress bar" (Go's bar is 20 cells
  /// wide, Rust's 10), "indeterminate progress" (a bar without a value is dashes in Go,
  /// dots in Rust), "list as bullets" (Go leaves out a hidden item and puts two spaces
  /// between an item's label and value, Rust writes the hidden item as `-` and one
  /// space), "el blocks and inlines" (Go writes an el's button as `[Create]`, Rust as `[
  /// Create ]`), "el table aligns number columns right" (Go aligns a column of numbers to
  /// the right, Rust to the left), "checklist" (Go writes a phase's items flush left,
  /// Rust indents them by two), "elapsed clock" (Go honours `format: clock`, `1:05`, Rust
  /// writes `1m 5s`) and "status groups" (Go moves a `seg` whose side is right after the
  /// left one, Rust keeps the order of the children). `plain` follows Rust, so the test
  /// holds Rust's text.
  @Test(arguments: [
    PlainPort.Case(
      "empty view", columns: 40,
      view: #"{}"#,
      lines: []),
    PlainPort.Case(
      "card head over an indented body", columns: 40,
      view: #"""
          {
            "main": {
              "k": "card",
              "p": {"head": "Deploy", "status": "running"},
              "c": [{"k": "md", "p": {"text": "line 1\nline 2"}}]
            }
          }
        """#,
      lines: ["Deploy (running)", "  line 1", "  line 2"]),
    PlainPort.Case(
      "row on one line", columns: 40,
      view: #"""
          {
            "main": {
              "k": "row",
              "c": [
                {"k": "badge", "p": {"text": "v2"}},
                {"k": "text", "p": {"spans": [{"t": "a"}, {"t": "b", "s": "muted"}]}}
              ]
            }
          }
        """#,
      lines: ["[v2] ab"]),
    PlainPort.Case(
      "progress bar", columns: 40,
      view: #"{"main": {"k": "progress", "p": {"value": 0.5, "label": "half"}}}"#,
      lines: ["[#####-----] 50% half"]),
    PlainPort.Case(
      "indeterminate progress", columns: 40,
      view: #"{"main": {"k": "progress"}}"#,
      lines: ["[..........]"]),
    PlainPort.Case(
      "ansi escapes stripped", columns: 40,
      view: #"""
          {
            "main": {"k": "ansi", "p": {"text": "\u001b[31mred\u001b[0m ok\u001b]8;;x\u001b\\"}}
          }
        """#,
      lines: ["red ok"]),
    PlainPort.Case(
      "kv aligned", columns: 40,
      view: #"""
          {
            "main": {
              "k": "kv",
              "p": {"items": [{"k": "service", "v": "api"}, {"k": "region", "v": "eu"}]}
            }
          }
        """#,
      lines: ["service  api", "region   eu"]),
    PlainPort.Case(
      "table aligned with end columns right", columns: 40,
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
                  {"id": "a", "cells": {"n": "a.go", "s": "12K"}},
                  {"id": "b", "cells": {"n": "README.md", "s": "4"}}
                ]
              }
            }
          }
        """#,
      lines: ["Name       Size", "a.go        12K", "README.md     4"]),
    PlainPort.Case(
      "list as bullets", columns: 40,
      view: #"""
          {
            "main": {
              "k": "list",
              "c": [
                {"k": "item", "p": {"label": "one", "value": "1"}},
                {"k": "item", "p": {"label": "two", "hidden": true}}
              ]
            }
          }
        """#,
      lines: ["- one 1", "-"]),
    PlainPort.Case(
      "el blocks and inlines", columns: 40,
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
                    {"k": "el", "p": {"tag": "input", "type": "radio", "checked": true}},
                    {"k": "el", "p": {"tag": "span", "text": "Small"}}
                  ]
                },
                {
                  "k": "el",
                  "p": {"tag": "ul"},
                  "c": [{"k": "el", "p": {"tag": "li", "text": "x"}}]
                },
                {"k": "el", "p": {"tag": "button", "text": "Create"}}
              ]
            }
          }
        """#,
      lines: ["Which size?", "(*) Small", "  - x", "[ Create ]"]),
    PlainPort.Case(
      "el table aligns number columns right", columns: 40,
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
                    {"k": "el", "p": {"tag": "th", "text": "Name"}},
                    {"k": "el", "p": {"tag": "th", "text": "Size"}}
                  ]
                },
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
                    {"k": "el", "p": {"tag": "td", "text": "src/"}},
                    {"k": "el", "p": {"tag": "td"}}
                  ]
                },
                {
                  "k": "el",
                  "p": {"tag": "tr"},
                  "c": [
                    {"k": "el", "p": {"tag": "td", "text": "build.rs"}},
                    {"k": "el", "p": {"tag": "td", "text": "312"}}
                  ]
                }
              ]
            }
          }
        """#,
      lines: ["Name        Size", "Cargo.toml  2.1K", "src/", "build.rs    312"]),
    PlainPort.Case(
      "checklist", columns: 40,
      view: #"""
          {
            "main": {
              "k": "checklist",
              "p": {
                "phases": [
                  {
                    "items": [
                      {"id": "a", "text": "plan", "status": "done"},
                      {"id": "b", "text": "ship"}
                    ]
                  }
                ]
              }
            }
          }
        """#,
      lines: ["  [x] plan", "  [ ] ship"]),
    PlainPort.Case(
      "elapsed clock", columns: 40,
      view: #"{"main": {"k": "elapsed", "p": {"age": 65000, "format": "clock"}}}"#,
      lines: ["1m 5s"]),
    PlainPort.Case(
      "status groups", columns: 40,
      view: #"""
          {
            "main": {
              "k": "status",
              "c": [
                {"k": "seg", "p": {"text": "right", "side": "right"}},
                {"k": "seg", "p": {"text": "left"}}
              ]
            }
          }
        """#,
      lines: ["right  left"]),
  ])
  func `plain of a node tree writes cards, rows, bars, tables and lists as lines`(
    _ plainCase: PlainPort.Case
  ) throws {
    try plainCase.expect()
  }

  /// What `plain` writes for the views of the Go test `TestPlainElapsedFloorsTenths`, an
  /// elapsed time from its age or its stop. Go floors a time under a minute to tenths of
  /// a second (`12.3s`, `0.0s` for none or a negative age), writes `1m 05s` and `1h 02m`,
  /// and writes `0:12` and `1:02:03` for `format: clock`; Rust writes whole seconds
  /// (`12s`, `0s`), `1m 5s` and `1h 2m`, and ignores the format. `plain` follows Rust
  /// (the plan's Decision of 2026-12-03), so this test holds what Swift writes, and the
  /// ledger line of the Go test is `not applicable`.
  @Test(arguments: [
    PlainPort.Case(
      "{}", columns: 80,
      view: #"{"main": {"k": "elapsed"}}"#,
      lines: ["0s"]),
    PlainPort.Case(
      "{\"age\": 99}", columns: 80,
      view: #"{"main": {"k": "elapsed", "p": {"age": 99}}}"#,
      lines: ["0s"]),
    PlainPort.Case(
      "{\"age\": 12399}", columns: 80,
      view: #"{"main": {"k": "elapsed", "p": {"age": 12399}}}"#,
      lines: ["12s"]),
    PlainPort.Case(
      "{\"age\": 59999}", columns: 80,
      view: #"{"main": {"k": "elapsed", "p": {"age": 59999}}}"#,
      lines: ["59s"]),
    PlainPort.Case(
      "{\"age\": 65000}", columns: 80,
      view: #"{"main": {"k": "elapsed", "p": {"age": 65000}}}"#,
      lines: ["1m 5s"]),
    PlainPort.Case(
      "{\"age\": 3723000}", columns: 80,
      view: #"{"main": {"k": "elapsed", "p": {"age": 3723000}}}"#,
      lines: ["1h 2m"]),
    PlainPort.Case(
      "{\"age\": -12399}", columns: 80,
      view: #"{"main": {"k": "elapsed", "p": {"age": -12399}}}"#,
      lines: ["12s"]),
    PlainPort.Case(
      "{\"age\": 99999, \"stopped\": 12399}", columns: 80,
      view: #"{"main": {"k": "elapsed", "p": {"age": 99999, "stopped": 12399}}}"#,
      lines: ["12s"]),
    PlainPort.Case(
      "{\"age\": 12399, \"format\": \"clock\"}", columns: 80,
      view: #"{"main": {"k": "elapsed", "p": {"age": 12399, "format": "clock"}}}"#,
      lines: ["12s"]),
    PlainPort.Case(
      "{\"age\": 3723000, \"format\": \"clock\"}", columns: 80,
      view: #"{"main": {"k": "elapsed", "p": {"age": 3723000, "format": "clock"}}}"#,
      lines: ["1h 2m"]),
  ])
  func `plain writes an elapsed time from its age or its stop`(
    _ plainCase: PlainPort.Case
  ) throws {
    try plainCase.expect()
  }

  /// What `plain` writes for the view of the Go test `TestPlainOrderedLists`, an `ol`
  /// with a continued item, a nested `ul` and `ol`, and a second `ol`. Go numbers the
  /// items (`1. first`, `2. second`, a nested list from `1.`) and indents a continued
  /// line under its number; Rust writes every item of an `ol` and of a `ul` with `- `,
  /// and a continued line flush left. `plain` follows Rust (the plan's Decision of
  /// 2026-12-03), so this test holds what Swift writes, and the ledger line of the Go
  /// test is `not applicable`.
  @Test
  func `plain writes the items of an ordered list and of a nested list with bullets`()
    throws
  {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "el",
                  "p": {"tag": "ol"},
                  "c": [
                    {
                      "k": "el",
                      "p": {"tag": "li", "text": "first\ncontinued"},
                      "c": [
                        {
                          "k": "el",
                          "p": {"tag": "ul"},
                          "c": [{"k": "el", "p": {"tag": "li", "text": "bullet"}}]
                        }
                      ]
                    },
                    {"k": "el", "p": {"tag": "li", "text": "hidden", "hidden": true}},
                    {
                      "k": "el",
                      "p": {"tag": "li", "text": "second"},
                      "c": [
                        {
                          "k": "el",
                          "p": {"tag": "ol"},
                          "c": [{"k": "el", "p": {"tag": "li", "text": "nested"}}]
                        }
                      ]
                    }
                  ]
                },
                {
                  "k": "el",
                  "p": {"tag": "ol"},
                  "c": [{"k": "el", "p": {"tag": "li", "text": "restart"}}]
                }
              ]
            }
          }
        """#, columns: 80,
      lines: [
        "  - first",
        "continued",
        "    - bullet",
        "  - second",
        "    - nested",
        "  - restart",
      ])
  }

  /// What `plain` writes for the views of the Go test `TestPlainWrappedMeterCells`, a
  /// table's cells that wrap a meter, with a value, with parts and with neither. Go
  /// writes a bar of 20 cells for each (`[##########----------] 50%`, a bar of the parts'
  /// sum, and dashes for a meter with neither); Rust writes a bar of ten cells for a
  /// value, and nothing for a meter with parts and no value or with neither. `plain`
  /// follows Rust (the plan's Decision of 2026-12-03), so this test holds what Swift
  /// writes, and the ledger line of the Go test is `not applicable`.
  @Test(arguments: [
    PlainPort.Case(
      "m0", columns: 80,
      view: #"""
          {
            "main": {
              "k": "table",
              "p": {
                "cols": [{"id": "m"}],
                "rows": [{"cells": {"m": {"meter": {"value": 0.5}}}}]
              }
            }
          }
        """#,
      lines: ["[#####-----] 50%"]),
    PlainPort.Case(
      "m1", columns: 80,
      view: #"""
          {
            "main": {
              "k": "table",
              "p": {
                "cols": [{"id": "m"}],
                "rows": [
                  {
                    "cells": {"m": {"meter": {"parts": [{"value": 0.25}, {"value": 0.5}]}}}
                  }
                ]
              }
            }
          }
        """#,
      lines: [""]),
    PlainPort.Case(
      "m2", columns: 80,
      view: #"""
          {
            "main": {
              "k": "table",
              "p": {
                "cols": [{"id": "m"}],
                "rows": [{"cells": {"m": {"meter": {"value": 0, "parts": [{"value": 0.75}]}}}}]
              }
            }
          }
        """#,
      lines: ["[----------] 0%"]),
    PlainPort.Case(
      "m3", columns: 80,
      view: #"""
          {
            "main": {
              "k": "table",
              "p": {"cols": [{"id": "m"}], "rows": [{"cells": {"m": {"meter": {}}}}]}
            }
          }
        """#,
      lines: [""]),
  ])
  func `plain writes a table's wrapped meter cells as bars`(_ plainCase: PlainPort.Case)
    throws
  {
    try plainCase.expect()
  }

  /// Follows the Go test `TestPlainRuleSpansCols`: a rule fills the 12 columns, with a
  /// label and without.
  ///
  /// Go's text differs from Rust's in its case: Go draws a rule with `─` and puts a label
  /// after two of them, filling the rest, where Rust draws it with `-` and centres the
  /// label. `plain` follows Rust, so the test holds Rust's text.
  @Test
  func `plain spans a rule across the columns it is given`() throws {
    try PlainPort.expect(
      view: #"""
          {
            "main": {"k": "col", "c": [{"k": "rule"}, {"k": "rule", "p": {"label": "log"}}]}
          }
        """#, columns: 12,
      lines: ["------------", "--- log ---"])
  }

  /// Follows the Go test `TestPlainSlotsAndSparks`: a slot's head, end and foot, and a
  /// chart's spark.
  @Test
  func
    `plain writes a slot's child where the parent's prop names it and a chart as a spark`()
    throws
  {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {
                  "k": "overlay",
                  "p": {
                    "key": "o",
                    "head": "Deploy",
                    "meta": "2 left",
                    "end": "main.o.end",
                    "foot": "main.o.foot"
                  },
                  "c": [
                    {"k": "text", "p": {"text": "body"}},
                    {"k": "badge", "p": {"key": "end", "text": "new"}},
                    {"k": "button", "p": {"key": "foot", "text": "OK"}}
                  ]
                },
                {
                  "k": "table",
                  "p": {
                    "cols": [{"id": "s"}],
                    "rows": [{"cells": {"s": {"spark": {"values": [0, 7, 3.5]}}}}]
                  }
                }
              ]
            }
          }
        """#, columns: 80,
      lines: ["Deploy  2 left  [new]", "  body", "  [OK]", "▁█▅"])
  }

  /// Follows the Go test `TestPlainNewKinds`: the newer kinds, one case each.
  ///
  /// Go's text differs from Rust's in the cases "nav brackets the active sub-item's
  /// parent" (Go joins a nav's items with ` | `, Rust with two spaces) and "rule with a
  /// label and a time" (Go draws a rule with `─` and puts the label after two of them,
  /// Rust draws it with `-` and centres the label). `plain` follows Rust, so the test
  /// holds Rust's text.
  @Test(arguments: [
    PlainPort.Case(
      "select shows the option's label", columns: 80,
      view: #"""
          {
            "main": {
              "k": "select",
              "p": {
                "label": "Model",
                "value": "haiku",
                "options": ["opus", {"value": "haiku", "label": "Haiku"}]
              }
            }
          }
        """#,
      lines: ["Model: Haiku"]),
    PlainPort.Case(
      "select without a value shows the placeholder", columns: 80,
      view: #"{"main": {"k": "select", "p": {"placeholder": "Pick"}}}"#,
      lines: ["Pick"]),
    PlainPort.Case(
      "switch on", columns: 80,
      view: #"{"main": {"k": "switch", "p": {"on": true, "label": "Wrap"}}}"#,
      lines: ["[x] Wrap"]),
    PlainPort.Case(
      "switch off", columns: 80,
      view: #"{"main": {"k": "switch"}}"#,
      lines: ["[ ]"]),
    PlainPort.Case(
      "slider unit attaches", columns: 80,
      view: #"""
          {"main": {"k": "slider", "p": {"label": "Opacity", "value": 72, "unit": "%"}}}
        """#,
      lines: ["Opacity: 72%"]),
    PlainPort.Case(
      "slider range", columns: 80,
      view: #"{"main": {"k": "slider", "p": {"value": [200, 1200], "unit": "ms"}}}"#,
      lines: ["200–1200 ms"]),
    PlainPort.Case(
      "slider without a value", columns: 80,
      view: #"{"main": {"k": "slider", "p": {"label": "Size"}}}"#,
      lines: ["Size"]),
    PlainPort.Case(
      "field error wins over hint", columns: 80,
      view: #"""
          {
            "main": {
              "k": "field",
              "p": {
                "label": "Port",
                "required": true,
                "hint": "1–65535",
                "error": "Bad port"
              },
              "c": [{"k": "input", "p": {"text": "0"}}]
            }
          }
        """#,
      lines: ["Port *", "0", "Bad port"]),
    PlainPort.Case(
      "field flagged hides the hint", columns: 80,
      view: #"""
          {
            "main": {
              "k": "field",
              "p": {"label": "Port", "hint": "h", "warning": true},
              "c": [{"k": "input", "p": {"text": "0"}}]
            }
          }
        """#,
      lines: ["Port", "0"]),
    PlainPort.Case(
      "field hint", columns: 80,
      view: #"{"main": {"k": "field", "p": {"hint": "h"}}}"#,
      lines: ["h"]),
    PlainPort.Case(
      "otp pads to its length", columns: 80,
      view: #"{"main": {"k": "otp", "p": {"text": "12", "length": 4}}}"#,
      lines: ["12__"]),
    PlainPort.Case(
      "otp masks and cuts at the length", columns: 80,
      view: #"{"main": {"k": "otp", "p": {"text": "1234567", "mask": true}}}"#,
      lines: ["••••••"]),
    PlainPort.Case(
      "otp masks with a character", columns: 80,
      view: #"{"main": {"k": "otp", "p": {"text": "12", "mask": "*#"}}}"#,
      lines: ["**____"]),
    PlainPort.Case(
      "buttons on one line", columns: 80,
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
      view: #"{"main": {"k": "avatar", "p": {"text": "Cara"}}}"#,
      lines: ["Cara"]),
    PlainPort.Case(
      "avatars", columns: 80,
      view: #"""
          {
            "main": {
              "k": "avatars",
              "p": {"items": [{"text": "Ann"}, {"text": "Bo"}], "label": "2 reviewers"}
            }
          }
        """#,
      lines: ["Ann, Bo 2 reviewers"]),
    PlainPort.Case(
      "breadcrumb", columns: 80,
      view: #"""
          {
            "main": {
              "k": "breadcrumb",
              "p": {"items": [{"id": "acme", "label": "Acme"}, {"id": "k8s"}]}
            }
          }
        """#,
      lines: ["Acme › k8s"]),
    PlainPort.Case(
      "breadcrumb path", columns: 80,
      view: #"""
          {
            "main": {
              "k": "breadcrumb",
              "p": {"variant": "path", "items": [{"id": "src"}, {"id": "main.go"}]}
            }
          }
        """#,
      lines: ["src / main.go"]),
    PlainPort.Case(
      "pager counts pages", columns: 80,
      view: #"{"main": {"k": "pager", "p": {"page": 2, "total": 312, "size": 25}}}"#,
      lines: ["Page 2 of 13"]),
    PlainPort.Case(
      "pager pages win", columns: 80,
      view: #"{"main": {"k": "pager", "p": {"pages": 4, "total": 312, "size": 25}}}"#,
      lines: ["Page 1 of 4"]),
    PlainPort.Case(
      "pager alone", columns: 80,
      view: #"{"main": {"k": "pager"}}"#,
      lines: ["Page 1"]),
    PlainPort.Case(
      "empty", columns: 80,
      view: #"""
          {
            "main": {
              "k": "empty",
              "p": {"title": "No deploys", "text": "Push to deploy"},
              "c": [{"k": "button", "p": {"text": "Deploy"}}]
            }
          }
        """#,
      lines: ["No deploys", "Push to deploy", "[Deploy]"]),
    PlainPort.Case(
      "skeleton draws nothing", columns: 80,
      view: #"""
          {
            "main": {"k": "col", "c": [{"k": "skeleton"}, {"k": "text", "p": {"text": "x"}}]}
          }
        """#,
      lines: ["x"]),
    PlainPort.Case(
      "calendar range waiting for its end", columns: 80,
      view: #"{"main": {"k": "calendar", "p": {"value": ["2026-10-19", null]}}}"#,
      lines: ["2026-10-19"]),
    PlainPort.Case(
      "date range", columns: 80,
      view: #"{"main": {"k": "date", "p": {"value": ["2026-10-19", "2026-10-30"]}}}"#,
      lines: ["2026-10-19 – 2026-10-30"]),
    PlainPort.Case(
      "date placeholder", columns: 80,
      view: #"{"main": {"k": "date", "p": {"placeholder": "Pick a date"}}}"#,
      lines: ["Pick a date"]),
    PlainPort.Case(
      "menu", columns: 80,
      view: #"{"main": {"k": "menu", "p": {"text": "Sort", "items": ["asc"]}}}"#,
      lines: ["[Sort]"]),
    PlainPort.Case(
      "menu by its title", columns: 80,
      view: #"{"main": {"k": "menu", "p": {"title": "More"}}}"#,
      lines: ["[More]"]),
    PlainPort.Case(
      "menubar", columns: 80,
      view: #"""
          {
            "main": {
              "k": "menubar",
              "p": {"menus": [{"id": "file", "label": "File"}, {"id": "view"}]}
            }
          }
        """#,
      lines: ["File  view"]),
    PlainPort.Case(
      "nav brackets the active sub-item's parent", columns: 80,
      view: #"""
          {
            "main": {
              "k": "nav",
              "p": {
                "active": "api",
                "items": [
                  {"id": "home", "label": "Home"},
                  {"id": "docs", "label": "Docs", "items": [{"id": "api"}]}
                ]
              }
            }
          }
        """#,
      lines: ["Home  [Docs]"]),
    PlainPort.Case(
      "carousel shows its slide", columns: 80,
      view: #"""
          {
            "main": {
              "k": "carousel",
              "p": {"index": 5},
              "c": [{"k": "text", "p": {"text": "a"}}, {"k": "text", "p": {"text": "b"}}]
            }
          }
        """#,
      lines: ["b"]),
    PlainPort.Case(
      "message", columns: 80,
      view: #"""
          {
            "main": {
              "k": "message",
              "p": {
                "author": "Sam",
                "time": "14:02",
                "status": "Read",
                "reactions": [{"text": "♥", "count": 2}, {"text": "👍", "count": 0}]
              },
              "c": [{"k": "md", "p": {"text": "hi"}}]
            }
          }
        """#,
      lines: ["Sam 14:02", "  hi", "  ♥ 2  👍", "  Read"]),
    PlainPort.Case(
      "attachment", columns: 80,
      view: #"{"main": {"k": "attachment", "p": {"name": "a.pdf"}}}"#,
      lines: ["[attachment: a.pdf]"]),
    PlainPort.Case(
      "trace lines with their content", columns: 80,
      view: #"""
          {
            "main": {
              "k": "trace",
              "p": {
                "title": "Worked",
                "status": "done",
                "lines": [
                  {"id": "s1", "title": "Search", "target": "go.dev", "status": "done"},
                  {"title": "Read"}
                ]
              },
              "c": [
                {"k": "text", "p": {"text": "body"}},
                {"k": "text", "p": {"text": "found", "key": "s1"}},
                {"k": "text", "p": {"text": "read it", "key": "1"}}
              ]
            }
          }
        """#,
      lines: [
        "Worked (done)",
        "- Search go.dev (done)",
        "    found",
        "- Read",
        "    read it",
        "body",
      ]),
    PlainPort.Case(
      "stacktrace", columns: 80,
      view: #"""
          {
            "main": {
              "k": "stacktrace",
              "p": {
                "error": {"type": "TypeError", "message": "x"},
                "frames": [{"fn": "main", "file": "a.ts", "line": 3, "col": 7}, {}]
              }
            }
          }
        """#,
      lines: ["TypeError: x", "  at main (a.ts:3:7)", "  at <anonymous>"]),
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
            "main": {
              "k": "suggestions",
              "p": {"items": [{"text": "Fix it"}, {"detail": "no text"}]}
            }
          }
        """#,
      lines: ["- Fix it"]),
    PlainPort.Case(
      "questions", columns: 80,
      view: #"""
          {
            "main": {
              "k": "questions",
              "p": {
                "items": [
                  {
                    "id": "db",
                    "prompt": "Which DB?",
                    "choices": ["pg", {"value": "my", "label": "MySQL"}]
                  },
                  {"prompt": "no id"}
                ]
              }
            }
          }
        """#,
      lines: ["Which DB?", "  - pg", "  - MySQL"]),
    PlainPort.Case(
      "doc without its comments", columns: 80,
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
        """##,
      lines: ["# Plan", "Ship it"]),
    PlainPort.Case(
      "secret input", columns: 80,
      view: #"""
          {"main": {"k": "input", "p": {"text": "abc", "secret": true, "reveal": true}}}
        """#,
      lines: ["•••"]),
    PlainPort.Case(
      "cited text", columns: 80,
      view: #"""
          {
            "main": {
              "k": "text",
              "p": {
                "spans": [
                  {"t": "Go", "cite": [{"href": "a"}]},
                  {"t": " and Rust", "cite": {"href": "b", "n": 1}},
                  {"t": ".", "cite": [{"href": "a"}, {"href": "c"}, {}]}
                ]
              }
            }
          }
        """#,
      lines: ["Go[2] and Rust[1].[2][3]"]),
    PlainPort.Case(
      "line chart sparkline skips gaps", columns: 80,
      view: #"""
          {
            "main": {"k": "chart", "p": {"kind": "line", "series": [1, null, {"value": 3}, 2]}}
          }
        """#,
      lines: ["▁█▅"]),
    PlainPort.Case(
      "area chart series", columns: 80,
      view: #"""
          {
            "main": {
              "k": "chart",
              "p": {
                "kind": "area",
                "series": [{"label": "p50", "values": [1, 3]}, {"values": [2, 2]}]
              }
            }
          }
        """#,
      lines: ["p50 ▁█", "▁▁"]),
    PlainPort.Case(
      "donut segments", columns: 80,
      view: #"""
          {
            "main": {
              "k": "chart",
              "p": {
                "kind": "donut",
                "unit": "%",
                "series": [{"label": "ok", "value": 60}, 40, "x"]
              }
            }
          }
        """#,
      lines: ["ok 60%  40%"]),
    PlainPort.Case(
      "donut unit after a space", columns: 80,
      view: #"""
          {
            "main": {
              "k": "chart",
              "p": {"kind": "donut", "unit": "ms", "series": [{"label": "p50", "value": 3}]}
            }
          }
        """#,
      lines: ["p50 3 ms"]),
    PlainPort.Case(
      "summary wins", columns: 80,
      view: #"""
          {
            "main": {"k": "chart", "p": {"kind": "line", "summary": "flat", "series": [1, 2]}}
          }
        """#,
      lines: ["flat"]),
    PlainPort.Case(
      "rule with a label and a time", columns: 40,
      view: #"""
          {
            "main": {
              "k": "rule",
              "p": {"label": "Checkpoint", "time": "14:02", "variant": "note"}
            }
          }
        """#,
      lines: ["---------- Checkpoint · 14:02 ----------"]),
  ])
  func `plain writes the newer kinds as the Go SDK's cases do`(
    _ plainCase: PlainPort.Case
  ) throws {
    try plainCase.expect()
  }

  /// Follows the Go test `ExamplePlain`: a bar with its label and a list, as the
  /// example prints them.
  ///
  /// Go's text differs from Rust's in its case: Go's bar is 20 cells wide
  /// (`[#####---------------] 25% uploading`), Rust's 10. `plain` follows Rust, so the
  /// test holds Rust's text.
  @Test
  func `plain writes a bar and a list for a width of zero`() throws {
    try PlainPort.expect(
      view: #"""
          {
            "main": {
              "k": "col",
              "c": [
                {"k": "progress", "p": {"value": 0.25, "label": "uploading"}},
                {
                  "k": "list",
                  "c": [
                    {"k": "item", "p": {"label": "api"}},
                    {"k": "item", "p": {"label": "web"}}
                  ]
                }
              ]
            }
          }
        """#, columns: 0,
      lines: ["[###-------] 25% uploading", "- api", "- web"])
  }
}
