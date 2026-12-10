import TernWire

/// A calendar to pick a day or a range from (`calendar`): a month grid, or presets beside
/// a week strip. A pick sends a `change` event; the program sets `value` to apply it.
public struct CalendarView<Action>: Element {
  /// This calendar, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A calendar whose selection is `selection` (`value`; none without).
  public init(_ selection: CalendarValue? = nil) {
    anyElement = AnyElement(kind: "calendar")
    anyElement.set("value", selection)
  }

  /// This calendar's look (`variant`): ``CalendarVariant/week`` or the month grid.
  public func variant(_ variant: CalendarVariant) -> Self {
    setting("variant", variant)
  }

  /// This ``CalendarVariant/week`` calendar with `presets` in the column beside its strip
  /// (`presets`); an empty list hides the column.
  public func presets(_ presets: [CalendarPreset]) -> Self {
    setting("presets", presets)
  }

  /// This calendar with the preset whose id is `id` active (`preset`), which wins over
  /// the user's choice.
  public func preset(_ id: String?) -> Self {
    setting("preset", id)
  }

  /// This calendar sending what `action` makes of the id of the preset the user chooses
  /// (the `select` event's `item`). Set `value` and `preset` to apply it.
  /// The later of two handlers for one event wins.
  public func onSelect(_ action: @escaping (String) -> Action) -> Self {
    onSelect(.send(action))
  }

  /// This calendar running `action` with the id of the preset the user chooses, where
  /// the overload above sends an action made of it.
  @_disfavoredOverload
  public func onSelect(_ action: @escaping (String) -> Void) -> Self {
    onSelect(.run(action))
  }

  /// The body of both `onSelect`s.
  private func onSelect(_ response: Response<String, Action>) -> Self {
    answering(.select, response) { event in
      guard case .select(let selection) = event, case .string(let id) = selection.item
      else {
        return nil
      }
      return id
    }
  }

  /// This calendar choosing a range of two days instead of one (`range`).
  public func range(_ range: Bool = true) -> Self {
    setting("range", range)
  }

  /// This calendar showing `month`, `"YYYY-MM"` (`month`). The user's ‹ › step locally;
  /// this wins.
  public func month(_ month: String) -> Self {
    setting("month", month)
  }

  /// This calendar ringing `day` as today (`today`), else the system's local date.
  public func today(_ day: String) -> Self {
    setting("today", day)
  }

  /// This calendar refusing days before `day` (`min`), which it dims.
  /// A day picker takes no size bounds: its `min` and `max` are always days.
  public func earliest(_ day: String?) -> Self {
    setting("min", day)
  }

  /// This calendar refusing days after `day` (`max`), which it dims.
  public func latest(_ day: String?) -> Self {
    setting("max", day)
  }

  /// This calendar's month grid starting its weeks on `day` (`weekStart`).
  public func weekStart(_ day: CalendarWeekStart) -> Self {
    setting("weekStart", day)
  }

  /// This calendar with a dot on each of `marks` (`marks`).
  public func marks(_ marks: [CalendarMark]) -> Self {
    setting("marks", marks)
  }

  /// This calendar with `cursor` as the day its keys are on, drawn with a focus ring
  /// (`cursor`).
  public func cursor(_ day: String) -> Self {
    setting("cursor", day)
  }

  /// This calendar with `note` as a muted line under its days (`note`): a count, a hint.
  public func note(_ note: String) -> Self {
    setting("note", note)
  }

  /// This calendar sending what `action` makes of the selection the user picks (the
  /// `change` event's `value`): a day, or a range's two ends, sorted.
  /// The later of two handlers for one event wins.
  public func onChange(_ action: @escaping (CalendarValue) -> Action) -> Self {
    answeringCalendarChange(.send(action))
  }

  /// This calendar running `action` with the selection the user picks, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onChange(_ action: @escaping (CalendarValue) -> Void) -> Self {
    answeringCalendarChange(.run(action))
  }

  /// This calendar sending what `action` makes of the month, `"YYYY-MM"`, the user
  /// stepped to with ‹ › (`action` `month`'s `value`). Load that month's marks if you
  /// draw them. The later of two handlers for one event wins.
  public func onMonthChange(_ action: @escaping (String) -> Action) -> Self {
    answeringMonth(.send(action))
  }

  /// This calendar running `action` with the month the user stepped to, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onMonthChange(_ action: @escaping (String) -> Void) -> Self {
    answeringMonth(.run(action))
  }

  /// Not for a day picker: its `min` and `max` are the days it accepts, which
  /// ``earliest(_:)`` and ``latest(_:)`` set, so it takes no size bounds. This overload
  /// is deprecated to say so at the call, and writes nothing; code generic over
  /// `some Element` still reaches the common `frame`.
  @available(
    *, deprecated,
    message: "a day picker's min and max are days: use earliest(_:) and latest(_:)"
  )
  public func frame(
    minWidth: Extent? = nil, minHeight: Extent? = nil,
    maxWidth: Extent? = nil, maxHeight: Extent? = nil
  ) -> Self {
    self
  }
}

/// A field that opens a calendar to pick a day or a range from (`date`). A pick sends a
/// `change` event and then a `toggle` that closes the popover.
public struct DateView<Action>: Element {
  /// This date field, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A date field whose selection is `selection` (`value`; none without).
  public init(_ selection: CalendarValue? = nil) {
    anyElement = AnyElement(kind: "date")
    anyElement.set("value", selection)
  }

  /// This date field with its popover showing when `open` is true (`open`). A click on
  /// the field flips it locally; this wins.
  public func open(_ on: Bool = true) -> Self {
    setting("open", on)
  }

  /// This date field showing `placeholder` without a selection (`placeholder`).
  public func placeholder(_ placeholder: String) -> Self {
    setting("placeholder", placeholder)
  }

  /// This date field sending what `action` makes of whether its popover is now open when
  /// it opens or closes (the `toggle` event's `collapsed`, negated).
  /// The later of two handlers for one event wins.
  public func onToggle(_ action: @escaping (Bool) -> Action) -> Self {
    onToggle(.send(action))
  }

  /// This date field running `action` with whether its popover is now open, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onToggle(_ action: @escaping (Bool) -> Void) -> Self {
    onToggle(.run(action))
  }

  /// The body of both `onToggle`s.
  private func onToggle(_ response: Response<Bool, Action>) -> Self {
    answering(.toggle, response) { event in
      guard case .toggle(let toggle) = event, let collapsed = toggle.collapsed else {
        return nil
      }
      return !collapsed
    }
  }

  /// This date field choosing a range of two days instead of one (`range`).
  public func range(_ range: Bool = true) -> Self {
    setting("range", range)
  }

  /// This date field showing `month`, `"YYYY-MM"` (`month`). The user's ‹ › step locally;
  /// this wins.
  public func month(_ month: String) -> Self {
    setting("month", month)
  }

  /// This date field ringing `day` as today (`today`), else the system's local date.
  public func today(_ day: String) -> Self {
    setting("today", day)
  }

  /// This date field refusing days before `day` (`min`), which it dims.
  /// A day picker takes no size bounds: its `min` and `max` are always days.
  public func earliest(_ day: String?) -> Self {
    setting("min", day)
  }

  /// This date field refusing days after `day` (`max`), which it dims.
  public func latest(_ day: String?) -> Self {
    setting("max", day)
  }

  /// This date field's month grid starting its weeks on `day` (`weekStart`).
  public func weekStart(_ day: CalendarWeekStart) -> Self {
    setting("weekStart", day)
  }

  /// This date field with a dot on each of `marks` (`marks`).
  public func marks(_ marks: [CalendarMark]) -> Self {
    setting("marks", marks)
  }

  /// This date field with `cursor` as the day its keys are on, drawn with a focus ring
  /// (`cursor`).
  public func cursor(_ day: String) -> Self {
    setting("cursor", day)
  }

  /// This date field with `note` as a muted line under its days (`note`): a count, a
  /// hint.
  public func note(_ note: String) -> Self {
    setting("note", note)
  }

  /// This date field sending what `action` makes of the selection the user picks (the
  /// `change` event's `value`): a day, or a range's two ends, sorted.
  /// The later of two handlers for one event wins.
  public func onChange(_ action: @escaping (CalendarValue) -> Action) -> Self {
    answeringCalendarChange(.send(action))
  }

  /// This date field running `action` with the selection the user picks, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onChange(_ action: @escaping (CalendarValue) -> Void) -> Self {
    answeringCalendarChange(.run(action))
  }

  /// This date field sending what `action` makes of the month, `"YYYY-MM"`, the user
  /// stepped to with ‹ › (`action` `month`'s `value`). Load that month's marks if you
  /// draw them. The later of two handlers for one event wins.
  public func onMonthChange(_ action: @escaping (String) -> Action) -> Self {
    answeringMonth(.send(action))
  }

  /// This date field running `action` with the month the user stepped to, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onMonthChange(_ action: @escaping (String) -> Void) -> Self {
    answeringMonth(.run(action))
  }

  /// Not for a day picker: its `min` and `max` are the days it accepts, which
  /// ``earliest(_:)`` and ``latest(_:)`` set, so it takes no size bounds. This overload
  /// is deprecated to say so at the call, and writes nothing; code generic over
  /// `some Element` still reaches the common `frame`.
  @available(
    *, deprecated,
    message: "a day picker's min and max are days: use earliest(_:) and latest(_:)"
  )
  public func frame(
    minWidth: Extent? = nil, minHeight: Extent? = nil,
    maxWidth: Extent? = nil, maxHeight: Extent? = nil
  ) -> Self {
    self
  }
}

extension Element {
  /// This calendar or date field answering the `change` event with `response` to the
  /// selection it carries.
  fileprivate func answeringCalendarChange(_ response: Response<CalendarValue, Action>)
    -> Self
  {
    answering(.change, response) { event in
      guard case .change(let change) = event else {
        return nil
      }
      return CalendarValue(change.value)
    }
  }

  /// This calendar or date field answering `action` `month` with `response` to the month
  /// it carries.
  fileprivate func answeringMonth(_ response: Response<String, Action>) -> Self {
    answering(act: "month", response) { event in
      guard case .string(let month)? = event.value else {
        return nil
      }
      return month
    }
  }
}
