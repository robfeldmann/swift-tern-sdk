import TernCore
import TernWire

/// A node of one kind, or of any, as a program describes it: its kind, its props, its
/// children and its handlers, which send `Action` when the terminal reports an event on
/// it. A node has no id until a page is rendered: the id derives from its place.
///
/// Each kind is a type of its own that conforms (``Button``, ``Col``); ``AnyElement`` is
/// a node of any kind. A modifier gives back the node with one more prop or handler, so a
/// kind's own modifiers can follow the common ones.
public protocol Element<Action> {
  /// What the node's handlers send.
  associatedtype Action

  /// The node, as a node of any kind: what its modifiers change.
  var anyElement: AnyElement<Action> { get set }
}

/// A node of any kind.
public struct AnyElement<Action>: Element {
  /// The node's kind (`k`).
  var kind: Kind
  /// The node's props (`p`), as the wire carries them, without the `actions` its handlers
  /// add and without the ids its slots name.
  var props: [String: JSONValue]
  /// The node's children (`c`), in order, each slot's last.
  var children: Children
  /// What the node's handlers send, in the order they were given.
  var handlers: [Handler<Action>]
  /// The props that name one of the node's children by its id: each the key of the child
  /// it names.
  var slots: [String]

  /// This node.
  public var anyElement: Self {
    get { self }
    set { self = newValue }
  }

  /// `element`, its kind erased.
  public init(_ element: some Element<Action>) {
    self = element.anyElement
  }

  /// A node of `kind` holding `children`, then the child of each slot that has one, with
  /// no props and no handlers. A slot's child is keyed by the slot's name, and the prop of
  /// that name names it by its id when the page is rendered; a slot given more than one
  /// node holds them in a `row`, and a slot given none is left out.
  init(kind: Kind, children: [Self] = [], slots: KeyValuePairs<String, [Self]> = [:]) {
    var all = children
    var filled: [String] = []
    for (name, elements) in slots {
      guard var child = elements.count > 1 ? Row(elements).anyElement : elements.first
      else {
        continue
      }
      child.props["key"] = .string(name)
      all.append(child)
      filled.append(name)
    }
    self.init(
      kind: kind, props: [:], children: .elements(all), handlers: [], slots: filled)
  }

  /// A node of `kind` with all its parts given.
  private init(
    kind: Kind, props: [String: JSONValue], children: Children,
    handlers: [Handler<Action>], slots: [String]
  ) {
    self.kind = kind
    self.props = props
    self.children = children
    self.handlers = handlers
    self.slots = slots
  }

  /// Sets prop `name` to `value`, or removes it when `value` is nil.
  mutating func set(_ name: String, _ value: (some PropValue)?) {
    props[name] = value?.json
  }

  /// Adds a handler that sends what `reaction` makes when `trigger` happens.
  mutating func handle(_ trigger: Trigger, _ reaction: Reaction<Action>) {
    handlers.append(Handler(trigger: trigger, reaction: reaction))
  }

  /// This node with every handler's action passed through `transform`; its children's
  /// are passed when the page is rendered, so a page that maps nothing pays nothing.
  func map<Parent>(_ transform: @escaping (Action) -> Parent) -> AnyElement<Parent> {
    let mapped: AnyElement<Parent>.Children
    switch children {
    case .elements(let elements) where elements.isEmpty:
      mapped = .elements([])
    case .elements(let elements):
      mapped = .mapped { parent, emit in
        Self.lower(elements, under: parent) { id, handlers in
          emit(id, handlers.map(transform))
        }
      }
    case .mapped(let lower):
      mapped = .mapped { parent, emit in
        lower(parent) { id, handlers in emit(id, handlers.map(transform)) }
      }
    }
    return AnyElement<Parent>(
      kind: kind, props: props, children: mapped,
      handlers: handlers.map { $0.map(transform) }, slots: slots)
  }
}

extension AnyElement {
  /// A node's children: the elements given, or the elements of a node whose actions were
  /// mapped, which are lowered with their handlers' actions mapped.
  enum Children {
    /// The children, as given.
    case elements([AnyElement<Action>])
    /// The children of a node whose actions are mapped: given the node's id and where its
    /// handlers go, the wire's nodes, with their handlers sent there.
    case mapped(
      (_ parent: String, _ emit: (String, NodeHandlers<Action>) -> Void) -> [Node])
  }

  /// `elements`, the children of the node whose id is `parent`, as the wire's nodes.
  static func lower(
    _ elements: [Self], under parent: String,
    emit: (String, NodeHandlers<Action>) -> Void
  ) -> [Node] {
    var nodes: [Node] = []
    nodes.reserveCapacity(elements.count)
    for (index, element) in elements.enumerated() {
      let id = SurfaceRegions.childID(
        parent: parent, key: element.props["key"], index: index)
      nodes.append(element.lowered(id: id, emit: emit))
    }
    return nodes
  }
  /// The node as the wire's node with the id `id`, its handlers sent to `emit` by the id
  /// of each node that has some.
  func lowered(id: String, emit: (String, NodeHandlers<Action>) -> Void) -> Node {
    var props = props
    for slot in slots {
      props[slot] = .string(id + "." + slot)
    }
    if !handlers.isEmpty {
      emit(id, NodeHandlers(handlers, mergingInto: &props))
    }
    let lowered: [Node]
    switch children {
    case .elements(let elements):
      lowered = Self.lower(elements, under: id, emit: emit)
    case .mapped(let lower):
      lowered = lower(id, emit)
    }
    return Node(id: id, kind: kind, props: props, children: lowered)
  }
}

extension Element {
  /// This node with each action its handlers send, and its children's, passed through
  /// `transform`: a child feature's node, of the child's `Action`, becomes a node of its
  /// parent's (`counter.map(AppAction.counter)`).
  public func map<Parent>(_ transform: @escaping (Action) -> Parent) -> AnyElement<Parent>
  {
    anyElement.map(transform)
  }
}
