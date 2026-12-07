import TernWire

/// A code block with Tern's highlighter, optional line numbers and marked lines (`code`).
///
/// It has no children and no events of its own; a preview's expansion is Tern's local
/// state.
public struct Code<Action>: Element {
  /// This code, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The code `text` (`text`).
  public init(_ text: String) {
    anyElement = AnyElement(kind: .code)
    anyElement.set("text", text)
  }

  /// This code highlighted with the grammar named `language`, a language name or
  /// extension (`lang`); it wins over ``path(_:)``. Without it and a path the code is
  /// plain.
  public func language(_ language: String) -> Self {
    setting("lang", language)
  }

  /// This code of the file `path` (`path`): it picks the grammar by file name when there
  /// is no ``language(_:)``, and shows a header with a file icon, the dim directory and
  /// the file name.
  public func path(_ path: String) -> Self {
    setting("path", path)
  }

  /// This code with its line number gutter shown, or not (`numbers`).
  public func numbers(_ numbers: Bool = true) -> Self {
    setting("numbers", numbers)
  }

  /// This code with its first line numbered `start` (`start`): 1 by default.
  public func start(_ start: Int) -> Self {
    setting("start", start)
  }

  /// This code with each line's number given (`nums`): one strictly ascending integer
  /// per line of the text, in place of counting from ``start(_:)``, for lines picked out
  /// of a longer file. A line whose number does not follow the one before gets a `...`
  /// row above it. A list of another length, or not ascending, is ignored.
  public func nums(_ nums: [Int]) -> Self {
    setting("nums", nums)
  }

  /// This code with `marks` on its lines (`marks`), numbered as the gutter does.
  public func marks(_ marks: [CodeMark]) -> Self {
    setting("marks", marks)
  }

  /// This code soft-wrapping its long lines, or scrolling sideways (`wrap`).
  public func wrap(_ wrap: Bool = true) -> Self {
    setting("wrap", wrap)
  }

  /// This code clamped to its first `lines` drawn lines under a fade, with a button that
  /// shows the rest (`preview`). A fractional count is truncated, and anything below 1 is
  /// no preview.
  public func preview(lines: Int) -> Self {
    setting("preview", JSONValue.object(["lines": .integer(lines)]))
  }

  /// This code with `folds`, runs of lines drawn as one row until opened (`folds`),
  /// sorted and not overlapping.
  public func folds(_ folds: [CodeFold]) -> Self {
    setting("folds", folds)
  }

  /// This code with the overview strip shown above its lines, or not (`overview`).
  public func overview(_ overview: Bool = true) -> Self {
    setting("overview", overview)
  }
}
