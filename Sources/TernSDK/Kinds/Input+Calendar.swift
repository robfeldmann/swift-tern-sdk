import TernWire

/// What the day pickers, ``CalendarView`` and ``DateView``, share: a selection of a day or
/// a range, the month shown, the days that can be picked, marks and a note. Days are
/// written `"YYYY-MM-DD"` and months `"YYYY-MM"`.
public protocol DayPicker: Element {}

extension DayPicker {
  /// This picker choosing a range of two days instead of one (`range`).
  public func range(_ range: Bool = true) -> Self {
    setting("range", range)
  }

  /// This picker showing `month`, `"YYYY-MM"` (`month`). The user's ‹ › step locally;
  /// this wins.
  public func month(_ month: String) -> Self {
    setting("month", month)
  }

  /// This picker ringing `day` as today (`today`), else the system's local date.
  public func today(_ day: String) -> Self {
    setting("today", day)
  }

  /// This picker refusing days before `day` (`min`), which it dims.
  public func earliest(_ day: String?) -> Self {
    setting("min", day)
  }

  /// This picker refusing days after `day` (`max`), which it dims.
  public func latest(_ day: String?) -> Self {
    setting("max", day)
  }

  /// This picker's month grid starting its weeks on `day` (`weekStart`).
  public func weekStart(_ day: WeekStart) -> Self {
    setting("weekStart", day)
  }

  /// This picker with a dot on each of `marks` (`marks`).
  public func marks(_ marks: [CalendarMark]) -> Self {
    setting("marks", marks)
  }

  /// This picker with `cursor` as the day its keys are on, drawn with a focus ring
  /// (`cursor`).
  public func cursor(_ day: String) -> Self {
    setting("cursor", day)
  }

  /// This picker with `note` as a muted line under its days (`note`): a count, a hint.
  public func note(_ note: String) -> Self {
    setting("note", note)
  }

  /// This picker sending what `action` makes of the selection the user picks (the
  /// `change` event's `value`): a day, or a range's two ends, sorted.
  public func onChange(_ action: @escaping (DaySelection) -> Action) -> Self {
    answering(.change) { event in
      guard case .change(let change) = event, let selection = DaySelection(change.value)
      else {
        return nil
      }
      return action(selection)
    }
  }

  /// This picker sending what `action` makes of the month, `"YYYY-MM"`, the user stepped
  /// to with ‹ › (`action` `month`'s `value`). Load that month's marks if you draw them.
  public func onMonthChange(_ action: @escaping (String) -> Action) -> Self {
    answering(act: "month") { event in
      guard case .string(let month)? = event.value else {
        return nil
      }
      return action(month)
    }
  }
}

/// A calendar to pick a day or a range from (`calendar`): a month grid, or presets beside
/// a week strip. A pick sends a `change` event; the program sets `value` to apply it.
public struct CalendarView<Action>: Element, DayPicker {
  /// This calendar, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A calendar whose selection is `selection` (`value`; none without).
  public init(_ selection: DaySelection? = nil) {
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
  public func onSelect(_ action: @escaping (String) -> Action) -> Self {
    answering(.select) { event in
      guard case .select(let selection) = event, case .string(let id) = selection.item
      else {
        return nil
      }
      return action(id)
    }
  }
}

/// A field that opens a calendar to pick a day or a range from (`date`). A pick sends a
/// `change` event and then a `toggle` that closes the popover.
public struct DateView<Action>: Element, DayPicker {
  /// This date field, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A date field whose selection is `selection` (`value`; none without).
  public init(_ selection: DaySelection? = nil) {
    anyElement = AnyElement(kind: "date")
    anyElement.set("value", selection)
  }

  /// This date field with its popover showing when `open` is true (`open`). A click on
  /// the field flips it locally; this wins.
  public func open(_ open: Bool) -> Self {
    setting("open", open)
  }

  /// This date field showing `placeholder` without a selection (`placeholder`).
  public func placeholder(_ placeholder: String) -> Self {
    setting("placeholder", placeholder)
  }

  /// This date field sending what `action` makes of whether its popover is now open when
  /// it opens or closes (the `toggle` event's `collapsed`, negated).
  public func onToggle(_ action: @escaping (Bool) -> Action) -> Self {
    answering(.toggle) { event in
      guard case .toggle(let toggle) = event, let collapsed = toggle.collapsed else {
        return nil
      }
      return action(!collapsed)
    }
  }
}
