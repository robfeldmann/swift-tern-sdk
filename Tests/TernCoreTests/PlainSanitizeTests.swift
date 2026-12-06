import Foundation
import TernCore
import TernWire
import Testing

/// What the Go SDK's tests of `plain` assert of the escape sequences and control
/// characters in what a program gives it: none is written, by any kind and in any prop,
/// and a column or a rule's label is measured without them.
struct PlainSanitizeTests {
  /// A view of one kind, its props holding `$D` where `dirty` goes.
  struct SanitizeCase: Sendable, CustomTestStringConvertible {
    var name: String
    var view: String

    var testDescription: String { name }

    init(_ name: String, view: String) {
      self.name = name
      self.view = view.replacingOccurrences(of: "$D", with: PlainSanitizeTests.dirty)
    }
  }

  /// A string with a CSI sequence, an OSC 8 link, a DCS, an 8-bit CSI, an 8-bit OSC, NUL,
  /// BEL, DEL and NEL, as JSON text: `clean` is the only readable text in it.
  static let dirty =
    #"\u001b[31mclean\u001b[0m\u001b]8;;https://example.test\u001b\\\u001b]8;;\u0007\u001bPignored\u001b\\\u009b2J\u009dignored\u009c\u0000\u0007\u007f\u0085"#

  /// Follows the Go test `TestPlainSanitizesEveryOutputPath`: for each kind, and each
  /// prop of it the Go test fills, the text keeps `clean` and holds no control character
  /// but a newline and a tab, no payload of a sequence (`ignored`, `example.test`); and a
  /// text's tab and newline are kept.
  @Test(arguments: [
    SanitizeCase(
      "text of `text`", view: #"{"main": {"k": "text", "p": {"text": "$D"}}}"#),
    SanitizeCase(
      "spans of `text`", view: #"{"main": {"k": "text", "p": {"spans": [{"t": "$D"}]}}}"#),
    SanitizeCase("md", view: #"{"main": {"k": "md", "p": {"text": "$D"}}}"#),
    SanitizeCase("doc", view: #"{"main": {"k": "doc", "p": {"text": "$D"}}}"#),
    SanitizeCase("code", view: #"{"main": {"k": "code", "p": {"text": "$D"}}}"#),
    SanitizeCase("math", view: #"{"main": {"k": "math", "p": {"text": "$D"}}}"#),
    SanitizeCase("editor", view: #"{"main": {"k": "editor", "p": {"text": "$D"}}}"#),
    SanitizeCase(
      "input",
      view: #"{"main": {"k": "input", "p": {"placeholder": "$D", "prompt": "$D"}}}"#),
    SanitizeCase("ansi", view: #"{"main": {"k": "ansi", "p": {"text": "$D"}}}"#),
    SanitizeCase("rows", view: #"{"main": {"k": "rows", "p": {"lines": ["$D"]}}}"#),
    SanitizeCase(
      "card head and status",
      view: #"{"main": {"k": "card", "p": {"head": "$D", "status": "$D"}}}"#),
    SanitizeCase("section", view: #"{"main": {"k": "section", "p": {"head": "$D"}}}"#),
    SanitizeCase("overlay", view: #"{"main": {"k": "overlay", "p": {"head": "$D"}}}"#),
    SanitizeCase(
      "tool",
      view:
        #"{"main": {"k": "tool", "p": {"title": "$D", "target": "$D", "note": "$D", "meta": ["$D"]}}}"#
    ),
    SanitizeCase(
      "agent",
      view: #"{"main": {"k": "agent", "p": {"name": "$D", "agent": "$D", "task": "$D"}}}"#
    ),
    SanitizeCase("rule", view: #"{"main": {"k": "rule", "p": {"label": "$D"}}}"#),
    SanitizeCase(
      "text of `diff`", view: #"{"main": {"k": "diff", "p": {"text": "$D"}}}"#),
    SanitizeCase(
      "hunks of `diff`",
      view: #"{"main": {"k": "diff", "p": {"hunks": [{"lines": ["$D"]}]}}}"#),
    SanitizeCase(
      "kv", view: #"{"main": {"k": "kv", "p": {"items": [{"k": "$D", "v": "$D"}]}}}"#),
    SanitizeCase(
      "head and cells of `table`",
      view:
        #"{"main": {"k": "table", "p": {"cols": [{"id": "x", "head": "$D"}], "rows": [{"cells": {"x": "$D"}}]}}}"#
    ),
    SanitizeCase(
      "tree", view: #"{"main": {"k": "tree", "p": {"nodes": [{"label": "$D"}]}}}"#),
    SanitizeCase("badge", view: #"{"main": {"k": "badge", "p": {"text": "$D"}}}"#),
    SanitizeCase("kbd", view: #"{"main": {"k": "kbd", "p": {"keys": ["$D"]}}}"#),
    SanitizeCase("icon", view: #"{"main": {"k": "icon", "p": {"aria": "$D"}}}"#),
    SanitizeCase("image", view: #"{"main": {"k": "image", "p": {"alt": "$D"}}}"#),
    SanitizeCase(
      "media", view: #"{"main": {"k": "media", "p": {"path": "$D", "rev": "$D"}}}"#),
    SanitizeCase("list", view: #"{"main": {"k": "list", "p": {"empty": "$D"}}}"#),
    SanitizeCase(
      "item",
      view:
        #"{"main": {"k": "item", "p": {"label": "$D", "detail": "$D", "value": "$D"}}}"#),
    SanitizeCase(
      "tabs", view: #"{"main": {"k": "tabs", "p": {"items": [{"label": "$D"}]}}}"#),
    SanitizeCase(
      "picker",
      view:
        #"{"main": {"k": "picker", "p": {"title": "$D", "items": [{"id": "x", "label": "$D"}]}}}"#
    ),
    SanitizeCase("spinner", view: #"{"main": {"k": "spinner", "p": {"label": "$D"}}}"#),
    SanitizeCase("shimmer", view: #"{"main": {"k": "shimmer", "p": {"text": "$D"}}}"#),
    SanitizeCase("rate", view: #"{"main": {"k": "rate", "p": {"unit": "$D"}}}"#),
    SanitizeCase("progress", view: #"{"main": {"k": "progress", "p": {"label": "$D"}}}"#),
    SanitizeCase(
      "meter", view: #"{"main": {"k": "meter", "p": {"label": "$D", "total": "$D"}}}"#),
    SanitizeCase(
      "summary of `chart`", view: #"{"main": {"k": "chart", "p": {"summary": "$D"}}}"#),
    SanitizeCase(
      "series of `chart`",
      view:
        #"{"main": {"k": "chart", "p": {"kind": "line", "series": [{"label": "$D", "values": [1, 2]}]}}}"#
    ),
    SanitizeCase("effort", view: #"{"main": {"k": "effort", "p": {"level": "$D"}}}"#),
    SanitizeCase("seg", view: #"{"main": {"k": "seg", "p": {"text": "$D"}}}"#),
    SanitizeCase(
      "toast", view: #"{"main": {"k": "toast", "p": {"text": "$D", "sub": "$D"}}}"#),
    SanitizeCase(
      "checklist",
      view:
        #"{"main": {"k": "checklist", "p": {"phases": [{"title": "$D", "items": [{"text": "$D", "note": "$D"}]}]}}}"#
    ),
    SanitizeCase(
      "prefs",
      view:
        #"{"main": {"k": "prefs", "p": {"title": "$D", "sections": [{"title": "$D", "rows": [{"label": "$D", "control": {"k": "text", "value": "$D"}}]}]}}}"#
    ),
    SanitizeCase("el", view: #"{"main": {"k": "el", "p": {"tag": "p", "text": "$D"}}}"#),
    SanitizeCase("button", view: #"{"main": {"k": "button", "p": {"text": "$D"}}}"#),
    SanitizeCase(
      "stats",
      view:
        #"{"main": {"k": "stats", "p": {"items": [{"label": "$D", "value": "$D", "sub": "$D"}]}}}"#
    ),
    SanitizeCase(
      "select", view: #"{"main": {"k": "select", "p": {"label": "$D", "value": "$D"}}}"#),
    SanitizeCase(
      "slider",
      view: #"{"main": {"k": "slider", "p": {"label": "$D", "value": 1, "unit": "$D"}}}"#),
    SanitizeCase(
      "otp", view: #"{"main": {"k": "otp", "p": {"text": "$D", "length": 12}}}"#),
    SanitizeCase(
      "breadcrumb",
      view: #"{"main": {"k": "breadcrumb", "p": {"items": [{"id": "$D"}]}}}"#),
    SanitizeCase(
      "message",
      view: #"{"main": {"k": "message", "p": {"author": "$D", "status": "$D"}}}"#),
    SanitizeCase(
      "trace",
      view: #"{"main": {"k": "trace", "p": {"title": "$D", "lines": [{"title": "$D"}]}}}"#
    ),
    SanitizeCase(
      "stacktrace",
      view: #"{"main": {"k": "stacktrace", "p": {"error": {"type": "$D"}}}}"#),
    SanitizeCase(
      "shell",
      view:
        #"{"main": {"k": "shell", "p": {"presentation": {"rows": [{"segments": [{"text": "$D"}]}]}}}}"#
    ),
    SanitizeCase(
      "questions",
      view:
        #"{"main": {"k": "questions", "p": {"items": [{"id": "q", "prompt": "$D"}]}}}"#),
    SanitizeCase(
      "card head and meta",
      view: #"{"main": {"k": "card", "p": {"head": "$D", "meta": "$D"}}}"#),
    SanitizeCase(
      "empty `table`",
      view: #"{"main": {"k": "table", "p": {"cols": [{"id": "x"}], "empty": "$D"}}}"#),
    SanitizeCase(
      "rich cells of `table`",
      view:
        #"{"main": {"k": "table", "p": {"cols": [{"id": "a"}, {"id": "b"}, {"id": "c"}], "rows": [{"cells": {"a": {"text": "$D", "dot": "success"}, "b": {"badge": {"text": "$D"}}, "c": {"button": {"text": "$D", "act": "x"}}}}]}}}"#
    ),
  ])
  func `plain writes no escape sequence or control character of any kind's props`(
    _ sanitizeCase: SanitizeCase
  ) throws {
    let text = try PlainPort.text(sanitizeCase.view, columns: 80)
    #expect(text.contains("clean"), "lost readable text: \(text.debugDescription)")
    for scalar in text.unicodeScalars
    where scalar.properties.generalCategory == .control && scalar != "\n"
      && scalar != "\t"
    {
      Issue.record(
        "control U+\(String(scalar.value, radix: 16)) remains in \(text.debugDescription)"
      )
    }
    #expect(!text.contains("ignored"), "escape payload remains: \(text.debugDescription)")
    #expect(
      !text.contains("example.test"), "escape payload remains: \(text.debugDescription)")
  }

  @Test
  func `plain keeps the tab and the newline of a text`() throws {
    try PlainPort.expect(
      view: #"{"main": {"k": "text", "p": {"text": "a\tb\nc"}}}"#, columns: 80,
      lines: ["a\tb", "c"])
  }

  /// Follows the Go test `TestPlainDisplayCellAlignment` where it holds a string with an
  /// escape sequence: the key of a `kv` and the label of a rule are measured without the
  /// sequence, so the text is the text of the same view without it. Go pads a column by
  /// display width (`界` is two cells, `é` as `e` and a combining accent is one) and
  /// `plain` by scalars, as the Rust SDK does, so the padding differs from Go's.
  @Test
  func `plain measures a kv key and a rule label without their escape sequences`() throws
  {
    let clean = try PlainPort.text(
      #"""
      {"main": {"k": "col", "c": [
        {"k": "kv", "p": {"items": [
          {"k": "界", "v": "1"}, {"k": "e\u0301", "v": "2"}, {"k": "Ａ", "v": "3"}]}},
        {"k": "rule", "p": {"label": "界e\u0301"}}]}}
      """#, columns: 12)
    let dirty = try PlainPort.text(
      #"""
      {"main": {"k": "col", "c": [
        {"k": "kv", "p": {"items": [
          {"k": "\u001b[31m界\u001b[0m", "v": "1"}, {"k": "e\u0301", "v": "2"},
          {"k": "Ａ", "v": "3"}]}},
        {"k": "rule", "p": {"label": "\u001b[31m界e\u0301\u001b[0m"}}]}}
      """#, columns: 12)
    #expect(Array(dirty.unicodeScalars) == Array(clean.unicodeScalars))
    #expect(clean == "界   1\ne\u{301}  2\nＡ   3\n--- 界e\u{301} ---\n")
  }
}
