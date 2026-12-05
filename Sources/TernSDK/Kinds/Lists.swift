import TernWire

/// A row of tabs, one of them active (`tabs`). Picking a tab sends a `select` event
/// naming it; the program makes it active.
public struct Tabs<Action>: Element {
  /// These tabs, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The tabs `items` in order, the one whose id is `selection` active.
  public init(_ items: [TabsItem], selection: String?) {
    anyElement = AnyElement(kind: "tabs")
    anyElement.set("items", items)
    anyElement.set("active", selection)
  }

  /// These tabs' look (`variant`): ``TabsVariant/segmented``, else
  /// ``TabsVariant/underline``.
  public func variant(_ variant: TabsVariant) -> Self {
    setting("variant", variant)
  }

  /// These tabs sending what `action` makes of the id of the tab the user picks (the
  /// `select` event's `item`).
  public func onSelect(_ action: @escaping (String) -> Action) -> Self {
    modified { element in
      element.handle(
        .event(.select),
        .derive { event in
          guard case .select(let selection) = event, case .string(let id) = selection.item
          else {
            return nil
          }
          return action(id)
        })
    }
  }
}

/// The trail from a root to where the user is (`breadcrumb`). A click on a crumb but the
/// last sends a `select` event naming it; the program navigates and sends the new trail.
public struct Breadcrumb<Action>: Element {
  /// This breadcrumb, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A trail of `items`, root first, the last the current place.
  public init(_ items: [BreadcrumbItem]) {
    anyElement = AnyElement(kind: "breadcrumb")
    anyElement.set("items", items)
  }

  /// This trail's look (`variant`): ``BreadcrumbVariant/path``, else
  /// ``BreadcrumbVariant/chevron``.
  public func variant(_ variant: BreadcrumbVariant) -> Self {
    setting("variant", variant)
  }

  /// This trail showing at most `crumbs` crumbs, the first and the last `crumbs - 1`, with
  /// the ones between folded into a menu (`max`). Without it, or at `0`, it never folds.
  public func max(_ crumbs: Int?) -> Self {
    setting("max", crumbs)
  }

  /// This trail with the menu of its folded crumbs open when `open` is true (`open`). It
  /// wins over what the user did until it changes.
  public func open(_ open: Bool = true) -> Self {
    setting("open", open)
  }

  /// This trail with the crumb whose id is `active` under the keyboard cursor (`active`).
  public func active(_ active: String?) -> Self {
    setting("active", active)
  }

  /// This trail sending what `action` makes of the id of the crumb the user picks, in a
  /// shown crumb or in the fold's menu (the `select` event's `item`).
  public func onSelect(_ action: @escaping (BreadcrumbID) -> Action) -> Self {
    modified { element in
      element.handle(
        .event(.select),
        .derive { event in
          guard case .select(let selection) = event,
            let id = BreadcrumbID(json: selection.item)
          else {
            return nil
          }
          return action(id)
        })
    }
  }
}

/// The control under a paged table or list (`pager`). It is sent the page and the counts;
/// the user paging sends a `change` event with the page, and the `more` look's row an
/// `action` event with the act `more` (`onAction("more", action:)`).
public struct Pager<Action>: Element {
  /// This pager, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A pager at the 1-based `page`, of `pages` pages, else `total` items in pages of
  /// `size`, called `label` (`"rows"`) after the counts. A page clamps into the page count.
  public init(
    page: Int? = nil, pages: Int? = nil, total: Int? = nil, size: Int? = nil,
    label: String? = nil
  ) {
    anyElement = AnyElement(kind: "pager")
    anyElement.set("page", page)
    anyElement.set("pages", pages)
    anyElement.set("total", total)
    anyElement.set("size", size)
    anyElement.set("label", label)
  }

  /// This pager's look (`variant`): ``PagerVariant/pages``, ``PagerVariant/more``, else
  /// ``PagerVariant/range``.
  public func variant(_ variant: PagerVariant) -> Self {
    setting("variant", variant)
  }

  /// This pager showing a turning ring while the program loads a page (`loading`); the
  /// `more` row sends nothing until it is false.
  public func loading(_ loading: Bool = true) -> Self {
    setting("loading", loading)
  }

  /// This pager sending what `action` makes of the page the user pages to (the `change`
  /// event's `value`, 1-based and in range).
  public func onChange(_ action: @escaping (Int) -> Action) -> Self {
    modified { element in
      element.handle(
        .event(.change),
        .derive { event in
          guard case .change(let change) = event else {
            return nil
          }
          switch change.value {
          case .integer(let page): return action(page)
          case .number(let page): return Int(exactly: page).map(action)
          default: return nil
          }
        })
    }
  }
}

/// A navigation bar of an app's sections, the active one marked (`nav`). A click on an
/// item without sub-items, or on a sub-item, sends a `select` event naming it; the
/// program echoes it back as the active one.
public struct Nav<Action>: Element {
  /// This nav, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A nav of `items` in order, the one whose id (or whose sub-item's id) is `active`
  /// marked.
  public init(_ items: [NavItem], active: String? = nil) {
    anyElement = AnyElement(kind: "nav")
    anyElement.set("items", items)
    anyElement.set("active", active)
  }

  /// This nav's look (`variant`): ``NavVariant/links``, else ``NavVariant/pills``.
  public func variant(_ variant: NavVariant) -> Self {
    setting("variant", variant)
  }

  /// This nav with the menu of the item whose id is `open` showing (`open`). It wins over
  /// what the user did until it changes.
  public func open(_ open: String?) -> Self {
    setting("open", open)
  }

  /// This nav sending what `action` makes of the id of the item or sub-item the user
  /// picks (the `select` event's `item`).
  public func onSelect(_ action: @escaping (String) -> Action) -> Self {
    modified { element in
      element.handle(
        .event(.select),
        .derive { event in
          guard case .select(let selection) = event, case .string(let id) = selection.item
          else {
            return nil
          }
          return action(id)
        })
    }
  }
}
