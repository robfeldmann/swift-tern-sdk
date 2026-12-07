import TernWire

/// Text in one or more styles (`text`): a plain string, or spans.
///
/// `Text("Saved")` and `Text(file.name)` are plain text;
/// `Text(TextSpan("2 min", .muted), " ago")` and
/// `Text(["Deploy ", TextSpan("prod", .strong)])` are spans.
public struct Text<Action>: Element {
  /// This text, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The spans `spans`, in order (`spans`).
  public init(_ spans: TextSpan...) {
    self.init(spans)
  }

  /// The text `text`: plain text as `text`, spans as `spans`.
  public init(_ text: some SpansConvertible) {
    anyElement = AnyElement(kind: .text)
    let text = text.spans
    if let plain = text.plain {
      anyElement.set("text", plain)
    } else {
      anyElement.set("spans", text.runs)
    }
  }
}

extension Text {
  /// This text wrapped by `wrap` (`wrap`): by word by default.
  public func wrap(_ wrap: TextWrap) -> Self {
    setting("wrap", wrap)
  }

  /// This text cut by `truncation` where it overflows (the `truncate` prop): at the end
  /// by default. Where SwiftUI's `truncationMode` leaves wrapping alone, a `truncate`
  /// with no `wrap` or `lines` keeps the text on one line.
  public func truncationMode(_ truncation: Truncation) -> Self {
    setting("truncate", truncation)
  }

  /// This text clamped to `limit` visual lines, the last ending in `...` (the `lines`
  /// prop). `0` is no clamp, and `1` keeps one line.
  public func lineLimit(_ limit: Int) -> Self {
    setting("lines", limit)
  }

  /// This text with its lines capped by `measure` (`measure`).
  public func measure(_ measure: TextMeasure) -> Self {
    setting("measure", measure)
  }

  /// This text drawing the sources its spans cite as `look` (`cite`): a chip by default.
  public func cite(_ look: TextCite) -> Self {
    setting("cite", look)
  }

  /// This text with the numbered list of the sources its spans cite drawn under it, or
  /// not (`sources`). It is drawn by default for a `note` look and not otherwise, and is
  /// not drawn when the text is fitted (`truncate`, `lines`, `wrap` = `none`).
  public func sources(_ show: Bool = true) -> Self {
    setting("sources", show)
  }
}

/// Markdown in omp's dialect (`md`): callouts, tables, tasks, math and mermaid.
///
/// The source is the node's `text`, a string the program may grow; the node has no
/// children and no events of its own.
public struct Md<Action>: Element {
  /// This Markdown, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The Markdown source `text` (`text`).
  public init(_ text: String) {
    anyElement = AnyElement(kind: .md)
    anyElement.set("text", text)
  }

  /// This Markdown with its source still arriving, or not (`stream`): the last block is
  /// provisional, drawn at 86% opacity with a pulsing caret, and a mermaid fence left
  /// open shows as code until it closes.
  public func stream(_ streaming: Bool = true) -> Self {
    setting("stream", streaming)
  }

  /// This Markdown with `marks` drawn in place of their literal text wherever it occurs
  /// in prose (`marks`), always sent as a list. At each point the earliest match wins,
  /// the longest on a tie.
  public func marks(_ marks: some SpansConvertible) -> Self {
    let spans = marks.spans
    let list = spans.plain.map { Spans([TextSpan($0)]) } ?? spans
    return modified { $0.set("marks", list) }
  }
}

/// One TeX formula (`math`): inline by default, or as a display block.
public struct Math<Action>: Element {
  /// This formula, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The formula `tex`, without delimiters (`text`). One that does not typeset shows its
  /// source as an error.
  public init(_ tex: String) {
    anyElement = AnyElement(kind: .math)
    anyElement.set("text", tex)
  }

  /// This formula in display style, centered in the node's width, or inline (`display`).
  /// Display math drops blank lines, which would end the block.
  public func display(_ display: Bool = true) -> Self {
    setting("display", display)
  }
}

/// A program's output as a terminal would show it (`ansi`): SGR colors and styles, OSC 8
/// hyperlinks, `\r` and `\b`, in a mini terminal that reflows at the block's width.
///
/// The text goes out as it arrives, escape sequences included; the SDK parses none.
public struct Ansi<Action>: Element {
  /// This output, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The output `text`, with its escape sequences (`text`).
  public init(_ text: String) {
    anyElement = AnyElement(kind: .ansi)
    anyElement.set("text", text)
  }

  /// This output wrapped at `columns` at the most, when the block is wider (`cols`).
  public func cols(_ columns: Int) -> Self {
    setting("cols", columns)
  }

  /// This output clamped to its first `lines` lines under a fade, with a button that
  /// expands it (`preview`); with ``follow(_:)``, the last `lines` lines.
  public func preview(lines: Int) -> Self {
    setting("preview", JSONValue.object(["lines": .integer(lines)]))
  }

  /// This output keeping its tail in view, or not (`follow`): a block with a greatest
  /// height (``Element/frame(minWidth:minHeight:maxWidth:maxHeight:)``) stays scrolled to
  /// the bottom until the user scrolls away.
  public func follow(_ follow: Bool = true) -> Self {
    setting("follow", follow)
  }
}

/// Rows a program already rendered for a terminal, at a fixed width (`rows`): the
/// migration fallback, drawn with a dim `fallback` marker, never rewrapped. Prefer
/// ``Ansi``, which reflows.
public struct Rows<Action>: Element {
  /// These rows, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The rows `lines`, each a string with its escape sequences as it arrives (`lines`).
  public init(_ lines: [String]) {
    anyElement = AnyElement(kind: "rows")
    anyElement.set("lines", lines)
  }

  /// These rows at exactly `columns` columns wide (`cols`): 80 by default.
  public func cols(_ columns: Int) -> Self {
    setting("cols", columns)
  }
}

/// A unified or side-by-side diff with word-level emphasis and syntax highlighting
/// (`diff`).
///
/// It draws no header of its own: put it in a ``Card`` whose head names the file.
public struct Diff<Action>: Element {
  /// This diff, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The unified diff `text` (`text`): `@@ -a,b +c,d @@` hunks, with `diff --git`,
  /// `---`/`+++` and `index` headers tolerated and naming the file. Text with no hunk
  /// header at all reads as one hunk of `+`/`-`/` ` lines.
  public init(_ text: String) {
    anyElement = AnyElement(kind: "diff")
    anyElement.set("text", text)
  }

  /// The hunks `hunks`, given directly (`hunks`); they win over text.
  public init(hunks: [DiffHunk]) {
    anyElement = AnyElement(kind: "diff")
    anyElement.set("hunks", hunks)
  }

  /// This diff of the file `path`, whose name picks the grammar when there is no
  /// ``language(_:)`` (`path`). Not drawn.
  public func path(_ path: String) -> Self {
    setting("path", path)
  }

  /// This diff highlighted with the grammar named `language` (`lang`), which wins over
  /// ``path(_:)``.
  public func language(_ language: String) -> Self {
    setting("lang", language)
  }

  /// This diff laid out by `mode` (`mode`).
  public func mode(_ mode: DiffMode) -> Self {
    setting("mode", mode)
  }
}
