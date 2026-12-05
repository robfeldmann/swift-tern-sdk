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
  /// the terminal's state for it, across reorders (`key`). Two siblings with the same key
  /// are an error.
  public func id(_ key: String) -> Self {
    setting("key", key)
  }

  /// This node keyed by the number `key` (`key`).
  public func id(_ key: Int) -> Self {
    setting("key", key)
  }

  /// This node with a name of the program's own, exposed to its style sheet as
  /// `data-role` (`role`). Use names under the plugin's id (`myplugin.row`).
  public func role(_ role: String) -> Self {
    setting("role", role)
  }

  /// This node with its chrome in `tone`'s color (`tone`).
  public func tone(_ tone: Tone) -> Self {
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

  /// This node with `card` as a richer tooltip: a floating card drawn from a node tree with
  /// no ids and no handlers, opened while the pointer rests on the node (`hovercard`).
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
  /// click sends, and the rows of its right-click menu, which the terminal follows with
  /// Copy. A handler adds what it needs to these, and what is given here wins.
  public func gestures(
    click: Act? = nil, doubleClick: Act? = nil, menu: [MenuItem] = []
  ) -> Self {
    modified { element in
      var actions: [String: JSONValue] = [:]
      if case .object(let fields) = element.props["actions"] {
        actions = fields
      }
      actions["click"] = click.map { .string($0.rawValue) } ?? actions["click"]
      actions["dblclick"] =
        doubleClick.map { .string($0.rawValue) } ?? actions["dblclick"]
      if !menu.isEmpty {
        actions["menu"] = .array(menu.map { $0.json })
      }
      element.props["actions"] = actions.isEmpty ? nil : .object(actions)
    }
  }

  /// This node with prop `name` set to `value` as the wire carries it, for a prop this
  /// SDK has no modifier for yet; a modifier of the same prop given later wins.
  public func prop(_ name: String, _ value: JSONValue) -> Self {
    setting(name, value)
  }
}

// The handlers every kind takes.

extension Element {
  /// This node sending `action` when clicked: its `actions.click`, which is `click` when
  /// the node names no act of its own.
  public func onClick(_ action: Action) -> Self {
    modified { $0.handle(.click, .send(action)) }
  }

  /// This node sending `action` when double-clicked: its `actions.dblclick`, which is
  /// `dblclick` when the node names no act of its own.
  public func onDoubleClick(_ action: Action) -> Self {
    modified { $0.handle(.doubleClick, .send(action)) }
  }

  /// This node sending `action` when the row of its right-click menu that runs `act` is
  /// chosen; the row, labeled `label` or else with the act, is added to `actions.menu`
  /// unless a row runs it already.
  public func onMenu(_ act: Act, label: String? = nil, action: Action) -> Self {
    let row =
      label.map { MenuItem(act, label: $0) } ?? MenuItem(stringLiteral: act.rawValue)
    return modified { $0.handle(.menu(act, row), .send(action)) }
  }

  /// This node sending `action` when the terminal sends an `action` event of `act` on it,
  /// from whatever runs it: a pointer action, a menu row, a control. An act written
  /// `name=value` answers that value alone, and wins over `name`.
  public func onAction(_ act: Act, action: Action) -> Self {
    modified { $0.handle(.act(act), .send(action)) }
  }

  /// This node sending what `action` makes of the `action` event of `act` the terminal
  /// sends on it: its value, its checked state, the form's values.
  public func onAction(_ act: Act, action: @escaping (ActionEvent) -> Action) -> Self {
    modified { element in
      element.handle(
        .act(act),
        .derive { event in
          guard case .action(let payload) = event else {
            return nil
          }
          return action(payload)
        })
    }
  }
}

extension AnyElement {
  /// The node as a tree with no ids and no handlers, `{k, p?, c?}`, as a `hovercard`
  /// takes it.
  var tree: JSONValue {
    Self.tree(lowered(id: "") { _, _ in })
  }

  /// `node` without its ids: `{k, p?, c?}`.
  private static func tree(_ node: Node) -> JSONValue {
    var fields: [String: JSONValue] = ["k": .string(node.kind.rawValue)]
    if !node.props.isEmpty {
      fields["p"] = .object(node.props)
    }
    if !node.children.isEmpty {
      fields["c"] = .array(node.children.map { tree($0) })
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
