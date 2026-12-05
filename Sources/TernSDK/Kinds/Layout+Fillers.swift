import TernWire

/// What a pane, card, list or drop target shows when it has nothing yet (`empty`): an
/// icon, a title, one muted line, and the actions that fill it as its children, usually
/// `Button`s. Its children send their own actions.
public struct Empty<Action>: Element {
  /// This empty state, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// An empty state titled `title` after `icon`, with the muted line `text`, and the
  /// actions `content`.
  public init(
    _ title: (any SpansConvertible)? = nil, icon: IconName? = nil,
    text: (any SpansConvertible)? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "empty", children: content())
    anyElement.set("title", title?.spans)
    anyElement.set("icon", icon)
    anyElement.set("text", text?.spans)
  }

  /// This empty state's look (`variant`).
  public func variant(_ variant: EmptyVariant) -> Self {
    setting("variant", variant)
  }

  /// This empty state drawn in a hairline card, for ``EmptyVariant/inline`` only
  /// (`frame`).
  public func framed(_ framed: Bool = true) -> Self {
    setting("frame", framed)
  }

  /// This empty state lit up in the accent while a drag is over it, for
  /// ``EmptyVariant/drop`` only (`over`).
  public func over(_ over: Bool = true) -> Self {
    setting("over", over)
  }
}

/// A horizontal hairline, one line tall (`rule`), that may carry a label. A transcript
/// uses it to mark a moment. Its `end` child, drawn at the end of the rule, may hold a
/// control: the reference's `end` slot, whose name its children may not take as a key
/// (`id(_:)`). A prop of the slot's name (`prop(_:_:)`) given to the rule replaces the
/// slot's node.
public struct Rule<Action>: Element {
  /// This rule, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A rule labelled `label`, with `icon` before the label and `time` after it, and `end`
  /// at its end.
  public init(
    _ label: (any SpansConvertible)? = nil, icon: IconName? = nil, time: String? = nil,
    @ElementBuilder<Action> end: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "rule", slots: ["end": end()])
    anyElement.set("label", label?.spans)
    anyElement.set("icon", icon)
    anyElement.set("time", time)
  }

  /// This rule's look (`variant`).
  public func variant(_ variant: RuleVariant) -> Self {
    setting("variant", variant)
  }
}

/// A fixed block of vertical space (`spacer`). For flexible space inside a `Row` or `Col`,
/// give an empty stack `grow()`.
public struct Spacer<Action>: Element {
  /// This spacer, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A spacer `size` tall, the terminal's own when `nil`: `.none` is 0, `.xs` 2px,
  /// `.sm` 6px, `.md` 12px, `.lg` 20px.
  public init(_ size: Spacing? = nil) {
    anyElement = AnyElement(kind: "spacer")
    anyElement.set("size", size)
  }
}
