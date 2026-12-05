import TernWire

/// Text in one style (`text`).
public struct Text<Action>: Element {
  /// This text, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The text `text`.
  public init(_ text: String) {
    anyElement = AnyElement(kind: .text)
    anyElement.set("text", text)
  }
}

/// A button that sends an `action` event when clicked (`button`): its `actions.click`, or
/// `click` when it names none.
public struct Button<Action>: Element {
  /// This button, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A button labeled `title` after `icon`, which sends `action` when clicked.
  public init(_ title: String, icon: IconName? = nil, action: Action) {
    self.init(title, icon: icon)
    anyElement.handle(.click, .send(action))
  }

  /// A button labeled `title` after `icon`, which sends nothing of its own: give it a
  /// handler, or an act another node's handler answers.
  public init(_ title: String, icon: IconName? = nil) {
    anyElement = AnyElement(kind: "button")
    anyElement.set("text", title)
    anyElement.set("icon", icon)
  }

  /// This button showing `keys` as keycaps after its label (`keys`). Display only: the
  /// program handles the keys.
  public func keyboardShortcut(_ keys: String...) -> Self {
    setting("keys", keys)
  }

  /// This button's look (`variant`): ``Variant/primary``, ``Variant/quiet`` or
  /// ``Variant/danger``, else the default.
  public func variant(_ variant: Variant) -> Self {
    setting("variant", variant)
  }

  /// This button's size (`size`): ``ControlSize/sm`` for rows and inline use, else
  /// ``ControlSize/md``.
  public func controlSize(_ size: ControlSize) -> Self {
    setting("size", size)
  }

  /// This button drawn as a pressed toggle when `pressed` is true (`on`).
  public func pressed(_ pressed: Bool = true) -> Self {
    setting("on", pressed)
  }

  /// This button dimmed and inert, sending nothing, when `disabled` is true (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    setting("disabled", disabled)
  }

  /// This button dimmed and inert, with `reason` as its tooltip (`disabled`).
  public func disabled(reason: String) -> Self {
    setting("disabled", reason)
  }

  /// This button with a spinner, sending nothing, when `busy` is true (`busy`).
  public func busy(_ busy: Bool = true) -> Self {
    setting("busy", busy)
  }
}

/// A row of tabs, one of them active (`tabs`). Picking a tab sends a `select` event
/// naming it; the program makes it active.
public struct Tabs<Action>: Element {
  /// These tabs, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The tabs `items` in order, the one whose id is `selection` active.
  public init(_ items: [Tab], selection: String?) {
    anyElement = AnyElement(kind: "tabs")
    anyElement.props["items"] = .array(items.map { $0.json })
    anyElement.set("active", selection)
  }

  /// These tabs' look (`variant`): ``Variant/segmented``, else ``Variant/underline``.
  public func variant(_ variant: Variant) -> Self {
    setting("variant", variant)
  }

  /// These tabs sending what `action` makes of the id of the tab the user picks (the
  /// `select` event's `item`).
  public func onSelect(_ action: @escaping (String) -> Action) -> Self {
    modified { element in
      element.handle(
        .event(.select),
        .derive { event in
          guard case .select(let selection) = event, case .string(let id) = selection.item
          else {
            return nil
          }
          return action(id)
        })
    }
  }
}
