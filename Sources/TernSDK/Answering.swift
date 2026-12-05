import TernWire

extension Element {
  /// This node sending what `action` makes of the event named `name` when it carries
  /// something `action` reads: the one body each kind's `on<Event>` modifier has.
  func answering(_ name: EventName, _ action: @escaping (Event) -> Action?) -> Self {
    modified { $0.handle(.event(name), .derive(action)) }
  }

  /// This node sending what `action` makes of the `action` event of `act` when it carries
  /// something `action` reads.
  func answering(act: Act, _ action: @escaping (ActionEvent) -> Action?) -> Self {
    answering(.act(act), action)
  }

  /// This node sending what `action` makes of the `action` event `trigger` answers, as a
  /// click, when it carries something `action` reads.
  func answering(_ trigger: Trigger, _ action: @escaping (ActionEvent) -> Action?) -> Self
  {
    modified {
      $0.handle(
        trigger,
        .derive { event in
          guard case .action(let payload) = event else {
            return nil
          }
          return action(payload)
        })
    }
  }

  /// This node sending what `action` makes of the `toggle` event's `collapsed`: the body
  /// of the `onToggle` of each kind that folds.
  func answeringCollapsed(_ action: @escaping (Bool) -> Action) -> Self {
    answering(.toggle) { event in
      guard case .toggle(let toggle) = event, let collapsed = toggle.collapsed else {
        return nil
      }
      return action(collapsed)
    }
  }
}

extension JSONValue {
  /// The number this value is, whether the terminal wrote it as an integer or not.
  var asDouble: Double? {
    switch self {
    case .integer(let integer): Double(integer)
    case .number(let number): number
    default: nil
    }
  }
}
