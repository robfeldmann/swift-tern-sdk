import TernCore
import TernWire

/// A node of one kind, or of any, as a program describes it: its kind, its props, its
/// children and its handlers, which send `Action` when the terminal reports an event on
/// it. A node has no id until a page is rendered: the id derives from its place.
///
/// Each kind is a type of its own that conforms (``Button``, ``Col``); ``AnyElement`` is
/// a node of any kind. A modifier gives back the node with one more prop or handler, so a
/// kind's own modifiers can follow the common ones.
///
/// Inside an extension of `Array`, `Sequence` or `Collection`, `Element` names the
/// collection's element, so this protocol is written `TernSDK.Element` there
/// (`func view() -> some TernSDK.Element<AppAction>`).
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
  var children: [Self]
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
  /// no props and no handlers. A slot's child is keyed by the slot's name, and the prop
  /// of that name names it by its id when the page is rendered; a slot given more than
  /// one node holds them in a `row`, and a slot given none is left out.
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
    self.init(kind: kind, props: [:], children: all, handlers: [], slots: filled)
  }

  /// A node of `kind` with all its parts given.
  private init(
    kind: Kind, props: [String: JSONValue], children: [Self],
    handlers: [Handler<Action>], slots: [String]
  ) {
    self.kind = kind
    self.props = props
    self.children = children
    self.handlers = handlers
    self.slots = slots
  }

  /// Sets prop `name` to `value`, or removes it when `value` is nil or JSON `null`, which
  /// the protocol reads as absent. A prop named like a slot (`head`) given after the
  /// slot's node replaces the node: the later one wins, and the slot's child is dropped.
  /// A prop already set under a name that `String` finds equal (`"ide\u{E9}"` for
  /// `"idee\u{301}"`) goes whole, name included, so the name sent is the later one's.
  mutating func set(_ name: String, _ value: (some PropValue)?) {
    if let slot = slots.firstIndex(of: name),
      let child = children.lastIndex(where: { $0.props["key"] == .string(name) })
    {
      slots.remove(at: slot)
      children.remove(at: child)
    }
    props[name] = nil
    if let json = value?.json, json != .null {
      props[name] = json
    }
  }

  /// Adds a handler that sends what `reaction` makes when `trigger` happens.
  mutating func handle(_ trigger: Trigger, _ reaction: Reaction<Action>) {
    handlers.append(Handler(trigger: trigger, reaction: reaction))
  }

  /// This node with every handler's action, and its children's, passed through
  /// `transform` when the handler fires: mapping runs no transform.
  func map<Parent>(_ transform: @escaping (Action) -> Parent) -> AnyElement<Parent> {
    AnyElement<Parent>(
      kind: kind, props: props, children: children.map { $0.map(transform) },
      handlers: handlers.map { $0.map(transform) }, slots: slots)
  }
}

extension AnyElement {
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
    return Node(
      id: id, kind: kind, props: props,
      children: Self.lower(children, under: id, emit: emit))
  }
}

extension Element {
  /// This node with each action its handlers send, and its children's, passed through
  /// `transform`: a child feature's node, of the child's `Action`, becomes a node of its
  /// parent's (`counter.map(AppAction.counter)`). `transform` runs when a handler fires,
  /// never when the node is mapped or its page rendered.
  public func map<Parent>(_ transform: @escaping (Action) -> Parent) -> AnyElement<Parent>
  {
    anyElement.map(transform)
  }
}
