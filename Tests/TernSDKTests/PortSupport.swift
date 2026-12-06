import TernCore
import TernSDK
import TernWire

/// What the port tests of the kinds read of a builder: the node it renders to as a page's
/// `main`, and the props and children of it.
enum Port {
  /// The node `element` renders to as a page's `main`.
  static func node(_ element: some Element<SampleAction>) -> Node {
    guard let main = Page(main: element).render().regions.main else {
      preconditionFailure("a page of a main renders a main")
    }
    return main
  }

  /// The props of the node `element` renders to.
  static func props(_ element: some Element<SampleAction>) -> [String: JSONValue] {
    node(element).props
  }

  /// The node `element` renders to, as the wire's `{k, p, c}` object without ids, the
  /// form the ports' tests compare.
  static func json(_ element: some Element<SampleAction>) -> JSONValue {
    json(of: node(element))
  }

  /// `node` as the wire's `{k, p, c}` object without ids; an empty `p` and `c` are left
  /// out.
  static func json(of node: Node) -> JSONValue {
    var object: [String: JSONValue] = ["k": .string(node.kind.rawValue)]
    if !node.props.isEmpty {
      object["p"] = .object(node.props)
    }
    if !node.children.isEmpty {
      object["c"] = .array(node.children.map { json(of: $0) })
    }
    return .object(object)
  }

  /// The action `element` answers an `action` event of `act` on its own node with.
  static func answer(
    _ element: some Element<SampleAction>, _ act: String = "click",
    value: JSONValue? = nil
  ) -> SampleAction? {
    let page = Page(main: element).render()
    guard let node = page.regions.main?.id else {
      return nil
    }
    return page.action(
      for: RoutedEvent(
        surface: nil, node: node,
        event: .action(ActionEvent(surface: "s1", id: node, act: act, value: value))))
  }

  /// The action the page `page` answers `event` on the node `node` with.
  static func route(
    _ page: Page<SampleAction>, _ event: Event, on node: String
  ) -> SampleAction? {
    page.render().action(for: RoutedEvent(surface: nil, node: node, event: event))
  }

  /// The kinds of the children of the node `element` renders to.
  static func rawKinds(_ element: some Element<SampleAction>) -> [String] {
    node(element).children.map { $0.kind.rawValue }
  }
}
