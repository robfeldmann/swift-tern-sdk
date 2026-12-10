public import TernWire

/// A 24 px strip of `seg` children along an edge, usually in the dock (`status`).
/// Children keep their order within a group: each goes in the left group, except a
/// `seg` whose `side` is ``SegSide/right``. While the segments' widths exceed the row,
/// the `seg` with the lowest `priority` is dropped. It sends no events of its own.
public struct Status<Action>: Element {
  /// This strip, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A strip of `content`.
  public init(@ElementBuilder<Action> content: () -> [AnyElement<Action>]) {
    anyElement = AnyElement(kind: "status", children: content())
  }

  /// This strip with no fill, so it shows what is behind it (`transparent`).
  public func transparent(_ transparent: Bool = true) -> Self {
    setting("transparent", transparent)
  }
}

/// One segment of a `status`: an icon, spans and a tone, which draws as one segment on
/// its own outside a `status` (`seg`). Its children sit between the icon and the text.
/// Its minimum width is `frame(minWidth:)` (`min.w`): the strip's fit truncates the text
/// down to it instead of dropping the segment. Give it `onClick`, `onDoubleClick` or
/// `onMenu` to make it clickable.
public struct Seg<Action>: Element {
  /// This segment, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A segment of `text` after `icon`, in group `side`, dropped before segments of
  /// higher `priority` (a number, `0` by default) when the strip is narrow, with
  /// `content` between the icon and the text. Plain text goes out as `text`, anything
  /// made of spans as `spans`.
  public init(
    _ text: some SpansConvertible, icon: IconName? = nil, side: SegSide? = nil,
    priority: Double? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>] = { [] }
  ) {
    self.init(icon: icon, side: side, priority: priority, content: content)
    let text = text.spans
    if let plain = text.plain {
      anyElement.set("text", plain)
    } else {
      anyElement.set("spans", text.runs)
    }
  }

  /// A segment of `icon` alone, in group `side`, dropped before segments of higher
  /// `priority` when the strip is narrow, with `content` after the icon.
  public init(
    icon: IconName? = nil, side: SegSide? = nil, priority: Double? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "seg", children: content())
    anyElement.set("icon", icon)
    anyElement.set("side", side)
    anyElement.set("priority", priority)
  }
}

/// A notice in the window's toast layer, which the node itself draws nothing of
/// (`toast`). It shows when first drawn and whenever its `text`, `sub`, `tone` or `ttl`
/// changes; a new key is a new toast. `tone` picks the look: ``Tone/error`` an error,
/// ``Tone/info`` or ``Tone/accent`` an info toast, anything else a success.
public struct Toast<Action>: Element {
  /// This toast, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A notice saying `text`, with `sub` in mono after it: its first line only, at most
  /// 120 characters.
  public init(_ text: String, sub: String? = nil) {
    anyElement = AnyElement(kind: "toast")
    anyElement.set("text", text)
    anyElement.set("sub", sub)
  }

  /// This toast taken down after `milliseconds` (`ttl`). It can only shorten the stay,
  /// which is 2.2 s for a success and 5.2 s for an info or an error.
  public func ttl(_ milliseconds: Int?) -> Self {
    setting("ttl", milliseconds)
  }

  /// This toast with one button after its text, which sends `action` when pressed
  /// (`action` names `act`, `label` the button's text, else the act's name, labeled). The
  /// toast then stays 6 s, and a press takes it down and sends an `action` event of `act`
  /// on the toast, which this answers. The reference's page does not list this prop pair
  /// or its event; Stencil's four SDKs send both.
  /// The later of two handlers for one event wins. The props are the later call's.
  public func onAction(_ act: Act, label: String? = nil, action: Action) -> Self {
    button(act, label: label).modified { $0.handle(.act(act), .send(action)) }
  }

  /// This toast with one button after its text, which runs `action` when pressed, where
  /// ``onAction(_:label:action:)-(_,_,Action)`` sends an action, and setting the button
  /// as that one does.
  @_disfavoredOverload
  public func onAction(_ act: Act, label: String? = nil, action: @escaping () -> Void)
    -> Self
  {
    button(act, label: label).modified { $0.handle(.act(act), .run(action)) }
  }

  /// This toast with one button after its text, as the value form sets it, which sends
  /// what `action` makes of the `action` event of `act` a press sends: its value (a toast
  /// whose act is written `undo=3` sends `undo` with the value `"3"`). It replaces the
  /// common `onAction(_:action:)` on a toast, which sets no button.
  /// The later of two handlers for one event wins.
  public func onAction(
    _ act: Act, label: String? = nil, action: @escaping (ActionEvent) -> Action
  ) -> Self {
    button(act, label: label).answering(act: act, .send(action)) { $0 }
  }

  /// This toast with one button after its text, which runs `action` with the `action`
  /// event of `act` a press sends, where the overload above sends the action it makes of
  /// the event.
  @_disfavoredOverload
  public func onAction(
    _ act: Act, label: String? = nil, action: @escaping (ActionEvent) -> Void
  ) -> Self {
    button(act, label: label).answering(act: act, .run(action)) { $0 }
  }

  /// This toast with its button's props set: the part the four `onAction`s share.
  private func button(_ act: Act, label: String?) -> Self {
    modified { element in
      element.set("action", act.rawValue)
      element.set("label", label)
    }
  }
}

/// A glass card floating over the view in the `layer` region, centered or anchored, or a
/// sheet or drawer docked to an edge of it (`overlay`). Its children go in the card's
/// body. Its slots are `end`, drawn at the right end of the title row, and `foot`, drawn
/// in a footer bar under the body: their names are keys its children may not take
/// (`id(_:)`). A prop of a slot's name (`prop(_:_:)`) given to the overlay replaces the
/// slot's node. Its own accessible name is `accessibilityLabel(_:)` (`aria`). It never
/// takes the keyboard, and sends no events of its own.
public struct Overlay<Action>: Element {
  /// This overlay, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// An overlay titled `head` after `icon`, then `meta` in muted text, at `anchor`
  /// or docked to `side`, `size` wide (a docked one's width or height), holding
  /// `content` with `end` at the title row's right end and `foot` in a footer bar.
  public init(
    _ head: (any SpansConvertible)? = nil, icon: IconName? = nil,
    meta: (any SpansConvertible)? = nil, anchor: OverlayAnchor? = nil,
    side: OverlaySide? = nil, variant: OverlayVariant? = nil, size: OverlaySize? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>],
    @ElementBuilder<Action> end: () -> [AnyElement<Action>] = { [] },
    @ElementBuilder<Action> foot: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(
      kind: "overlay", children: content(), slots: ["end": end(), "foot": foot()])
    anyElement.set("head", head?.spans)
    anyElement.set("icon", icon)
    anyElement.set("meta", meta?.spans)
    anyElement.set("anchor", anchor)
    anyElement.set("side", side)
    anyElement.set("variant", variant)
    anyElement.set("size", size)
  }

  /// This overlay blocking the view under it, with a dim backdrop that takes the
  /// pointer, when `modal` is true (`modal`). A modal overlay is closed by the program:
  /// it never takes the keyboard.
  public func modal(_ modal: Bool = true) -> Self {
    setting("modal", modal)
  }
}
