import TernWire

/// A lighter disclosure group with no frame (`section`): a head of a chevron and the head
/// content over a body indented past a rule. Its head may hold a node, its `header`: the
/// reference's `head` slot, whose name its children may not take as a key (`id(_:)`). A
/// prop of the slot's name (`prop(_:_:)`) given to the section replaces the slot's node.
public struct Section<Action>: Element {
  /// This section, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A section headed `head`, holding `content`.
  public init(
    _ head: some SpansConvertible,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>]
  ) {
    anyElement = AnyElement(kind: "section", children: content())
    anyElement.set("head", head.spans)
  }

  /// A section whose head holds `header`, holding `content`.
  public init(
    @ElementBuilder<Action> content: () -> [AnyElement<Action>],
    @ElementBuilder<Action> header: () -> [AnyElement<Action>]
  ) {
    anyElement = AnyElement(
      kind: "section", children: content(), slots: ["head": header()])
  }

  /// This section with a head that folds it (`collapsible`).
  public func collapsible(_ collapsible: Bool = true) -> Self {
    setting("collapsible", collapsible)
  }

  /// This section starting folded, when it is collapsible (`collapsed`).
  public func collapsed(_ collapsed: Bool = true) -> Self {
    setting("collapsed", collapsed)
  }

  /// This section sending what `action` makes of whether the user folded it (`true`) or
  /// unfolded it (the `toggle` event's `collapsed`). A later handler replaces this.
  public func onToggle(_ action: @escaping (Bool) -> Action) -> Self {
    modified { $0.handleFold(action) }
  }
}

/// Panes the user resizes (`split`): each child is a pane, and between two panes sits a
/// handle the pointer drags. A split of one child is a single pane with no handle.
public struct Split<Action>: Element {
  /// This split, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A split of the panes `content`, side by side or stacked by `direction`, whose
  /// panes start with the shares `sizes` (equal when empty).
  public init(
    _ direction: SplitDir? = nil, sizes: [Double] = [],
    @ElementBuilder<Action> content: () -> [AnyElement<Action>]
  ) {
    anyElement = AnyElement(kind: "split", children: content())
    anyElement.set("dir", direction)
    anyElement.set("sizes", sizes.isEmpty ? nil : sizes)
  }

  /// This split's look (`variant`).
  public func variant(_ variant: SplitVariant) -> Self {
    setting("variant", variant)
  }

  /// This split's height, which a stacked split needs when no parent gives it one (`h`).
  public func height(_ height: Extent) -> Self {
    setting("h", height)
  }

  /// The handle the program is moving, `0` being the one after the first pane: drawn
  /// held, with its tip. `nil` clears it (`active`).
  public func active(_ handle: Int?) -> Self {
    setting("active", handle)
  }

  /// Every pane's least size along the split, whatever `sizes` asks (`min`). The wire has
  /// one `min`: the later of this, ``minimums(_:)`` and `frame(minWidth:minHeight:)`
  /// replaces the earlier.
  public func minimum(_ minimum: Extent) -> Self {
    setting("min", minimum)
  }

  /// Each pane's least size along the split in child order, `nil` for none (`min`). The
  /// wire has one `min`: the later of this, ``minimum(_:)`` and
  /// `frame(minWidth:minHeight:)` replaces the earlier. An empty list sends no `min`.
  public func minimums(_ minimums: [Extent?]) -> Self {
    setting(
      "min", minimums.isEmpty ? nil : JSONValue.array(minimums.map { $0?.json ?? .null }))
  }

  /// This split sending what `action` makes of every pane's share, summing to 1, when a
  /// handle that moved is released and when a double click puts the panes back to
  /// `sizes` (the `change` event's `value`). A later handler replaces this.
  public func onChange(_ action: @escaping ([Double]) -> Action) -> Self {
    modified { element in
      element.handle(
        .event(.change),
        .derive { event in
          guard case .change(let change) = event, case .array(let values) = change.value
          else {
            return nil
          }
          let shares = values.compactMap { value -> Double? in
            switch value {
            case .number(let share): share
            case .integer(let share): Double(share)
            default: nil
            }
          }
          return shares.count == values.count ? action(shares) : nil
        })
    }
  }
}

/// A box that scrolls its children instead of cutting them (`scroll`), under a thin
/// overlay scroll bar. Bound it with `frame(maxHeight:)`, or give it a parent that
/// does: without a bound it grows with its content and nothing scrolls.
public struct Scroll<Action>: Element {
  /// This scroll box, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A scroll box of `content` drawn in order, `spacing` apart.
  public init(
    spacing: Spacing? = nil, @ElementBuilder<Action> content: () -> [AnyElement<Action>]
  ) {
    anyElement = AnyElement(kind: "scroll", children: content())
    anyElement.set("gap", spacing)
  }

  /// This scroll box's look (`variant`).
  public func variant(_ variant: ScrollVariant) -> Self {
    setting("variant", variant)
  }

  /// This scroll box keeping its end in view while content grows, until the user scrolls
  /// up (`stick`).
  public func stick(_ stick: ScrollStick) -> Self {
    setting("stick", stick)
  }

  /// Whether a stuck view follows its end; `false` opens it at its start, still offering
  /// the pill (`pinned`).
  public func pinned(_ pinned: Bool) -> Self {
    setting("pinned", pinned)
  }

  /// When the scroll bar's thumb shows (`bar`).
  public func bar(_ bar: ScrollBar) -> Self {
    setting("bar", bar)
  }

  /// What the counts name, as `"4 more lines"` and `"2 new lines"`: `singular`, with an
  /// `s` for the plural (`noun`).
  public func noun(_ singular: String) -> Self {
    setting("noun", singular)
  }

  /// What the counts name, as `"4 more entries"`: `singular` for one, `plural` for more
  /// (`noun`).
  public func noun(_ singular: String, plural: String) -> Self {
    setting("noun", [singular, plural])
  }
}

extension AnyElement {
  /// Adds a handler that sends what `action` makes of the `toggle` event's `collapsed`.
  mutating func handleFold(_ action: @escaping (Bool) -> Action) {
    handle(
      .event(.toggle),
      .derive { event in
        guard case .toggle(let toggle) = event, let collapsed = toggle.collapsed else {
          return nil
        }
        return action(collapsed)
      })
  }
}
