import TernWire

extension AnyElement {
  /// Adds a handler that sends what `action` makes of the `toggle` event's `collapsed`:
  /// the body of the `onToggle` of each kind that folds.
  mutating func handleCollapsed(_ action: @escaping (Bool) -> Action) {
    handle(
      .event(.toggle),
      .derive { event in
        guard case .toggle(let toggle) = event, let collapsed = toggle.collapsed else {
          return nil
        }
        return action(collapsed)
      })
  }
}
