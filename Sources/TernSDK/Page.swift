public import TernCore
import TernWire

/// A surface's content as a program describes it: the root of each region it fills, whose
/// handlers send `Action`. `main` is the body; `dock` is pinned to the window's bottom,
/// and `layer` floats over both. A page fills any of the three without the others, and a
/// region it leaves out is left out of the surface.
public struct Page<Action> {
  /// The body's root.
  var main: AnyElement<Action>?
  /// The dock's root.
  var dock: AnyElement<Action>?
  /// The layer's root.
  var layer: AnyElement<Action>?

  /// A page whose body is `main`.
  public init(main: some Element<Action>) {
    self.init(main: main.anyElement, dock: nil, layer: nil)
  }

  /// A page with no body, of `dock` alone.
  public init(dock: some Element<Action>) {
    self.init(main: nil, dock: dock.anyElement, layer: nil)
  }

  /// A page with no body, of `layer` alone.
  public init(layer: some Element<Action>) {
    self.init(main: nil, dock: nil, layer: layer.anyElement)
  }

  /// A page whose body is `main`, over `dock`.
  public init(main: some Element<Action>, dock: some Element<Action>) {
    self.init(main: main.anyElement, dock: dock.anyElement, layer: nil)
  }

  /// A page whose body is `main`, under `layer`.
  public init(main: some Element<Action>, layer: some Element<Action>) {
    self.init(main: main.anyElement, dock: nil, layer: layer.anyElement)
  }

  /// A page with no body, of `dock` under `layer`.
  public init(dock: some Element<Action>, layer: some Element<Action>) {
    self.init(main: nil, dock: dock.anyElement, layer: layer.anyElement)
  }

  /// A page whose body is `main`, over `dock`, under `layer`.
  public init(
    main: some Element<Action>, dock: some Element<Action>, layer: some Element<Action>
  ) {
    self.main = main.anyElement
    self.dock = dock.anyElement
    self.layer = layer.anyElement
  }

  /// The roots given.
  private init(
    main: AnyElement<Action>?, dock: AnyElement<Action>?, layer: AnyElement<Action>?
  ) {
    self.main = main
    self.dock = dock
    self.layer = layer
  }

  /// The page as the wire's nodes, each region's root with the id of its region and each
  /// node with the id the reconciler derives for it, and its handlers beside them by
  /// those ids.
  public func render() -> Rendering<Action> {
    var handlers = Handlers<Action>()
    func lower(_ root: AnyElement<Action>?, _ region: String) -> Node? {
      root?.lowered(id: region) { id, node in
        handlers.byID[ScalarKey(id: id)] = node
      }
    }
    let regions = SurfaceRegions(
      main: lower(main, "main"), dock: lower(dock, "dock"), layer: lower(layer, "layer"))
    return Rendering(regions: regions, handlers: handlers)
  }

  /// This page with each action its handlers send passed through `transform`: a child
  /// feature's page becomes its parent's.
  public func map<Parent>(_ transform: @escaping (Action) -> Parent) -> Page<Parent> {
    Page<Parent>(
      main: main?.map(transform), dock: dock?.map(transform), layer: layer?.map(transform)
    )
  }
}

/// A rendered page: the wire's nodes of each region, which a session sends and the
/// reconciler diffs, and the handlers of its nodes, kept beside them so the nodes hold
/// none.
public struct Rendering<Action> {
  /// The regions' roots, as the wire carries them.
  public var regions: SurfaceRegions
  /// The handlers of the regions' nodes, by each node's id.
  public var handlers: Handlers<Action>

  /// The action the handler of the node `event` names sends for it, or nil when there is
  /// none or the handler is a closure: what a session does with an event the terminal
  /// reports on this page. A closure handler is reached only through a session, which
  /// gives it back as ``PageSessionInput/closure(_:from:)``; a program that drives a
  /// rendering itself cannot run one.
  public func action(for event: RoutedEvent) -> Action? {
    handlers.action(for: event)
  }
}
