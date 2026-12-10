public import TernWire

/// A multi-line text field the program owns (`editor`): a composer, a note, a code
/// buffer, a shell line. Its text, caret and selection are the program's; the terminal
/// draws them and reports the user's edits.
public struct Editor<Action>: Element {
  /// This editor, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// An editor holding `text` (`text`, empty without).
  public init(_ text: String? = nil) {
    anyElement = AnyElement(kind: "editor")
    anyElement.set("text", text)
  }

  /// This editor using the program's own `decor` colors, without Tern's syntax
  /// highlighter, when `highlight` is false (`highlight`), keeping its code look.
  public func highlight(_ highlight: Bool) -> Self {
    setting("highlight", highlight)
  }

  /// This editor capped at `lines` lines of height, scrolling inside (`maxLines`).
  public func maxLines(_ lines: Int) -> Self {
    setting("maxLines", lines)
  }

  /// This editor clipping a long line like a terminal row, not wrapping it, when
  /// `nowrap` is true (`nowrap`).
  public func nowrap(_ nowrap: Bool = true) -> Self {
    setting("nowrap", nowrap)
  }

  /// This editor scrolled so line `line`, 0-based, sits at its top, the caret no longer
  /// scrolling it (`topline`).
  public func topline(_ line: Int) -> Self {
    setting("topline", line)
  }

  /// This editor leaving its scroll alone when the caret moves, when `follow` is false
  /// (`followCursor`).
  public func followCursor(_ follow: Bool) -> Self {
    setting("followCursor", follow)
  }

  /// This editor with `gutter` as a nonwrapping column of spans, one entry per line
  /// (`gutter`), outside its text.
  public func gutter(_ gutter: [Spans]) -> Self {
    setting("gutter", gutter)
  }

  /// This editor with `virtual` spans at the end of each line, one entry per line
  /// (`virt`), for inlay hints and diagnostics, outside its text.
  public func virtualText(_ virtual: [Spans]) -> Self {
    setting("virt", virtual)
  }
  /// This editor with its caret at `cursor`, a UTF-16 offset (`cursor`), clamped to the
  /// text; at its end without.
  public func cursor(_ cursor: Int) -> Self {
    setting("cursor", cursor)
  }

  /// This editor with the selection running from `anchor`, a UTF-16 offset, to the caret
  /// (`anchor`), in either order; none when equal or nil.
  public func anchor(_ anchor: Int?) -> Self {
    setting("anchor", anchor)
  }

  /// This editor with `decorations` styling ranges of its text (`decor`).
  public func decor(_ decorations: [EditorDecor]) -> Self {
    setting("decor", decorations)
  }

  /// This editor with `ghost` drawn dim right after the caret (`ghost`): an inline
  /// completion.
  public func ghost(_ ghost: String) -> Self {
    setting("ghost", ghost)
  }

  /// This editor showing `placeholder` dim while its text is empty and it has no ghost
  /// (`placeholder`: a string or spans; `em` styles it as italics).
  public func placeholder(_ placeholder: some SpansConvertible) -> Self {
    setting("placeholder", placeholder.spans)
  }

  /// This editor with `prompt` before its first line (`prompt`: spans), such as `› ` or a
  /// shell prompt.
  public func prompt(_ prompt: some SpansConvertible) -> Self {
    setting("prompt", prompt.spans)
  }

  /// This editor showing `mode` in a mode chip (`mode`): a vim mode label, which also
  /// turns native editing off.
  public func mode(_ mode: String) -> Self {
    setting("mode", mode)
  }

  /// This editor's text as code in `language` (`lang`): highlighted unless
  /// ``Editor/highlight(_:)`` is false.
  public func language(_ language: String) -> Self {
    setting("lang", language)
  }

  /// This editor not editable when `readonly` is true (`readonly`): no caret unless
  /// focused, no `focus` event, no native editing and no `send`.
  public func readonly(_ readonly: Bool = true) -> Self {
    setting("readonly", readonly)
  }

  /// This editor accepting an atomic `send` from its owner when `sendable` is true
  /// (`sendable`).
  public func sendable(_ sendable: Bool = true) -> Self {
    setting("sendable", sendable)
  }

  /// This editor keeping the text typed into it, while it has the focus and the program
  /// cannot read input yet, and writing it to the pty when cleared (`typeahead`).
  public func typeahead(_ typeahead: Bool = true) -> Self {
    setting("typeahead", typeahead)
  }

  /// This editor's look (`variant`): ``EditorVariant/field`` or ``EditorVariant/well``;
  /// the field with a button or addon, else the well.
  public func variant(_ variant: EditorVariant) -> Self {
    setting("variant", variant)
  }

  /// This editor with `buttons` attached (`buttons`), in order.
  public func buttons(_ buttons: [EditorButton]) -> Self {
    setting("buttons", buttons)
  }

  /// This editor sending `action` when the user clicks into it unfocused (the `focus`
  /// event). The later of two handlers for one event wins.
  public func onFocus(_ action: Action) -> Self {
    answeringFocus(.send { _ in action })
  }

  /// This editor running `action` when the user clicks into it unfocused, where the
  /// overload above sends an action.
  @_disfavoredOverload
  public func onFocus(_ action: @escaping () -> Void) -> Self {
    answeringFocus(.run { _ in action() })
  }

  /// This editor sending what `action` makes of an edit the terminal applied to its
  /// selection (the `edit` event: the replaced range, the new text, the caret and the
  /// text length the edit was computed against).
  /// The later of two handlers for one event wins.
  public func onEdit(_ action: @escaping (EditEvent) -> Action) -> Self {
    answeringEdit(.send(action))
  }

  /// This editor running `action` with an edit the terminal applied to its selection,
  /// where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onEdit(_ action: @escaping (EditEvent) -> Void) -> Self {
    answeringEdit(.run(action))
  }

  /// This editor sending `action` when the user asks to undo (the `undo` event).
  /// The later of two handlers for one event wins.
  public func onUndo(_ action: Action) -> Self {
    answeringUndo(.send { _ in action })
  }

  /// This editor running `action` when the user asks to undo, where the overload above
  /// sends an action.
  @_disfavoredOverload
  public func onUndo(_ action: @escaping () -> Void) -> Self {
    answeringUndo(.run { _ in action() })
  }

  /// This editor sending what `action` makes of the text its owner sent it atomically
  /// (the `send` event's `text`). The later of two handlers for one event wins.
  public func onSend(_ action: @escaping (String) -> Action) -> Self {
    answeringSend(.send(action))
  }

  /// This editor running `action` with the text its owner sent it atomically, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onSend(_ action: @escaping (String) -> Void) -> Self {
    answeringSend(.run(action))
  }
}

/// A one-line text field the program owns (`input`): a search box, a command line, a URL,
/// a secret. It takes the same text, caret, decoration and editing-event modifiers as
/// ``Editor``, and addons: an icon, a key hint, a clear button, a prefix, a suffix, a
/// unit, a stepper, an eye and buttons. Not the `el` page's HTML `input` tag.
public struct Input<Action>: Element {
  /// This input, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// An input holding `text` (`text`, empty without).
  public init(_ text: String? = nil) {
    anyElement = AnyElement(kind: "input")
    anyElement.set("text", text)
  }

  /// This input with the icon `icon` leading it (`icon`).
  public func icon(_ icon: IconName) -> Self {
    setting("icon", icon)
  }

  /// This input showing the key `key` as a keycap at its end while idle and empty
  /// (`keys`, one string): `"esc"`. Display only.
  public func keyboardShortcut(_ key: String) -> Self {
    setting("keys", key)
  }

  /// This input showing `keys` as one keycap for the chord at its end while idle and
  /// empty (`keys`, a list): `["cmd", "f"]`. Display only.
  public func keyboardShortcut(_ keys: [String]) -> Self {
    setting("keys", keys)
  }

  /// This input showing the chord `first`, `second` and `more` as one keycap at its end
  /// while idle and empty (`keys`, a list). Display only.
  public func keyboardShortcut(_ first: String, _ second: String, _ more: String...)
    -> Self
  {
    setting("keys", [first, second] + more)
  }

  /// This input keeping the terminal's mono face for its text in a sans region when
  /// `mono` is true (`mono`).
  public func mono(_ mono: Bool = true) -> Self {
    setting("mono", mono)
  }

  /// This input with a circled × at its end while it has text and is not readonly, when
  /// `clear` is true (`clear`); a click sends `action` `clear`
  /// (``onClear(_:)-(Action)``).
  public func clear(_ clear: Bool = true) -> Self {
    setting("clear", clear)
  }

  /// This input with `prefix` in a mono well before its text (`prefix`).
  public func prefix(_ prefix: String) -> Self {
    setting("prefix", prefix)
  }

  /// This input with `suffix` in a mono well after its text (`suffix`).
  public func suffix(_ suffix: String) -> Self {
    setting("suffix", suffix)
  }

  /// This input with `unit` in mono after its text (`unit`), inside the field.
  public func unit(_ unit: String) -> Self {
    setting("unit", unit)
  }

  /// This input with an attached ⌃⌄ segment when `stepper` is true (`stepper`); a click
  /// sends `action` `inc` or `dec` (``onIncrement(_:)-(Action)``,
  /// ``onDecrement(_:)-(Action)``).
  public func stepper(_ stepper: Bool = true) -> Self {
    setting("stepper", stepper)
  }

  /// This input drawing a `•` per UTF-16 unit of its text, with an eye that reveals it
  /// locally, when `secret` is true (`secret`).
  public func secret(_ secret: Bool = true) -> Self {
    setting("secret", secret)
  }

  /// This secret input showing its text when `reveal` is true (`reveal`), which wins
  /// over the eye.
  public func reveal(_ on: Bool = true) -> Self {
    setting("reveal", on)
  }

  /// This input sending `action` when its × is clicked (`action` `clear`).
  /// The later of two handlers for one event wins.
  public func onClear(_ action: Action) -> Self {
    onAction("clear", action: action)
  }

  /// This input running `action` when its × is clicked, where the overload above sends
  /// an action.
  @_disfavoredOverload
  public func onClear(_ action: @escaping () -> Void) -> Self {
    onAction("clear", action: action)
  }

  /// This input sending `action` when the upper half of its stepper is clicked (`action`
  /// `inc`). The later of two handlers for one event wins.
  public func onIncrement(_ action: Action) -> Self {
    onAction("inc", action: action)
  }

  /// This input running `action` when the upper half of its stepper is clicked, where
  /// the overload above sends an action.
  @_disfavoredOverload
  public func onIncrement(_ action: @escaping () -> Void) -> Self {
    onAction("inc", action: action)
  }

  /// This input sending `action` when the lower half of its stepper is clicked (`action`
  /// `dec`). The later of two handlers for one event wins.
  public func onDecrement(_ action: Action) -> Self {
    onAction("dec", action: action)
  }

  /// This input running `action` when the lower half of its stepper is clicked, where
  /// the overload above sends an action.
  @_disfavoredOverload
  public func onDecrement(_ action: @escaping () -> Void) -> Self {
    onAction("dec", action: action)
  }

  /// This input with its caret at `cursor`, a UTF-16 offset (`cursor`), clamped to the
  /// text; at its end without.
  public func cursor(_ cursor: Int) -> Self {
    setting("cursor", cursor)
  }

  /// This input with the selection running from `anchor`, a UTF-16 offset, to the caret
  /// (`anchor`), in either order; none when equal or nil.
  public func anchor(_ anchor: Int?) -> Self {
    setting("anchor", anchor)
  }

  /// This input with `decorations` styling ranges of its text (`decor`).
  public func decor(_ decorations: [EditorDecor]) -> Self {
    setting("decor", decorations)
  }

  /// This input with `ghost` drawn dim right after the caret (`ghost`): an inline
  /// completion.
  public func ghost(_ ghost: String) -> Self {
    setting("ghost", ghost)
  }

  /// This input showing `placeholder` dim while its text is empty and it has no ghost
  /// (`placeholder`: a string or spans; `em` styles it as italics).
  public func placeholder(_ placeholder: some SpansConvertible) -> Self {
    setting("placeholder", placeholder.spans)
  }

  /// This input with `prompt` before its first line (`prompt`: spans), such as `› ` or a
  /// shell prompt.
  public func prompt(_ prompt: some SpansConvertible) -> Self {
    setting("prompt", prompt.spans)
  }

  /// This input showing `mode` in a mode chip (`mode`): a vim mode label, which also
  /// turns native editing off.
  public func mode(_ mode: String) -> Self {
    setting("mode", mode)
  }

  /// This input's text as code in `language` (`lang`): highlighted unless
  /// ``Editor/highlight(_:)`` is false.
  public func language(_ language: String) -> Self {
    setting("lang", language)
  }

  /// This input not editable when `readonly` is true (`readonly`): no caret unless
  /// focused, no `focus` event, no native editing and no `send`.
  public func readonly(_ readonly: Bool = true) -> Self {
    setting("readonly", readonly)
  }

  /// This input accepting an atomic `send` from its owner when `sendable` is true
  /// (`sendable`).
  public func sendable(_ sendable: Bool = true) -> Self {
    setting("sendable", sendable)
  }

  /// This input keeping the text typed into it, while it has the focus and the program
  /// cannot read input yet, and writing it to the pty when cleared (`typeahead`).
  public func typeahead(_ typeahead: Bool = true) -> Self {
    setting("typeahead", typeahead)
  }

  /// This input's look (`variant`): ``EditorVariant/field`` or ``EditorVariant/well``;
  /// the field with a button or addon, else the well.
  public func variant(_ variant: EditorVariant) -> Self {
    setting("variant", variant)
  }

  /// This input with `buttons` attached (`buttons`), in order.
  public func buttons(_ buttons: [EditorButton]) -> Self {
    setting("buttons", buttons)
  }

  /// This input sending `action` when the user clicks into it unfocused (the `focus`
  /// event). The later of two handlers for one event wins.
  public func onFocus(_ action: Action) -> Self {
    answeringFocus(.send { _ in action })
  }

  /// This input running `action` when the user clicks into it unfocused, where the
  /// overload above sends an action.
  @_disfavoredOverload
  public func onFocus(_ action: @escaping () -> Void) -> Self {
    answeringFocus(.run { _ in action() })
  }

  /// This input sending what `action` makes of an edit the terminal applied to its
  /// selection (the `edit` event: the replaced range, the new text, the caret and the
  /// text length the edit was computed against).
  /// The later of two handlers for one event wins.
  public func onEdit(_ action: @escaping (EditEvent) -> Action) -> Self {
    answeringEdit(.send(action))
  }

  /// This input running `action` with an edit the terminal applied to its selection,
  /// where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onEdit(_ action: @escaping (EditEvent) -> Void) -> Self {
    answeringEdit(.run(action))
  }

  /// This input sending `action` when the user asks to undo (the `undo` event).
  /// The later of two handlers for one event wins.
  public func onUndo(_ action: Action) -> Self {
    answeringUndo(.send { _ in action })
  }

  /// This input running `action` when the user asks to undo, where the overload above
  /// sends an action.
  @_disfavoredOverload
  public func onUndo(_ action: @escaping () -> Void) -> Self {
    answeringUndo(.run { _ in action() })
  }

  /// This input sending what `action` makes of the text its owner sent it atomically (the
  /// `send` event's `text`). The later of two handlers for one event wins.
  public func onSend(_ action: @escaping (String) -> Action) -> Self {
    answeringSend(.send(action))
  }

  /// This input running `action` with the text its owner sent it atomically, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onSend(_ action: @escaping (String) -> Void) -> Self {
    answeringSend(.run(action))
  }
}

extension Element {
  /// This editor or input answering the `focus` event with `response`.
  fileprivate func answeringFocus(_ response: Response<Void, Action>) -> Self {
    answering(.focus, response) { event in
      guard case .focus = event else {
        return nil
      }
      return ()
    }
  }

  /// This editor or input answering the `edit` event with `response` to its edit.
  fileprivate func answeringEdit(_ response: Response<EditEvent, Action>) -> Self {
    answering(.edit, response) { event in
      guard case .edit(let edit) = event else {
        return nil
      }
      return edit
    }
  }

  /// This editor or input answering the `undo` event with `response`.
  fileprivate func answeringUndo(_ response: Response<Void, Action>) -> Self {
    answering(.undo, response) { event in
      guard case .undo = event else {
        return nil
      }
      return ()
    }
  }

  /// This editor or input answering the `send` event with `response` to its text.
  fileprivate func answeringSend(_ response: Response<String, Action>) -> Self {
    answering(.send, response) { event in
      guard case .send(let send) = event else {
        return nil
      }
      return send.text
    }
  }
}
