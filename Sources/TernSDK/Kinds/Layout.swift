import TernWire

/// Children stacked top to bottom (`col`).
public struct Col<Action>: Element {
  /// This column, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A column of `content`, lined up across it by `alignment`, the terminal's own gap
  /// apart.
  public init(
    alignment: Alignment? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>]
  ) {
    anyElement = AnyElement(kind: .col, children: content())
    anyElement.set("align", alignment)
  }

  /// A column of `content`, lined up across it by `alignment`, `spacing` apart.
  public init(
    alignment: Alignment? = nil, spacing: Spacing,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>]
  ) {
    self.init(alignment: alignment, content: content)
    anyElement.set("gap", spacing)
  }

  /// This column with its children spread along it by `justification` (`justify`).
  public func justify(_ justification: Justification) -> Self {
    setting("justify", justification)
  }

  /// This column with class `wrap`, which has no style of its own on a column (`wrap`).
  public func wrap(_ wrap: Bool = true) -> Self {
    setting("wrap", wrap)
  }
}

/// Children side by side (`row`).
public struct Row<Action>: Element {
  /// This row, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A row of `content`, lined up across it by `alignment`, the terminal's own gap apart.
  public init(
    alignment: Alignment? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>]
  ) {
    self.init(alignment: alignment, spacing: nil, content())
  }

  /// A row of `content`, lined up across it by `alignment`, `spacing` apart.
  public init(
    alignment: Alignment? = nil, spacing: Spacing,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>]
  ) {
    self.init(alignment: alignment, spacing: spacing, content())
  }

  /// A row of `children`, lined up across it by `alignment`, `spacing` apart.
  init(
    alignment: Alignment? = nil, spacing: Spacing? = nil, _ children: [AnyElement<Action>]
  ) {
    anyElement = AnyElement(kind: "row", children: children)
    anyElement.set("gap", spacing)
    anyElement.set("align", alignment)
  }

  /// This row with its children spread along it by `justification` (`justify`).
  public func justify(_ justification: Justification) -> Self {
    setting("justify", justification)
  }

  /// This row with its children flowing onto more lines when they don't fit (`wrap`).
  public func wrap(_ wrap: Bool = true) -> Self {
    setting("wrap", wrap)
  }
}

/// A panel with a head, which may fold (`card`). Its head may hold a node, its `header`,
/// and the head's right end another, its `end`: the reference's `head` and `end` slots,
/// whose names its children may not take as keys (`id(_:)`). A prop of a slot's name
/// (`prop(_:_:)`) given to the card replaces the slot's node.
public struct Card<Action>: Element {
  /// This card, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A card headed `title` after `icon`, then `meta` in muted text, holding `content`,
  /// with `end` at the head's right end.
  public init(
    _ title: some SpansConvertible, icon: IconName? = nil,
    meta: (any SpansConvertible)? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>],
    @ElementBuilder<Action> end: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "card", children: content(), slots: ["end": end()])
    anyElement.set("head", title.spans)
    anyElement.set("icon", icon)
    anyElement.set("meta", meta?.spans)
  }

  /// A card whose head holds `header` after `icon`, then `meta` in muted text, holding
  /// `content`, with `end` at the head's right end.
  public init(
    icon: IconName? = nil, meta: (any SpansConvertible)? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>],
    @ElementBuilder<Action> header: () -> [AnyElement<Action>],
    @ElementBuilder<Action> end: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(
      kind: "card", children: content(), slots: ["head": header(), "end": end()])
    anyElement.set("icon", icon)
    anyElement.set("meta", meta?.spans)
  }

  /// This card with a chip of its state (`status`).
  public func status(_ status: WorkStatus?) -> Self {
    setting("status", status)
  }

  /// This card with a head that folds it (`collapsible`).
  public func collapsible(_ collapsible: Bool = true) -> Self {
    setting("collapsible", collapsible)
  }

  /// This card starting folded, when it is collapsible (`collapsed`).
  public func collapsed(_ collapsed: Bool = true) -> Self {
    setting("collapsed", collapsed)
  }

  /// This card drawn with an accent ring and halo (`selected`).
  public func selected(_ selected: Bool = true) -> Self {
    setting("selected", selected)
  }

  /// This card sending what `action` makes of whether the user folded it (`true`) or
  /// unfolded it (the `toggle` event's `collapsed`).
  /// The later of two handlers for one event wins.
  public func onToggle(_ action: @escaping (Bool) -> Action) -> Self {
    answeringCollapsed(.send(action))
  }

  /// This card running `action` with whether the user folded it, where the overload
  /// above sends an action made of it.
  @_disfavoredOverload
  public func onToggle(_ action: @escaping (Bool) -> Void) -> Self {
    answeringCollapsed(.run(action))
  }

  /// This card's lines shown while it is collapsed (`preview`): ``CardPreview/auto`` or
  /// ``CardPreview/lines(_:)``; `nil` removes it.
  public func preview(_ preview: CardPreview?) -> Self {
    setting("preview", preview)
  }

  /// This card with no padding round its body, so a `code` or `table` fills it edge to
  /// edge (`inset`).
  public func inset(_ inset: Bool = true) -> Self {
    setting("inset", inset)
  }

  /// This card's look: ``CardVariant/bare`` drops its ring, fill and rounding
  /// (`variant`).
  public func variant(_ variant: CardVariant) -> Self {
    setting("variant", variant)
  }
}
