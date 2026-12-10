import TernSDK

/// A page whose action is a function takes closures where the action belongs as its
/// actions: the closure handlers, disfavored, are not ambiguous with them, those of the
/// kinds' own handlers and of the icon button among them. This must build.
func page() -> some Element<() -> Void> {
  Col {
    // swiftlint:disable:next trailing_closure
    Button("Go", action: {})
    Button("Trail") {}
    Row {
      Text("Deploy")
    }
    .onClick {}
    // swiftlint:disable:next trailing_closure
    .onDoubleClick({})
    // swiftlint:disable:next trailing_closure
    .onMenu(.copy, action: {})
    // swiftlint:disable:next trailing_closure
    .onHold(.copy, action: {})
    // swiftlint:disable:next trailing_closure
    Button(icon: .branch, action: {})
    Item("Deploy")
      .onSelect {}
      .onActivate {}
    Attachment("log.txt")
      .onRemove {}
      .onRetry {}
    Editor()
      .onFocus {}
      .onUndo {}
    Input()
      .onClear {}
      .onIncrement {}
      .onDecrement {}
      .onFocus {}
      .onUndo {}
    Checklist(phases: [])
      .onActivate {}
  }
}
