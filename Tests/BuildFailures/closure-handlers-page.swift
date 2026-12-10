import TernSDK

enum AppAction {
  case copy
  case refresh
}

/// What the closures below change: a model that is not `Sendable`, with no actor.
final class Model {
  var count = 0
  var text = ""
}

/// A closure where the action belongs runs when the event comes, in the read loop: every
/// handler that takes an action also takes one, beside actions on one page, with what the
/// event carries handed to it, six levels down as at the top. This must build.
func page(_ model: Model, title: String) -> some Element<AppAction> {
  Col {
    // swiftlint:disable:next trailing_closure
    Button("Save", action: { model.count += 1 })
    Button("Trail") { model.count += 1 }
    Button(icon: .branch) { model.count += 1 }
    Button("Refresh", action: .refresh)
    Row {
      Text("Deploy")
    }
    .onClick { model.count += 1 }
    .onDoubleClick { model.count = 0 }
    .onMenu(.copy) { model.text = "copied" }
    // swiftlint:disable:next trailing_closure
    .onHold(.copy, action: { model.text = "held" })
    .onMenu("rerun", action: .refresh)
    Row {
      Card("Outer") {
        Col {
          Row {
            Card(title) {
              Text("Deploy")
            }
            .onClick { model.count += 1 }
          }
        }
      }
    }
    Item("Deploy")
      .onSelect { model.count += 1 }
      .onActivate { model.count += 1 }
    Attachment("log.txt")
      .onRemove { model.count += 1 }
      .onRetry { model.count += 1 }
    Editor()
      .onFocus { model.count += 1 }
      .onUndo { model.count += 1 }
    Input()
      .onClear { model.text = "" }
      .onIncrement { model.count += 1 }
      .onDecrement { model.count -= 1 }
      .onFocus { model.count += 1 }
      .onUndo { model.count += 1 }
    Select([])
      .onChange { model.text = $0 }
      .onToggle { model.text = $0 ? "open" : "shut" }
    Checklist(phases: [])
      .onActivate { model.count += 1 }
  }
}
