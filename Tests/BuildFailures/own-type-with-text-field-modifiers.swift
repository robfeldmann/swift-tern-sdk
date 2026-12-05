import TernSDK

/// A program's own type is not a text field or a day picker: `cursor`, `readonly` and
/// `earliest` are modifiers of `Editor`, `Input`, `CalendarView` and `DateView` only.
struct Mine<Action>: Element {
  var anyElement: AnyElement<Action>
}

let plain = Mine<Never>(anyElement: AnyElement(Text("plain")))

func cursor() -> Mine<Never> {
  plain.cursor(3)  // error: has no member 'cursor'
}

func readonly() -> Mine<Never> {
  plain.readonly()  // error: has no member 'readonly'
}

func earliest() -> Mine<Never> {
  plain.earliest("2026-01-01")  // error: has no member 'earliest'
}
