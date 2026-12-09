import TernWire

/// A shell command drawn from the semantic analysis its producer made of it (`shell`):
/// rows of styled segments with the state of each step, the effects it may have and the
/// values its variables took, in Raw or Pseudo view, with a replay in the inspector.
///
/// The kind is omp's and the SDKs', outside the reference's pages (Tern's `hello` does
/// not list it), and it is a work kind, as the command of a `tool` is. The
/// `presentation` is what the producer's own analysis of the command made, a
/// `ShellVizPresentation`; the SDK makes none and does not read it, so it is given and
/// sent as the JSON it is, with its source ranges in UTF-16 units. A terminal that does
/// not draw shell commands draws the node as plain text. A shell has no children, and no
/// event of its own beyond the `action` events its controls send: the node's `id`, the
/// act `shell-viz` and as `value` the operation the control asks for, a string such as
/// `view:pseudo`, `layer:inline`, `split`, `inspect`, `play`, `pause`, `step`, `reset`,
/// `live`, `speed:2`, `seek:42`, `select:0:0:31` or `expand:0:0:31`. The producer reads
/// them with the `onAction(_:action:)` every node takes, given the act `shell-viz`, whose
/// event holds the operation as its `value`, then changes its preferences and sends the
/// presentation again.
public struct Shell<Action>: Element {
  /// This shell, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A shell command drawn from `presentation` (`presentation`), the producer's own
  /// `ShellVizPresentation` (`preferences`, `rows`, `original`, `watches`, `output`,
  /// `timeline` and the fields after them), which a shell cannot go without.
  public init(_ presentation: JSONValue) {
    anyElement = AnyElement(kind: "shell")
    anyElement.set("presentation", presentation)
  }

  /// This shell, or not, showing its replay controls and the explicit selection of rows
  /// in the gutter, in the focused inspector alone (`inspector`).
  public func inspector(_ on: Bool = true) -> Self {
    setting("inspector", on)
  }

  /// This shell with the replay's epoch `epoch` (`replayEpoch`): the producer raises it
  /// for an explicit seek, reset or live, or a Play that restarts from the end, and
  /// never for playback ticks, so the terminal clears the highlight trails of the rows
  /// last run.
  public func replayEpoch(_ epoch: Int) -> Self {
    setting("replayEpoch", epoch)
  }

  /// This shell, or not, having seen the command really execute (`liveOrigin`): set for
  /// a mount that observed live execution, never for a history loaded after the fact.
  public func liveOrigin(_ on: Bool = true) -> Self {
    setting("liveOrigin", on)
  }

  /// This shell with the directory the command ran in, `path` (`cwd`).
  public func cwd(_ path: String) -> Self {
    setting("cwd", path)
  }

  /// This shell with its command in the shell language `language` (`lang`): `bash`, the
  /// default, or `zsh`.
  public func language(_ language: String) -> Self {
    setting("lang", language)
  }

  /// This shell clamped to its first `lines` drawn lines under a "more lines" button
  /// while its disclosure is folded (`preview`); never in the inspector.
  public func preview(lines: Int) -> Self {
    setting("preview", JSONValue.object(["lines": .integer(lines)]))
  }
}
