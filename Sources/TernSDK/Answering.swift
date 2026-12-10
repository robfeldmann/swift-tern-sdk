import TernWire

/// What a handler does with what its event carries (its payload): send the action made of
/// it, or run a closure with it. Each handler has two public overloads, one taking an
/// action and one a closure, and both give one of these to the handler's body, which
/// reads the payload from the event once for both.
struct Response<Payload, Action> {
  /// What the handler gives for `payload`.
  let outcome: (Payload) -> Outcome<Action>

  /// Sends the action `make` makes of the payload.
  static func send(_ make: @escaping (Payload) -> Action) -> Self {
    Self { .send(make($0)) }
  }

  /// Runs `body` with the payload, once the session's owner calls it.
  static func run(_ body: @escaping (Payload) -> Void) -> Self {
    Self { payload in .run { body(payload) } }
  }
}

extension Element {
  /// This node answering the event named `name` with `response` to what `payload` reads
  /// from it, when it carries something `payload` reads: the one body each kind's
  /// `on<Event>` modifier has.
  func answering<Payload>(
    _ name: EventName, _ response: Response<Payload, Action>,
    _ payload: @escaping (Event) -> Payload?
  ) -> Self {
    modified { $0.handle(.event(name), .derive { payload($0).map(response.outcome) }) }
  }

  /// This node answering the `action` event of `act` with `response` to what `payload`
  /// reads from it, when it carries something `payload` reads.
  func answering<Payload>(
    act: Act, _ response: Response<Payload, Action>,
    _ payload: @escaping (ActionEvent) -> Payload?
  ) -> Self {
    answering(.act(act), response, payload)
  }

  /// This node answering the `action` event `trigger` answers, as a click, with
  /// `response` to what `payload` reads from it, when it carries something `payload`
  /// reads.
  func answering<Payload>(
    _ trigger: Trigger, _ response: Response<Payload, Action>,
    _ payload: @escaping (ActionEvent) -> Payload?
  ) -> Self {
    modified {
      $0.handle(
        trigger,
        .derive { event in
          guard case .action(let action) = event else {
            return nil
          }
          return payload(action).map(response.outcome)
        })
    }
  }

  /// This node answering the `toggle` event's `collapsed` with `response`: the body of
  /// the `onToggle` of each kind that folds.
  func answeringCollapsed(_ response: Response<Bool, Action>) -> Self {
    answering(.toggle, response) { event in
      guard case .toggle(let toggle) = event else {
        return nil
      }
      return toggle.collapsed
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
