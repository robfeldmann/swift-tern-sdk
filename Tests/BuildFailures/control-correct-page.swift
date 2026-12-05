import TernSDK

enum AppAction {
  case cancel
  case refresh
  case save
}

/// The pages of the other cases, written correctly: this one must build.
func page() -> some Element<AppAction> {
  Col {
    Row {
      Card("Deploy") {
        Button("Cancel", action: .cancel)
        "A bare string"
      }.onClick(.cancel)
    }.onClick(.refresh)
    Button("Save", action: .save)
    Button("Refresh", action: .refresh).hovercard(Text("Reloads the list"))
  }
}

/// The typed page of a node whose type is not written: its action is the program's.
func typed() -> Page<AppAction> {
  let col = Col { Button("Save", action: AppAction.save) }
  return Page(main: col)
}
