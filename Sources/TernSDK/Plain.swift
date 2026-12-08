import TernCore

/// `element` as plain text, as the one child of a `col` that is the root of the `main`
/// region of a page (see ``/TernCore/plain(_:columns:)-(SurfaceRegions,_)`` of
/// ``/TernCore/SurfaceRegions`` for how it is written): what a program prints where
/// there is no Tern. The `col` is written as its children are, so the text is that of
/// `element` alone.
public func plain(_ element: some Element, columns: Int) -> String {
  plain(element.mainRoot(), columns: columns)
}

/// `element`, which has no actions, as plain text, as
/// ``plain(_:columns:)-(Element,_)`` writes any element: a kind whose `Action` nothing
/// else names, as `Badge("deployed")`, is written without spelling out `Never`.
public func plain(_ element: some Element<Never>, columns: Int) -> String {
  plain(element.mainRoot(), columns: columns)
}

extension Element {
  /// A `col` holding this element alone, the root that a bare element is given in a
  /// region: Tern draws a region's children and not the region's own root, so a bare
  /// element is the one child (`main.0`, or `main.<key>` when it has a key) of a `col`
  /// and is drawn with its own kind and props, as the other SDKs send a view of one
  /// element.
  var rootedInColumn: AnyElement<Action> {
    Col { self }.anyElement
  }

  /// The `main` region's root of a bare element, as the nodes `plain` writes: the
  /// element in a `col`, lowered with the id `main` and no handlers.
  func mainRoot() -> Node {
    rootedInColumn.lowered(id: "main") { _, _ in }
  }
}

/// `page` as plain text, its regions one after the other, `main` first, then `dock`,
/// then `layer` (see ``/TernCore/plain(_:columns:)-(SurfaceRegions,_)`` of
/// ``/TernCore/SurfaceRegions`` for how it is written).
public func plain<Action>(_ page: Page<Action>, columns: Int) -> String {
  plain(page.render().regions, columns: columns)
}
