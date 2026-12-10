public import TernWire

extension Element {
  /// This node with `change` made to it as a node of any kind: what every modifier does.
  func modified(_ change: (inout AnyElement<Action>) -> Void) -> Self {
    var copy = self
    change(&copy.anyElement)
    return copy
  }

  /// This node with prop `name` set to `value`, or removed when `value` is nil: the one
  /// line each prop's modifier is.
  func setting(_ name: String, _ value: (some PropValue)?) -> Self {
    modified { $0.set(name, value) }
  }
}

// The props every kind takes.

extension Element {
  /// This node with `key`, its identity among its siblings: it keeps the node's id, and
  /// the terminal's state for it, across reorders (`key`).
  ///
  /// The key is the last component of the node's id (`main.<key>`), and sibling ids must
  /// differ: two siblings with the same key, a key that is an unkeyed sibling's place
  /// (`"0"` beside an unkeyed first child) and, in a kind with slots, a key that is a
  /// slot's name (`head` or `end` in a `card`) are each an error the reconciler reports
  /// (`duplicateID`). A key holding a `.` reads as more than one component, so it can
  /// give the node the id of a node further down (`"a.b"` beside a sibling keyed `a`
  /// with a child keyed `b`), which nothing reports: the two nodes share one id, and the
  /// later one's handlers answer the events of both. Keys that differ only in the
  /// spelling of a letter (`"ide\u{E9}"` and `"idee\u{301}"`) are two keys: both nodes go
  /// out, and an event reaches the handlers of the node whose id it names scalar for
  /// scalar.
  public func id(_ key: String) -> Self {
    setting("key", key)
  }

  /// This node keyed by the number `key` (`key`), whose id ends in its digits as a
  /// string key's would. Sibling ids must differ: an unkeyed sibling at the place `key`
  /// (`.id(0)` beside an unkeyed first child) has the same id, an error the reconciler
  /// reports (`duplicateID`).
  public func id(_ key: Int) -> Self {
    setting("key", key)
  }

  /// This node with a name of the program's own, exposed to its style sheet as
  /// `data-role` (`role`). Use names under the plugin's id (`myplugin.row`).
  public func role(_ role: String) -> Self {
    setting("role", role)
  }

  /// This node with its chrome in `tone`'s color (`tone`), or the default's when `tone`
  /// is nil.
  public func tone(_ tone: Tone?) -> Self {
    setting("tone", tone)
  }

  /// This node kept mounted but not laid out when `hidden` is true (`hidden`).
  public func hidden(_ hidden: Bool = true) -> Self {
    setting("hidden", hidden)
  }

  /// This node with a transient selection drawn over it (`mark`).
  public func mark(_ mark: Mark?) -> Self {
    setting("mark", mark)
  }

  /// This node with `text` as its tooltip (`title`).
  public func help(_ text: String) -> Self {
    setting("title", text)
  }

  /// This node with `card` as a richer tooltip: a floating card drawn from a node tree
  /// with no ids and no handlers, opened while the pointer rests on the node
  /// (`hovercard`).
  public func hovercard(_ card: some Element<Never>) -> Self {
    setting("hovercard", card.anyElement.tree)
  }

  /// This node with `label` as its accessible name, for a node that shows no text
  /// (`aria`).
  public func accessibilityLabel(_ label: String) -> Self {
    setting("aria", label)
  }

  /// This node linked to `link`: ⌘-click opens it, and the terminal's `copy` and `open`
  /// acts use it (`href`).
  public func link(_ link: String) -> Self {
    setting("href", link)
  }

  /// This node taking `grow` shares of the free space along its `row` or `col`
  /// (`grow`).
  public func grow(_ grow: Double = 1) -> Self {
    setting("grow", grow)
  }

  /// This node giving up `shrink` shares of the space its `row` or `col` lacks
  /// (`shrink`).
  public func shrink(_ shrink: Double = 1) -> Self {
    setting("shrink", shrink)
  }

  /// This node's size along its `row` or `col` before it grows or shrinks (`basis`).
  public func basis(_ basis: Basis) -> Self {
    setting("basis", basis)
  }

  /// This node's least and greatest sizes (`min`, `max`); a greatest height also clips
  /// it. A bound not given is left as it was.
  public func frame(
    minWidth: Extent? = nil, minHeight: Extent? = nil,
    maxWidth: Extent? = nil, maxHeight: Extent? = nil
  ) -> Self {
    modified { element in
      element.bound("min", width: minWidth, height: minHeight)
      element.bound("max", width: maxWidth, height: maxHeight)
    }
  }

  /// This node's pointer actions (`actions`): the act a click sends, the act a double
  /// click sends, the rows of its right-click menu, which the terminal follows with Copy,
  /// and the rows of its hold menu, which a long press on a touch screen offers and a
  /// desktop ignores. A handler adds what it needs to these, and what is given here wins.
  /// A node whose `actions` is not this object, as a message's list of buttons, keeps it.
  public func gestures(
    click: Act? = nil, doubleClick: Act? = nil, menu: [MenuItem] = [],
    hold: [MenuItem] = []
  ) -> Self {
    modified { element in
      var actions: [String: JSONValue]
      switch element.props["actions"] {
      case .object(let fields): actions = fields
      case nil: actions = [:]
      default: return
      }
      actions["click"] = click.map { .string($0.rawValue) } ?? actions["click"]
      actions["dblclick"] =
        doubleClick.map { .string($0.rawValue) } ?? actions["dblclick"]
      if !menu.isEmpty {
        actions["menu"] = .array(menu.map { $0.json })
      }
      if !hold.isEmpty {
        actions["hold"] = .array(hold.map { $0.json })
      }
      element.props["actions"] = actions.isEmpty ? nil : .object(actions)
    }
  }

  /// This node with prop `name` set to `value` as the wire carries it, for a prop this
  /// SDK has no modifier for yet; a modifier of the same prop given later wins. A `nil`
  /// value removes the prop, as does JSON `null`, which the protocol reads as absent: no
  /// `null` prop is ever sent, and a prop the page sent before is deleted by the next
  /// frame. A prop named like a slot of the node (`head` on a ``Card``) given after the
  /// slot's node replaces it: the node is dropped and the prop is sent as given. Names
  /// that `String` finds equal and the wire does not (`"ide\u{E9}"` and `"idee\u{301}"`)
  /// are one prop here: the later one's name and value go whole, and a page that changes
  /// the spelling sets the new name and removes the old, so the terminal holds what the
  /// page says.
  public func prop(_ name: String, _ value: JSONValue) -> Self {
    setting(name, value)
  }
}

// The handlers every kind takes.

extension Element {
  /// This node sending `action` when clicked: its `actions.click`, which is `click` when
  /// the node names no act of its own. The later of two handlers for one event wins. This
  /// replaces a kind's own `action:` given before it. A click whose act the terminal runs
  /// itself (`gestures(click: .open)`) sends no event, and this handler never fires.
  public func onClick(_ action: Action) -> Self {
    modified { $0.handle(.click, .send(action)) }
  }

  /// This node running `action` when clicked, where ``onClick(_:)-(Self.Action)`` sends an
  /// action, and answering as that one does. The session's read loop calls it, then
  /// gives ``SessionInput/closureRan(from:)``.
  @_disfavoredOverload
  public func onClick(_ action: @escaping () -> Void) -> Self {
    modified { $0.handle(.click, .run(action)) }
  }

  /// This node sending `action` when double-clicked: its `actions.dblclick`, which is
  /// `dblclick` when the node names no act of its own.
  /// The later of two handlers for one event wins. A double click whose act the terminal
  /// runs itself sends no event.
  public func onDoubleClick(_ action: Action) -> Self {
    modified { $0.handle(.doubleClick, .send(action)) }
  }

  /// This node running `action` when double-clicked, where
  /// ``onDoubleClick(_:)-(Self.Action)`` sends an action, and answering as that one does.
  @_disfavoredOverload
  public func onDoubleClick(_ action: @escaping () -> Void) -> Self {
    modified { $0.handle(.doubleClick, .run(action)) }
  }

  /// This node sending `action` when the row of its right-click menu that runs `act` is
  /// chosen; the row, labeled `label` or else with the act, is added to `actions.menu`
  /// unless a row runs it already. The later of two handlers for one event wins. Its row
  /// goes with it if the node lists none of its own. Acts are compared scalar for scalar,
  /// so two spelled alike by canonical equivalence are two acts, each with its row and
  /// its handler.
  public func onMenu(_ act: Act, label: String? = nil, action: Action) -> Self {
    let row =
      label.map { MenuItem(act, label: $0) } ?? MenuItem(stringLiteral: act.rawValue)
    return modified { $0.handle(.menu(act, row), .send(action)) }
  }

  /// This node running `action` when the row of its right-click menu that runs `act` is
  /// chosen, where ``onMenu(_:label:action:)-(_,_,Self.Action)`` sends an action, and adding
  /// and answering its row as that one does.
  @_disfavoredOverload
  public func onMenu(_ act: Act, label: String? = nil, action: @escaping () -> Void)
    -> Self
  {
    let row =
      label.map { MenuItem(act, label: $0) } ?? MenuItem(stringLiteral: act.rawValue)
    return modified { $0.handle(.menu(act, row), .run(action)) }
  }

  /// This node sending `action` when the row of its hold menu that runs `act` is chosen,
  /// the menu a long press on a touch screen offers (`actions.hold`); the row, labeled
  /// `label` or else with the act, is added to `actions.hold` unless a row runs it
  /// already, and `actions.menu` is left as it is.
  /// The later of two handlers for one event wins. That holds whether the other is given
  /// by `onMenu`, `onAction` or this, and its row goes with it if the node lists none of
  /// its own.
  public func onHold(_ act: Act, label: String? = nil, action: Action) -> Self {
    let row =
      label.map { MenuItem(act, label: $0) } ?? MenuItem(stringLiteral: act.rawValue)
    return modified { $0.handle(.hold(act, row), .send(action)) }
  }

  /// This node running `action` when the row of its hold menu that runs `act` is chosen,
  /// where ``onHold(_:label:action:)-(_,_,Self.Action)`` sends an action, and adding and
  /// answering its row as that one does.
  @_disfavoredOverload
  public func onHold(_ act: Act, label: String? = nil, action: @escaping () -> Void)
    -> Self
  {
    let row =
      label.map { MenuItem(act, label: $0) } ?? MenuItem(stringLiteral: act.rawValue)
    return modified { $0.handle(.hold(act, row), .run(action)) }
  }

  /// This node sending `action` when the terminal sends an `action` event of `act` on it,
  /// from whatever runs it: a pointer action, a menu or hold row, a control. An act
  /// written `name=value` answers that value alone, and wins over `name`.
  /// The later of two handlers for one event wins. That holds whether the other is given
  /// by `onClick`, `onMenu`, `onHold` or this.
  ///
  /// The acts the terminal runs itself send no `action` event, so a handler of one never
  /// fires: `copy`, `open` and `zoom` send nothing, and `toggle`, `select` and `activate`
  /// send events of their own names (`protocol/input.md`).
  public func onAction(_ act: Act, action: Action) -> Self {
    modified { $0.handle(.act(act), .send(action)) }
  }

  /// This node running `action` when the terminal sends an `action` event of `act` on
  /// it, where ``onAction(_:action:)-(_,Self.Action)`` sends an action, and answering as that
  /// one does.
  @_disfavoredOverload
  public func onAction(_ act: Act, action: @escaping () -> Void) -> Self {
    modified { $0.handle(.act(act), .run(action)) }
  }

  /// This node sending what `action` makes of the `action` event of `act` the terminal
  /// sends on it: its value, its checked state, the form's values. It answers as the
  /// `onAction` that sends one action does. The later of two handlers for one event wins.
  /// An act the terminal runs itself sends no `action` event.
  public func onAction(_ act: Act, action: @escaping (ActionEvent) -> Action) -> Self {
    answering(act: act, .send(action)) { $0 }
  }

  /// This node running `action` with the `action` event of `act` the terminal sends on
  /// it, where ``onAction(_:action:)-(_,(ActionEvent)->Self.Action)`` sends the action it
  /// makes of the event, and answering as that one does.
  @_disfavoredOverload
  public func onAction(_ act: Act, action: @escaping (ActionEvent) -> Void) -> Self {
    answering(act: act, .run(action)) { $0 }
  }
}

extension AnyElement {
  /// The node as a tree with no ids and no handlers, `{k, p?, c?}`, as a `hovercard`
  /// takes it. A slot's child stays among the children with its slot's name as its key,
  /// and the slot's prop is left out, since no id names the child.
  var tree: JSONValue {
    var fields: [String: JSONValue] = ["k": .string(kind.rawValue)]
    if !props.isEmpty {
      fields["p"] = .object(props)
    }
    if !children.isEmpty {
      fields["c"] = .array(children.map { $0.tree })
    }
    return .object(fields)
  }

  /// Sets the bound `name` (`min` or `max`) to `width` and `height` where given.
  mutating func bound(_ name: String, width: Extent?, height: Extent?) {
    guard width != nil || height != nil else {
      return
    }
    var bound: [String: JSONValue] = [:]
    if case .object(let fields) = props[name] {
      bound = fields
    }
    bound["w"] = width?.json ?? bound["w"]
    bound["h"] = height?.json ?? bound["h"]
    props[name] = .object(bound)
  }
}
