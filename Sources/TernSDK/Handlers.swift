public import TernCore
import TernWire

/// One handler of a node: the event it answers and what it sends.
struct Handler<Action> {
  /// The event the handler answers.
  var trigger: Trigger
  /// What it sends.
  var reaction: Reaction<Action>

  /// This handler with the action it sends passed through `transform`.
  func map<Parent>(_ transform: @escaping (Action) -> Parent) -> Handler<Parent> {
    Handler<Parent>(trigger: trigger, reaction: reaction.map(transform))
  }
}

/// What a handler answers.
enum Trigger {
  /// An `action` event with this `act`, from wherever the node names it.
  case act(Act)
  /// A click: an `action` event whose `act` is the node's `actions.click`, which the
  /// handler sets to `click` when the node names none.
  case click
  /// A double click: as ``click``, with `actions.dblclick`.
  case doubleClick
  /// An event of this name other than `action`.
  case event(EventName)
  /// A row of the node's hold menu, the one a long press on a touch screen offers: an
  /// `action` event with this `act`, whose row the handler adds to `actions.hold` when
  /// the node lists no row of it.
  case hold(Act, MenuItem)
  /// A row of the node's right-click menu: an `action` event with this `act`, whose row
  /// the handler adds to `actions.menu` when the node lists no row of it.
  case menu(Act, MenuItem)
}

/// What a handler answers once its node's `actions` are known.
enum Route {
  /// An `action` event with this `act`, written `name` or `name=value`.
  case act(String)
  /// An event of this name.
  case event(EventName)

  /// Whether the two are the same route, comparing names by their scalars.
  func matches(_ other: Self) -> Bool {
    switch (self, other) {
    case (.act(let one), .act(let other)): one.utf8.elementsEqual(other.utf8)
    case (.event(let one), .event(let other)): one == other
    default: false
    }
  }
}

/// What a handler gives for an event: the action it sends, or the closure it runs.
enum Outcome<Action> {
  /// A closure, with what the event carries already bound, which the session's owner
  /// calls in its turn among the inputs.
  case run(() -> Void)
  /// The program's action.
  case send(Action)

  /// This outcome with its action passed through `transform`; a closure stays as it is.
  func map<Parent>(_ transform: (Action) -> Parent) -> Outcome<Parent> {
    switch self {
    case .send(let action): .send(transform(action))
    case .run(let body): .run(body)
    }
  }
}

/// What a handler does.
enum Reaction<Action> {
  /// What the handler gives for the event, or nil when it carries nothing the handler
  /// reads.
  case derive((Event) -> Outcome<Action>?)
  /// This closure, whatever the event carries.
  case run(() -> Void)
  /// This action, whatever the event carries.
  case send(Action)

  /// What the handler gives for `event`.
  func outcome(for event: Event) -> Outcome<Action>? {
    switch self {
    case .send(let action): .send(action)
    case .run(let body): .run(body)
    case .derive(let make): make(event)
    }
  }

  /// This reaction with its action passed through `transform` when it is made, so a
  /// handler that never fires never runs it. A closure stays as it is.
  func map<Parent>(_ transform: @escaping (Action) -> Parent) -> Reaction<Parent> {
    switch self {
    case .send(let action): .derive { _ in .send(transform(action)) }
    case .run(let body): .run(body)
    case .derive(let make): .derive { make($0)?.map(transform) }
    }
  }
}

/// The names of the events a node's handler may answer, other than `action`.
enum EventName {
  case activate
  case change
  case comment
  case edit
  case editing
  case focus
  case select
  case send
  case toggle
  case uncomment
  case undo

  /// The name of `event`, or nil for `action` and for an event about no node.
  init?(_ event: Event) {
    switch event {
    case .activate: self = .activate
    case .change: self = .change
    case .comment: self = .comment
    case .edit: self = .edit
    case .editing: self = .editing
    case .focus: self = .focus
    case .select: self = .select
    case .send: self = .send
    case .toggle: self = .toggle
    case .uncomment: self = .uncomment
    case .undo: self = .undo
    default: return nil
    }
  }
}

/// What one node's handlers send, by the event each answers.
struct NodeHandlers<Action> {
  /// Each handler's route and what it sends, in the order given: a later one wins.
  var entries: [(route: Route, reaction: Reaction<Action>)]

  /// The handlers of a node whose props are `props`, adding to its `actions` what they
  /// need: `click` and `dblclick` set to their own names when the node names none, and
  /// each menu and hold row not listed. When several handlers give a row for one act to
  /// the same menu, the row is the last one's, as its action is the one sent, and it
  /// takes the place of the first's. A node's own `actions` win, and an `actions` that is
  /// not an object is left as it is.
  init(_ handlers: [Handler<Action>], mergingInto props: inout [String: JSONValue]) {
    var actions: [String: JSONValue]
    var merges = true
    switch props["actions"] {
    case .object(let fields): actions = fields
    case nil: actions = [:]
    default:
      actions = [:]
      merges = false
    }
    entries = []
    entries.reserveCapacity(handlers.count)
    for (index, handler) in handlers.enumerated() {
      let route: Route
      switch handler.trigger {
      case .click:
        route = .act(Self.gesture("click", in: &actions))
      case .doubleClick:
        route = .act(Self.gesture("dblclick", in: &actions))
      case .menu(let act, _):
        if let row = Self.row(of: handlers, at: index, hold: false) {
          Self.list(row, running: act.rawValue, under: "menu", in: &actions)
        }
        route = .act(act.rawValue)
      case .hold(let act, _):
        if let row = Self.row(of: handlers, at: index, hold: true) {
          Self.list(row, running: act.rawValue, under: "hold", in: &actions)
        }
        route = .act(act.rawValue)
      case .act(let act):
        route = .act(act.rawValue)
      case .event(let name):
        route = .event(name)
      }
      entries.append((route, handler.reaction))
    }
    if merges, !actions.isEmpty {
      props["actions"] = .object(actions)
    }
  }

  /// The row the handler at `index`, a menu handler or a hold handler as `hold` says,
  /// adds to its menu: the last row any handler of that menu gives for its act, or nil
  /// when an earlier handler of it already adds the row in its place.
  private static func row(of handlers: [Handler<Action>], at index: Int, hold: Bool)
    -> MenuItem?
  {
    func given(_ trigger: Trigger) -> (act: Act, row: MenuItem)? {
      switch trigger {
      case .menu(let act, let row) where !hold: (act, row)
      case .hold(let act, let row) where hold: (act, row)
      default: nil
      }
    }
    guard let mine = given(handlers[index].trigger) else {
      return nil
    }
    var last = mine.row
    for (other, handler) in handlers.enumerated() where other != index {
      guard let theirs = given(handler.trigger),
        theirs.act.rawValue.utf8.elementsEqual(mine.act.rawValue.utf8)
      else {
        continue
      }
      if other < index {
        return nil
      }
      last = theirs.row
    }
    return last
  }

  /// The `act` the gesture `name` sends: the node's own, else `name`, which it sets.
  private static func gesture(_ name: String, in actions: inout [String: JSONValue])
    -> String
  {
    if case .string(let act) = actions[name] {
      return act
    }
    actions[name] = .string(name)
    return name
  }

  /// Adds `row`, which runs `act`, to the rows of `actions` under `name` (`menu` or
  /// `hold`) unless a row runs it already, whether the node lists it as a name or as a
  /// row of its own shape.
  private static func list(
    _ row: MenuItem, running act: String, under name: String,
    in actions: inout [String: JSONValue]
  ) {
    var menu: [JSONValue]
    switch actions[name] {
    case .array(let entries): menu = entries
    default: menu = []
    }
    let listed = menu.contains { entry in
      switch entry {
      case .string(let name): name.utf8.elementsEqual(act.utf8)
      case .object(let fields):
        if case .string(let id) = fields["id"] {
          id.utf8.elementsEqual(act.utf8)
        } else {
          false
        }
      default: false
      }
    }
    if !listed {
      menu.append(row.json)
    }
    actions[name] = .array(menu)
  }

  /// What the handlers give for `event`: an `action` event's `act` with its value
  /// (`sort=name`), then its `act` alone, routed to the latest handler of it.
  func outcome(for event: Event) -> Outcome<Action>? {
    let routes: [Route]
    if case .action(let action) = event {
      if case .string(let value) = action.value {
        routes = [.act(action.act + "=" + value), .act(action.act)]
      } else {
        routes = [.act(action.act)]
      }
    } else if let name = EventName(event) {
      routes = [.event(name)]
    } else {
      return nil
    }
    for route in routes {
      if let entry = entries.last(where: { $0.route.matches(route) }) {
        return entry.reaction.outcome(for: event)
      }
    }
    return nil
  }
}

/// The handlers of a rendered page, by the id the reconciler derives for each node that
/// has any: what turns an event the terminal reports on a node into the action its
/// handler names, or the closure it runs.
public struct Handlers<Action> {
  /// Each node's handlers, by its id compared by its scalars.
  var byID: [ScalarKey: NodeHandlers<Action>] = [:]

  /// Whether no node has a handler.
  public var isEmpty: Bool {
    byID.isEmpty
  }

  /// The ids of the nodes that have handlers, in no order.
  public var ids: [String] {
    byID.keys.map { $0.id }
  }

  /// The action the handler of the node `event` names sends for it, or nil when the
  /// event names no node, or one with no handler for it, or one whose handler for it is
  /// a closure.
  public func action(for event: RoutedEvent) -> Action? {
    guard case .send(let action) = outcome(for: event) else {
      return nil
    }
    return action
  }

  /// What the handler of the node `event` names gives for it, or nil when the event
  /// names no node, or one with no handler for it.
  func outcome(for event: RoutedEvent) -> Outcome<Action>? {
    guard let node = event.node, let handlers = byID[ScalarKey(id: node)] else {
      return nil
    }
    return handlers.outcome(for: event.event)
  }
}

/// A node's id, equal to another only with the same Unicode scalars, as the reconciler
/// compares ids.
struct ScalarKey: Hashable {
  /// The id.
  var id: String

  static func == (one: Self, other: Self) -> Bool {
    one.id.utf8.elementsEqual(other.id.utf8)
  }

  func hash(into hasher: inout Hasher) {
    for byte in id.utf8 {
      hasher.combine(byte)
    }
  }
}
