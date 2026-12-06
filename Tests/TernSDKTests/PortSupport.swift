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

  /// `node` as the wire's `{k, p, c}` object, with its id and its children's when `ids`
  /// is true; an empty `p` and `c` are left out.
  static func json(of node: Node, ids: Bool = false) -> JSONValue {
    var object: [String: JSONValue] = ["k": .string(node.kind.rawValue)]
    if ids {
      object["id"] = .string(node.id)
    }
    if !node.props.isEmpty {
      object["p"] = .object(node.props)
    }
    if !node.children.isEmpty {
      object["c"] = .array(node.children.map { json(of: $0, ids: ids) })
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

  /// A session whose `hello` reply grants eight credits.
  static func connectedSession() -> PageSession<SampleAction> {
    var session = PageSession<SampleAction>(
      ProgramSession.Configuration(hello: HelloQuery(versions: [1], app: "test")))
    _ = session.start()
    let hello =
      #"{"r":"hello","v":1,"term":"tern","ver":"0.4.3","kinds":[],"features":[],"#
      + #""apc":65536,"credits":8,"cols":100,"dark":false,"reduceMotion":false}"#
    _ = session.read(Array("\u{1B}_tsp;r;\(hello)\u{1B}\\".utf8))
    return session
  }

  /// The bytes of an event the terminal writes, `body` being its JSON.
  static func eventBytes(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;e;\(body)\u{1B}\\".utf8)
  }

  /// The kinds of the children of the node `element` renders to.
  static func rawKinds(_ element: some Element<SampleAction>) -> [String] {
    node(element).children.map { $0.kind.rawValue }
  }
}
