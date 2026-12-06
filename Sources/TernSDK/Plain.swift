import TernCore

/// `element` as plain text, as the `main` region of a page (see
/// ``plain(_:columns:)-(SurfaceRegions,_)`` for how it is written): what a program prints
/// where there is no Tern.
public func plain(_ element: some Element, columns: Int) -> String {
  plain(element.anyElement.lowered(id: "main") { _, _ in }, columns: columns)
}

/// `element`, which has no actions, as plain text, as
/// ``plain(_:columns:)-(Element,_)`` writes any element: a kind whose `Action` nothing
/// else names, as `Badge("deployed")`, is written without spelling out `Never`.
public func plain(_ element: some Element<Never>, columns: Int) -> String {
  plain(element.anyElement.lowered(id: "main") { _, _ in }, columns: columns)
}

/// `page` as plain text, its regions one after the other, `main` first, then `dock`,
/// then `layer` (see ``plain(_:columns:)-(SurfaceRegions,_)`` for how it is written).
public func plain<Action>(_ page: Page<Action>, columns: Int) -> String {
  plain(page.render().regions, columns: columns)
}
