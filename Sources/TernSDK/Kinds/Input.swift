import TernWire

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

  /// This button showing `key` as a keycap after its label (`keys`, one string): `"esc"`.
  /// Display only: the program handles the key.
  public func keyboardShortcut(_ key: String) -> Self {
    setting("keys", key)
  }

  /// This button showing `keys` as keycaps after its label (`keys`, a list, even of one
  /// key): `["r"]`. Display only: the program handles the keys.
  public func keyboardShortcut(_ keys: [String]) -> Self {
    setting("keys", keys)
  }

  /// This button showing the keys `first`, `second` and `more` as keycaps after its label
  /// (`keys`, a list): `"cmd", "enter"`. Display only: the program handles the keys.
  public func keyboardShortcut(_ first: String, _ second: String, _ more: String...)
    -> Self
  {
    setting("keys", [first, second] + more)
  }

  /// This button's look (`variant`): ``ButtonVariant/primary``, ``ButtonVariant/quiet``
  /// or ``ButtonVariant/danger``, else the default.
  public func variant(_ variant: ButtonVariant) -> Self {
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
