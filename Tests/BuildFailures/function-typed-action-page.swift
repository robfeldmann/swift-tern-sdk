import TernSDK

/// A page whose action is a function takes closures where the action belongs: the SDK's
/// unavailable closure overloads are not chosen for it. This must build.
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
  }
}
