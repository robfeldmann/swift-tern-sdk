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

  /// A button labeled `title` after `icon`, which runs `action` when clicked: the
  /// session's read loop calls it, then gives ``SessionInput/closureRan(from:)``.
  @_disfavoredOverload
  public init(_ title: String, icon: IconName? = nil, action: @escaping () -> Void) {
    self.init(title, icon: icon)
    anyElement.handle(.click, .run(action))
  }

  /// A button labeled `title` after `icon`, which sends nothing of its own: give it a
  /// handler, or an act another node's handler answers.
  public init(_ title: String, icon: IconName? = nil) {
    anyElement = AnyElement(kind: "button")
    anyElement.set("text", title)
    anyElement.set("icon", icon)
  }

  /// A button that shows only `icon`, which sends `action` when clicked. Name it for
  /// assistive tools with ``Element/accessibilityLabel(_:)`` or ``Element/help(_:)``.
  public init(icon: IconName, action: Action) {
    self.init(icon: icon)
    anyElement.handle(.click, .send(action))
  }

  /// A button that shows only `icon`, which runs `action` when clicked.
  @_disfavoredOverload
  public init(icon: IconName, action: @escaping () -> Void) {
    self.init(icon: icon)
    anyElement.handle(.click, .run(action))
  }

  /// A button that shows only `icon` and sends nothing of its own: give it a handler,
  /// or an act another node's handler answers.
  public init(icon: IconName) {
    anyElement = AnyElement(kind: "button")
    anyElement.set("icon", icon)
  }

  /// This button showing `key` as a keycap after its label (`keys`, a list of one: the
  /// button's `keys` is a list only): `"esc"`. Display only: the program handles the key.
  public func keyboardShortcut(_ key: String) -> Self {
    setting("keys", [key])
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

/// Buttons grouped into one control (`buttons`): `joined` around related actions, `split`
/// for an action and its menu, `toolbar` for a strip of icons. Each child is a
/// ``Button`` that keeps its own act and handlers.
public struct Buttons<Action>: Element {
  /// These buttons, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The buttons `content` as one control named `label` (`label`, the group's accessible
  /// name).
  public init(
    label: String? = nil, @ElementBuilder<Action> content: () -> [AnyElement<Action>]
  ) {
    anyElement = AnyElement(kind: "buttons", children: content())
    anyElement.set("label", label)
  }

  /// These buttons drawn as `variant` (`variant`): ``ButtonsVariant/joined``,
  /// ``ButtonsVariant/split`` or ``ButtonsVariant/toolbar``.
  public func variant(_ variant: ButtonsVariant) -> Self {
    setting("variant", variant)
  }

  /// These buttons all at `size` (`size`), winning over the children's own:
  /// ``ControlSize/sm`` or ``ControlSize/md``.
  public func controlSize(_ size: ControlSize) -> Self {
    setting("size", size)
  }
}

/// An on/off control (`switch`): a pill, or a segmented control of two words. A click
/// sends a `change` event with the new state; the program sets `on` to apply it.
public struct Switch<Action>: Element {
  /// This switch, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A switch named `label` (`label`, also its accessible name; a labeled switch fills
  /// its row) that is on when `isOn` is true (`on`).
  public init(_ label: String? = nil, isOn: Bool) {
    anyElement = AnyElement(kind: "switch")
    anyElement.set("label", label)
    anyElement.set("on", isOn)
  }

  /// This switch's look (`variant`): ``SwitchVariant/compact`` or
  /// ``SwitchVariant/segment``, else the default pill.
  public func variant(_ variant: SwitchVariant) -> Self {
    setting("variant", variant)
  }

  /// This switch with `hint` as a muted line under its label (`hint`).
  public func hint(_ hint: String) -> Self {
    setting("hint", hint)
  }

  /// This segment switch with `off` and `on` as the words of its two sides (`labels`),
  /// off first. The other looks ignore them.
  public func labels(off: String, on: String) -> Self {
    setting("labels", [off, on])
  }

  /// This switch dimmed and inert, flipping nothing, when `disabled` is true
  /// (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    setting("disabled", disabled)
  }

  /// This switch dimmed and inert, with `reason` as its tooltip (`disabled`).
  public func disabled(reason: String) -> Self {
    setting("disabled", reason)
  }

  /// This switch sending what `action` makes of its new state when the user flips it (the
  /// `change` event's `value`). The later of two handlers for one event wins.
  public func onChange(_ action: @escaping (Bool) -> Action) -> Self {
    onChange(.send(action))
  }

  /// This switch running `action` with its new state when the user flips it, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onChange(_ action: @escaping (Bool) -> Void) -> Self {
    onChange(.run(action))
  }

  /// The body of both `onChange`s.
  private func onChange(_ response: Response<Bool, Action>) -> Self {
    answering(.change, response) { event in
      guard case .change(let change) = event, case .bool(let isOn)? = change.value else {
        return nil
      }
      return isOn
    }
  }
}

/// A value picked along a track (`slider`), or two for a range. Releasing a drag, or a
/// click on the track, sends a `change` event with the new value; the program sets
/// `value` to apply it.
public struct Slider<Action>: Element {
  /// This slider, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A slider named `label` (`label`) at `value` (`value`), between the ends of `bounds`
  /// (`min` and `max`; 0 to 100 without) and moving by `step` (`step`; a hundredth of the
  /// span's order of magnitude without).
  public init(
    _ label: String? = nil, value: Double, in bounds: ClosedRange<Double>? = nil,
    step: Double? = nil
  ) {
    anyElement = AnyElement(kind: "slider")
    anyElement.set("label", label)
    anyElement.set("value", value)
    Self.bound(&anyElement, bounds, step)
  }

  /// A range slider named `label` (`label`) with two thumbs, at `values` (`value`, a
  /// pair), between the ends of `bounds` (`min` and `max`) and moving by `step` (`step`).
  public init(
    _ label: String? = nil, values: ClosedRange<Double>,
    in bounds: ClosedRange<Double>? = nil,
    step: Double? = nil
  ) {
    anyElement = AnyElement(kind: "slider")
    anyElement.set("label", label)
    anyElement.set("value", [values.lowerBound, values.upperBound])
    Self.bound(&anyElement, bounds, step)
  }

  private static func bound(
    _ element: inout AnyElement<Action>, _ bounds: ClosedRange<Double>?, _ step: Double?
  ) {
    element.set("min", bounds?.lowerBound)
    element.set("max", bounds?.upperBound)
    element.set("step", step)
  }

  /// This slider writing its number after `unit` (`unit`): `%`, `°` and a few more sit
  /// against it, any other after a space. Only for the ``SliderFormat/number`` format.
  public func unit(_ unit: String) -> Self {
    setting("unit", unit)
  }

  /// This slider reading its value as `format` (`format`).
  public func format(_ format: SliderFormat) -> Self {
    setting("format", format)
  }

  /// This slider with `ticks` under its track (`ticks`).
  public func ticks(_ ticks: SliderTicks) -> Self {
    setting("ticks", ticks)
  }

  /// This slider's look (`variant`): ``SliderVariant/accent``, else the default row.
  public func variant(_ variant: SliderVariant) -> Self {
    setting("variant", variant)
  }

  /// This slider dimmed and inert, its thumbs not moving, when `disabled` is true
  /// (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    setting("disabled", disabled)
  }

  /// This slider dimmed and inert, with `reason` as its tooltip (`disabled`).
  public func disabled(reason: String) -> Self {
    setting("disabled", reason)
  }

  /// This slider sending what `action` makes of its new value when the user moves its one
  /// thumb (the `change` event's `value`). The later of two handlers for one event wins.
  public func onChange(_ action: @escaping (Double) -> Action) -> Self {
    onChange(.send(action))
  }

  /// This slider running `action` with its new value when the user moves its one thumb,
  /// where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onChange(_ action: @escaping (Double) -> Void) -> Self {
    onChange(.run(action))
  }

  /// The body of both `onChange`s.
  private func onChange(_ response: Response<Double, Action>) -> Self {
    answering(.change, response) { event in
      guard case .change(let change) = event else {
        return nil
      }
      return change.value?.asDouble
    }
  }

  /// This range slider sending what `action` makes of its new values, low to high, when
  /// the user moves a thumb (the `change` event's `value`, a pair).
  /// The later of two handlers for one event wins.
  public func onRangeChange(_ action: @escaping (ClosedRange<Double>) -> Action) -> Self {
    onRangeChange(.send(action))
  }

  /// This range slider running `action` with its new values, low to high, when the user
  /// moves a thumb, where the overload above sends an action made of them.
  @_disfavoredOverload
  public func onRangeChange(_ action: @escaping (ClosedRange<Double>) -> Void) -> Self {
    onRangeChange(.run(action))
  }

  /// The body of both `onRangeChange`s.
  private func onRangeChange(_ response: Response<ClosedRange<Double>, Action>) -> Self {
    answering(.change, response) { event in
      guard case .change(let change) = event, case .array(let pair)? = change.value,
        pair.count == 2, let low = pair[0].asDouble, let high = pair[1].asDouble,
        low <= high
      else {
        return nil
      }
      return low...high
    }
  }
}

/// A value picked from a menu of options (`select`), optionally narrowed by a search. A
/// pick sends a `change` event with the option's value, then a `toggle` that closes the
/// menu; the program sets `value` to apply the pick.
public struct Select<Action>: Element {
  /// This select, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A select of `options` (`options`, in order) whose current value is `selection`
  /// (`value`; the trigger shows its placeholder without one).
  public init(_ options: [SelectOption], selection: String? = nil) {
    anyElement = AnyElement(kind: "select")
    anyElement.set("options", options)
    anyElement.set("value", selection)
  }

  /// This select with `label` muted before its value on the trigger (`label`), which is
  /// also its accessible name unless ``Element/accessibilityLabel(_:)`` gives one.
  public func label(_ label: String) -> Self {
    setting("label", label)
  }

  /// This select showing `placeholder` on its trigger without a value, and on its search
  /// line without a query (`placeholder`).
  public func placeholder(_ placeholder: String) -> Self {
    setting("placeholder", placeholder)
  }

  /// This select's look (`variant`): ``SelectVariant/quiet``, else the framed field.
  public func variant(_ variant: SelectVariant) -> Self {
    setting("variant", variant)
  }

  /// This select's size (`size`): ``ControlSize/sm`` or ``ControlSize/md``.
  public func controlSize(_ size: ControlSize) -> Self {
    setting("size", size)
  }

  /// This select dimmed and inert, opening nothing, when `disabled` is true
  /// (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    setting("disabled", disabled)
  }

  /// This select dimmed and inert, with `reason` as its trigger's tooltip (`disabled`).
  public func disabled(reason: String) -> Self {
    setting("disabled", reason)
  }

  /// This select with its menu showing when `open` is true (`open`): the keyboard state
  /// the program drives, which wins over the pointer's open or close.
  public func open(_ on: Bool = true) -> Self {
    setting("open", on)
  }

  /// This select with the option whose value is `value` highlighted (`active`): the
  /// keyboard cursor. Ignored when no option has it.
  public func active(_ value: String?) -> Self {
    setting("active", value)
  }

  /// This select a combobox with a search line when `search` is true (`search`).
  public func search(_ search: Bool = true) -> Self {
    setting("search", search)
  }

  /// This select with `query` drawn in its search line, the hits marked in the labels
  /// (`query`).
  public func query(_ query: String) -> Self {
    setting("query", query)
  }

  /// This select with the search caret at `cursor` UTF-16 units into the query
  /// (`cursor`).
  public func cursor(_ cursor: Int) -> Self {
    setting("cursor", cursor)
  }

  /// This select counting `total` options in the whole set (`total`): with a query the
  /// count reads `<options shown> of <total>`.
  public func total(_ total: Int) -> Self {
    setting("total", total)
  }

  /// This select showing `text` in its menu when it has no options (`empty`).
  public func emptyText(_ text: String) -> Self {
    setting("empty", text)
  }

  /// This select sending what `action` makes of the value of the option the user picks
  /// (the `change` event's `value`), only when it differs from the value shown.
  /// The later of two handlers for one event wins.
  public func onChange(_ action: @escaping (String) -> Action) -> Self {
    onChange(.send(action))
  }

  /// This select running `action` with the value of the option the user picks, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onChange(_ action: @escaping (String) -> Void) -> Self {
    onChange(.run(action))
  }

  /// The body of both `onChange`s.
  private func onChange(_ response: Response<String, Action>) -> Self {
    answering(.change, response) { event in
      guard case .change(let change) = event, case .string(let value)? = change.value
      else {
        return nil
      }
      return value
    }
  }

  /// This select sending what `action` makes of whether the menu is now open when the
  /// pointer opens or closes it (the `toggle` event's `open`).
  /// The later of two handlers for one event wins.
  public func onToggle(_ action: @escaping (Bool) -> Action) -> Self {
    onToggle(.send(action))
  }

  /// This select running `action` with whether the menu is now open, where the overload
  /// above sends an action made of it.
  @_disfavoredOverload
  public func onToggle(_ action: @escaping (Bool) -> Void) -> Self {
    onToggle(.run(action))
  }

  /// The body of both `onToggle`s.
  private func onToggle(_ response: Response<Bool, Action>) -> Self {
    answering(.toggle, response) { event in
      guard case .toggle(let toggle) = event else {
        return nil
      }
      return toggle.open
    }
  }
}

/// A one-time code entered cell by cell (`otp`). The program owns every key: it sets
/// `text` and `cursor`; a click on a cell sends `action` `focus` with the cell.
public struct Otp<Action>: Element {
  /// This code, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A code of `length` cells (`length`, clamped to 1...12; six without) holding `text`
  /// (`text`, one character per cell; none sent without, so empty).
  public init(_ text: String? = nil, length: Int? = nil) {
    anyElement = AnyElement(kind: "otp")
    anyElement.set("text", text)
    anyElement.set("length", length)
  }

  /// This code with `size` cells to a group (`group`), a dash between groups; `0`, or at
  /// least the length, draws one group.
  public func group(_ size: Int) -> Self {
    setting("group", size)
  }

  /// This code with the active cell at `cell`, 0-based (`cursor`): accent ring, plus the
  /// caret when it is empty. It is clamped to the first empty cell.
  public func cursor(_ cell: Int) -> Self {
    setting("cursor", cell)
  }

  /// This code with no active cell (`cursor`, `false`).
  public func withoutCursor() -> Self {
    setting("cursor", false)
  }

  /// This code's look (`variant`).
  public func variant(_ variant: OtpVariant) -> Self {
    setting("variant", variant)
  }

  /// This code hiding what was typed as `mask` says (`mask`).
  public func mask(_ mask: OtpMask) -> Self {
    setting("mask", mask)
  }

  /// This code ringed as `state` (`state`), or with none when `state` is nil.
  public func state(_ state: OtpState?) -> Self {
    setting("state", state)
  }

  /// This code with `hint` as a quiet line under its cells (`hint`): where the code went,
  /// a resend countdown, the error. It takes the state's color.
  public func hint(_ hint: String) -> Self {
    setting("hint", hint)
  }

  /// This code dimmed and inert when `disabled` is true (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    setting("disabled", disabled)
  }

  /// This code dimmed and inert, with `reason` as its reason (`disabled`).
  public func disabled(reason: String) -> Self {
    setting("disabled", reason)
  }

  /// This code sending what `action` makes of the cell the caret went to when the user
  /// clicks a cell (the `action` event `focus`'s `value`): the clicked one, or the first
  /// empty cell. The later of two handlers for one event wins.
  public func onFocus(_ action: @escaping (Int) -> Action) -> Self {
    onFocus(.send(action))
  }

  /// This code running `action` with the cell the caret went to when the user clicks a
  /// cell, where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onFocus(_ action: @escaping (Int) -> Void) -> Self {
    onFocus(.run(action))
  }

  /// The body of both `onFocus`s.
  private func onFocus(_ response: Response<Int, Action>) -> Self {
    answering(act: "focus", response) { event in
      guard case .integer(let cell)? = event.value else {
        return nil
      }
      return cell
    }
  }
}

/// A control with a name, a note and a state around the control it holds (`field`): a
/// `stacked` form row, a settings `row`, or a `grid` form's label column. Its control
/// (an ``Input``, a ``Select``, a ``Switch``) keeps its own props and events; the field
/// draws the label and the note and rings the control when it has an `error` or a
/// `warning`.
public struct Field<Action>: Element {
  /// This field, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A field around `content`, named `label` (`label`: a string or spans), drawn as
  /// `variant`.
  public init(
    _ label: (any SpansConvertible)? = nil, variant: FieldVariant? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>]
  ) {
    anyElement = AnyElement(kind: "field", children: content())
    anyElement.set("label", label?.spans)
    anyElement.set("variant", variant)
  }

  /// This field with `hint` as its help line (`hint`: a string or spans), hidden while an
  /// error or a warning shows.
  public func hint(_ hint: some SpansConvertible) -> Self {
    setting("hint", hint.spans)
  }

  /// This field with `message` as an error note (`error`: a string or spans) and a ring
  /// on its control. It wins over a warning.
  public func error(_ message: some SpansConvertible) -> Self {
    setting("error", message.spans)
  }

  /// This field in the error state when `isError` is true, with no note (`error`, a
  /// boolean).
  public func error(_ isError: Bool = true) -> Self {
    setting("error", isError)
  }

  /// This field with `message` as a warning note (`warning`: a string or spans) and a
  /// ring on its control. Ignored while an error is set.
  public func warning(_ message: some SpansConvertible) -> Self {
    setting("warning", message.spans)
  }

  /// This field in the warning state when `isWarning` is true, with no note (`warning`, a
  /// boolean).
  public func warning(_ isWarning: Bool = true) -> Self {
    setting("warning", isWarning)
  }

  /// This field marking its label with a `*` when `required` is true (`required`).
  /// Display only: validating is the program's.
  public func required(_ required: Bool = true) -> Self {
    setting("required", required)
  }

  /// This ``FieldVariant/grid`` field with its label column `width` wide (`labelWidth`):
  /// in character cells or a fraction of the field. Give every field of one form the
  /// same value.
  public func labelWidth(_ width: Extent) -> Self {
    setting("labelWidth", width)
  }
}
