import TernWire

/// An HTML element of an allowed tag (`el`): its `tag`, the plain `text` drawn before
/// its children, then its children, of any kinds.
///
/// A tag is written as a lowercase function named as the tag, `p { "Saved" }`,
/// `label { input(type: .checkbox, name: "notify"); span { "Notify me" } }`; a tag with
/// no function is written `El("video") { … }`, which the terminal draws as a `div` and
/// reports as an unknown tag. The strings an element's content starts with are its
/// `text`, and a string after a child is a `span` of its own, so
/// `p { "Runs: "; b { "b" } }` is a `p` whose text is `Runs: ` with a `b` after it. An
/// element takes no spans: a styled run is a ``Text`` among its children
/// (`p { Text(TextSpan("prod", .strong)) }`).
public struct El<Action>: Element {
  /// This element, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// An element of the tag `tag` (`tag`) holding `content`: for a tag with no function of
  /// its own. The terminal draws an unknown tag as a `div` and reports it.
  public init(_ tag: String, @ElBuilder<Action> content: () -> ElContent<Action>) {
    self.init(tag, content())
  }

  /// An element of the tag `tag` with `content`'s text and children.
  init(_ tag: String, _ content: ElContent<Action>) {
    let (text, children) = content.lowered
    anyElement = AnyElement(kind: "el", children: children)
    anyElement.set("tag", tag)
    anyElement.set("text", text)
  }

  /// This element's ARIA role (`attrs.role`), in place of its tag's own: `"radiogroup"`.
  /// The common ``Element/role(_:)`` sets `data-role`, a name for the program's style
  /// sheet, not this.
  public func ariaRole(_ role: String?) -> Self {
    modified { $0.setAttribute("role", role.map { ElAttr($0) }) }
  }

  /// This table cell spanning `count` columns (`attrs.colspan`).
  public func colspan(_ count: Int) -> Self {
    modified { $0.setAttribute("colspan", ElAttr(count)) }
  }

  /// This table cell spanning `count` rows (`attrs.rowspan`).
  public func rowspan(_ count: Int) -> Self {
    modified { $0.setAttribute("rowspan", ElAttr(count)) }
  }

  /// This element sending what `action` makes of its form's values when it is clicked:
  /// the `values` of the `action` event of its `actions.click`, which is `click` when the
  /// element names no act of its own (`gestures(click:)`). Inside an `el` `form`, the
  /// values are the form's controls as drawn when clicked; outside every form they are
  /// empty. The later of two handlers for one event wins. This replaces an
  /// ``Element/onClick(_:)-(Self.Action)`` given before it.
  public func onSubmit(_ action: @escaping (FormValues) -> Action) -> Self {
    answering(.click, .send(action)) { FormValues($0.values) }
  }

  /// This element running `action` with its form's values when it is clicked, where the
  /// overload above sends an action made of them.
  @_disfavoredOverload
  public func onSubmit(_ action: @escaping (FormValues) -> Void) -> Self {
    answering(.click, .run(action)) { FormValues($0.values) }
  }
}

/// A checkbox or a radio (`el` of tag `input`): a control that flips when clicked, or
/// when its `label` is, and sends `change`. It takes no focus and no keys, and holds no
/// children and no text: put its label beside it inside a `label`.
public struct ElInput<Action>: Element {
  /// This control, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A control of `type` named `name` with the value `value`, drawn unchecked.
  init(type: ElType, name: String?, value: String?) {
    anyElement = AnyElement(kind: "el")
    anyElement.set("tag", "input")
    anyElement.set("type", type)
    anyElement.set("name", name)
    anyElement.set("value", value)
  }

  /// This control drawn checked when `checked` is true (`checked`). The user's flips are
  /// remembered by the node's key: a later frame changes them only when it changes
  /// `checked` itself, so a program that mirrors `change` into its state keeps them.
  public func checked(_ checked: Bool = true) -> Self {
    setting("checked", checked)
  }

  /// This control drawn dimmed and never flipping when `disabled` is true (`disabled`);
  /// a disabled control is left out of its form's values.
  public func disabled(_ disabled: Bool = true) -> Self {
    setting("disabled", disabled)
  }

  /// This control sending what `action` makes of its new checked state when the user
  /// flips it (`change`). The later of two handlers for one event wins.
  public func onChange(_ action: @escaping (Bool) -> Action) -> Self {
    onChange(.send { action($0.checked) })
  }

  /// This control running `action` with its new checked state when the user flips it,
  /// where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onChange(_ action: @escaping (Bool) -> Void) -> Self {
    onChange(.run { action($0.checked) })
  }

  /// This control sending what `action` makes of its new checked state and its form's
  /// values after the flip when the user flips it (`change`); outside every `el` `form`
  /// the values are empty. A radio checked by the flip has unchecked its group first, so
  /// the values hold the new pick. The later of two handlers for one event wins.
  public func onChange(_ action: @escaping (Bool, FormValues) -> Action) -> Self {
    onChange(.send { action($0.checked, $0.values) })
  }

  /// This control running `action` with its new checked state and its form's values
  /// after the flip, where the overload above sends an action made of them.
  @_disfavoredOverload
  public func onChange(_ action: @escaping (Bool, FormValues) -> Void) -> Self {
    onChange(.run { action($0.checked, $0.values) })
  }

  /// The body of the four `onChange`s.
  private func onChange(_ response: Response<(checked: Bool, values: FormValues), Action>)
    -> Self
  {
    answering(.change, response) { event in
      guard case .change(let change) = event, let checked = change.checked else {
        return nil
      }
      return (checked, FormValues(change.values))
    }
  }
}

extension El {
  /// This element with the classes `names`, space-separated, for the program's style
  /// sheets (`class`). Names starting `sf` are the terminal's, and it drops them.
  public func `class`(_ names: String?) -> Self {
    setting("class", names)
  }

  /// This element with the attribute `data-<name>` set to `value`, or removed when
  /// `value` is nil (`attrs`). The terminal keeps it when `name` is lowercase ASCII
  /// letters, digits, `-` or `_`, and owns `data-id`, `data-role`, `data-tone`,
  /// `data-mark`, `data-href` and `data-scope`, which it never takes from here.
  public func data(_ name: String, _ value: ElAttr?) -> Self {
    modified { $0.setAttribute("data-" + name, value) }
  }

  /// This element with the attribute `data-<name>` set to `value` (`attrs`).
  public func data(_ name: String, _ value: String) -> Self {
    data(name, ElAttr(value))
  }

  /// This element with the attribute `data-<name>` set to `value` (`attrs`).
  public func data(_ name: String, _ value: Int) -> Self {
    data(name, ElAttr(value))
  }

  /// This element with the attribute `data-<name>` set to `value` (`attrs`).
  public func data(_ name: String, _ value: Double) -> Self {
    data(name, ElAttr(value))
  }

  /// This element with the attribute `data-<name>` set to `value` (`attrs`).
  public func data(_ name: String, _ value: Bool) -> Self {
    data(name, ElAttr(value))
  }

  /// This element with the attribute `aria-<name>` set to `value`, or removed when
  /// `value` is nil (`attrs`): `aria("live", "polite")`. The terminal owns `aria-label`,
  /// which ``Element/accessibilityLabel(_:)`` sets, and `aria-checked`.
  public func aria(_ name: String, _ value: ElAttr?) -> Self {
    modified { $0.setAttribute("aria-" + name, value) }
  }

  /// This element with the attribute `aria-<name>` set to `value` (`attrs`).
  public func aria(_ name: String, _ value: String) -> Self {
    aria(name, ElAttr(value))
  }

  /// This element with the attribute `aria-<name>` set to `value` (`attrs`).
  public func aria(_ name: String, _ value: Int) -> Self {
    aria(name, ElAttr(value))
  }

  /// This element with the attribute `aria-<name>` set to `value` (`attrs`).
  public func aria(_ name: String, _ value: Double) -> Self {
    aria(name, ElAttr(value))
  }

  /// This element with the attribute `aria-<name>` set to `value` (`attrs`).
  public func aria(_ name: String, _ value: Bool) -> Self {
    aria(name, ElAttr(value))
  }

  /// This element with the attribute `name` set to `value`, or removed when `value` is
  /// nil (`attrs`), for an attribute this SDK has no modifier for. The terminal sets only
  /// the names its allowlist holds, `data-*`, `aria-*`, `role`, `colspan` and `rowspan`,
  /// and ignores the rest.
  public func attribute(_ name: String, _ value: ElAttr?) -> Self {
    modified { $0.setAttribute(name, value) }
  }

  /// This element with the attribute `name` set to `value` (`attrs`).
  public func attribute(_ name: String, _ value: String) -> Self {
    attribute(name, ElAttr(value))
  }

  /// This element with the attribute `name` set to `value` (`attrs`).
  public func attribute(_ name: String, _ value: Int) -> Self {
    attribute(name, ElAttr(value))
  }

  /// This element with the attribute `name` set to `value` (`attrs`).
  public func attribute(_ name: String, _ value: Double) -> Self {
    attribute(name, ElAttr(value))
  }

  /// This element with the attribute `name` set to `value` (`attrs`).
  public func attribute(_ name: String, _ value: Bool) -> Self {
    attribute(name, ElAttr(value))
  }
}

extension ElInput {
  /// This element with the classes `names`, space-separated, for the program's style
  /// sheets (`class`). Names starting `sf` are the terminal's, and it drops them.
  public func `class`(_ names: String?) -> Self {
    setting("class", names)
  }

  /// This element with the attribute `data-<name>` set to `value`, or removed when
  /// `value` is nil (`attrs`). The terminal keeps it when `name` is lowercase ASCII
  /// letters, digits, `-` or `_`, and owns `data-id`, `data-role`, `data-tone`,
  /// `data-mark`, `data-href` and `data-scope`, which it never takes from here.
  public func data(_ name: String, _ value: ElAttr?) -> Self {
    modified { $0.setAttribute("data-" + name, value) }
  }

  /// This element with the attribute `data-<name>` set to `value` (`attrs`).
  public func data(_ name: String, _ value: String) -> Self {
    data(name, ElAttr(value))
  }

  /// This element with the attribute `data-<name>` set to `value` (`attrs`).
  public func data(_ name: String, _ value: Int) -> Self {
    data(name, ElAttr(value))
  }

  /// This element with the attribute `data-<name>` set to `value` (`attrs`).
  public func data(_ name: String, _ value: Double) -> Self {
    data(name, ElAttr(value))
  }

  /// This element with the attribute `data-<name>` set to `value` (`attrs`).
  public func data(_ name: String, _ value: Bool) -> Self {
    data(name, ElAttr(value))
  }

  /// This element with the attribute `aria-<name>` set to `value`, or removed when
  /// `value` is nil (`attrs`): `aria("live", "polite")`. The terminal owns `aria-label`,
  /// which ``Element/accessibilityLabel(_:)`` sets, and `aria-checked`.
  public func aria(_ name: String, _ value: ElAttr?) -> Self {
    modified { $0.setAttribute("aria-" + name, value) }
  }

  /// This element with the attribute `aria-<name>` set to `value` (`attrs`).
  public func aria(_ name: String, _ value: String) -> Self {
    aria(name, ElAttr(value))
  }

  /// This element with the attribute `aria-<name>` set to `value` (`attrs`).
  public func aria(_ name: String, _ value: Int) -> Self {
    aria(name, ElAttr(value))
  }

  /// This element with the attribute `aria-<name>` set to `value` (`attrs`).
  public func aria(_ name: String, _ value: Double) -> Self {
    aria(name, ElAttr(value))
  }

  /// This element with the attribute `aria-<name>` set to `value` (`attrs`).
  public func aria(_ name: String, _ value: Bool) -> Self {
    aria(name, ElAttr(value))
  }

  /// This element with the attribute `name` set to `value`, or removed when `value` is
  /// nil (`attrs`), for an attribute this SDK has no modifier for. The terminal sets only
  /// the names its allowlist holds, `data-*`, `aria-*`, `role`, `colspan` and `rowspan`,
  /// and ignores the rest.
  public func attribute(_ name: String, _ value: ElAttr?) -> Self {
    modified { $0.setAttribute(name, value) }
  }

  /// This element with the attribute `name` set to `value` (`attrs`).
  public func attribute(_ name: String, _ value: String) -> Self {
    attribute(name, ElAttr(value))
  }

  /// This element with the attribute `name` set to `value` (`attrs`).
  public func attribute(_ name: String, _ value: Int) -> Self {
    attribute(name, ElAttr(value))
  }

  /// This element with the attribute `name` set to `value` (`attrs`).
  public func attribute(_ name: String, _ value: Double) -> Self {
    attribute(name, ElAttr(value))
  }

  /// This element with the attribute `name` set to `value` (`attrs`).
  public func attribute(_ name: String, _ value: Bool) -> Self {
    attribute(name, ElAttr(value))
  }
}

extension AnyElement {
  /// Sets the attribute `name` of `attrs` to `value`, or removes it when `value` is nil,
  /// and removes `attrs` when it holds none.
  mutating func setAttribute(_ name: String, _ value: ElAttr?) {
    var attrs: [String: JSONValue] = [:]
    if case .object(let fields) = props["attrs"] {
      attrs = fields
    }
    attrs[name] = value?.json
    props["attrs"] = attrs.isEmpty ? nil : .object(attrs)
  }
}

/// What an `el`'s content closure holds: its text, then its children.
public struct ElContent<Action> {
  /// One part of the content, as it was written.
  enum Part {
    /// A child.
    case element(AnyElement<Action>)
    /// A string.
    case text(String)
  }

  /// The parts, in order.
  var parts: [Part]

  /// The element's `text`, the strings before its first child joined, or nil when it
  /// starts with a child; and its children, each later string a `span` holding it.
  var lowered: (text: String?, children: [AnyElement<Action>]) {
    var text: String?
    var children: [AnyElement<Action>] = []
    for part in parts {
      switch part {
      case .element(let element):
        children.append(element)
      case .text(let string) where children.isEmpty:
        text = (text ?? "") + string
      case .text(let string):
        children.append(El("span", Self(parts: [.text(string)])).anyElement)
      }
    }
    return (text, children)
  }
}

/// Collects an `el`'s content, whose handlers send `Action`: strings and nodes of any
/// kinds, `if` and `else`, `if let`, `switch` and `for`. The strings before the first
/// node are the element's `text`, and a string after one is a `span` of its own.
@resultBuilder
public enum ElBuilder<Action> {
  /// One child, of any kind.
  public static func buildExpression(_ element: some Element<Action>) -> ElContent<Action>
  {
    ElContent(parts: [.element(element.anyElement)])
  }

  /// A string: the element's `text` before its first child, a `span` after one.
  ///
  /// Generic rather than `String`, as ``ElementBuilder``'s is, so that a misspelled
  /// action in a handler is reported on its own line.
  public static func buildExpression(_ text: some StringProtocol) -> ElContent<Action> {
    ElContent(parts: [.text(String(text))])
  }

  /// The parts in order.
  public static func buildBlock(_ parts: ElContent<Action>...) -> ElContent<Action> {
    ElContent(parts: parts.flatMap { $0.parts })
  }

  /// The parts of an `if` that held, or none.
  public static func buildOptional(_ part: ElContent<Action>?) -> ElContent<Action> {
    part ?? ElContent(parts: [])
  }

  /// The parts of an `if`'s first branch.
  public static func buildEither(first: ElContent<Action>) -> ElContent<Action> {
    first
  }

  /// The parts of an `if`'s second branch.
  public static func buildEither(second: ElContent<Action>) -> ElContent<Action> {
    second
  }

  /// The parts of a `for` loop, each pass's in order.
  public static func buildArray(_ parts: [ElContent<Action>]) -> ElContent<Action> {
    ElContent(parts: parts.flatMap { $0.parts })
  }

  /// The parts of an `if #available` that held.
  public static func buildLimitedAvailability(_ part: ElContent<Action>) -> ElContent<
    Action
  > {
    part
  }
}
