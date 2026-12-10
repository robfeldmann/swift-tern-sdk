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

  // snippet.tabs-on-select
  /// These tabs sending what `action` makes of the id of the tab the user picks (the
  /// `select` event's `item`). The later of two handlers for one event wins.
  public func onSelect(_ action: @escaping (String) -> Action) -> Self {
    onSelect(.send(action))
  }

  /// These tabs running `action` with the id of the tab the user picks, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onSelect(_ action: @escaping (String) -> Void) -> Self {
    onSelect(.run(action))
  }

  /// The body of both `onSelect`s.
  private func onSelect(_ response: Response<String, Action>) -> Self {
    answering(.select, response) { event in
      guard case .select(let selection) = event, case .string(let id) = selection.item
      else {
        return nil
      }
      return id
    }
  }
  // snippet.end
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

  /// This trail showing at most `crumbs` crumbs, the first and the last `crumbs - 1`,
  /// with the ones between folded into a menu (`max`). Without it, or at `0`, it never
  /// folds.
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
  /// The later of two handlers for one event wins.
  public func onSelect(_ action: @escaping (BreadcrumbID) -> Action) -> Self {
    onSelect(.send(action))
  }

  /// This trail running `action` with the id of the crumb the user picks, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onSelect(_ action: @escaping (BreadcrumbID) -> Void) -> Self {
    onSelect(.run(action))
  }

  /// The body of both `onSelect`s.
  private func onSelect(_ response: Response<BreadcrumbID, Action>) -> Self {
    answering(.select, response) { event in
      guard case .select(let selection) = event,
        let id = BreadcrumbID(json: selection.item)
      else {
        return nil
      }
      return id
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
  /// `size`, called `label` (`"rows"`) after the counts. A page clamps into the page
  /// count.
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
  /// The later of two handlers for one event wins.
  public func onChange(_ action: @escaping (Int) -> Action) -> Self {
    onChange(.send(action))
  }

  /// This pager running `action` with the page the user pages to, where the overload
  /// above sends an action made of it.
  @_disfavoredOverload
  public func onChange(_ action: @escaping (Int) -> Void) -> Self {
    onChange(.run(action))
  }

  /// The body of both `onChange`s.
  private func onChange(_ response: Response<Int, Action>) -> Self {
    answering(.change, response) { event in
      guard case .change(let change) = event else {
        return nil
      }
      switch change.value {
      case .integer(let page): return page
      case .number(let page): return Int(exactly: page)
      default: return nil
      }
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
  /// picks (the `select` event's `item`). The later of two handlers for one event wins.
  public func onSelect(_ action: @escaping (String) -> Action) -> Self {
    onSelect(.send(action))
  }

  /// This nav running `action` with the id of the item or sub-item the user picks, where
  /// the overload above sends an action made of it.
  @_disfavoredOverload
  public func onSelect(_ action: @escaping (String) -> Void) -> Self {
    onSelect(.run(action))
  }

  /// The body of both `onSelect`s.
  private func onSelect(_ response: Response<String, Action>) -> Self {
    answering(.select, response) { event in
      guard case .select(let selection) = event, case .string(let id) = selection.item
      else {
        return nil
      }
      return id
    }
  }
}

/// A vertical listbox of `item` children (`list`). The program owns the selection and the
/// filtering: the list marks the filter's matches and draws the selection it is given.
///
/// Clicking an item sends `select` with this list's id, and double-clicking it sends
/// `activate`, each naming the item (`item`): answer them here, not on the item.
public struct List<Action>: Element {
  /// This list, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A list of `content`, the item whose full id is `selection` selected (`selected`).
  public init(
    selection: String? = nil, @ElementBuilder<Action> content: () -> [AnyElement<Action>]
  ) {
    anyElement = AnyElement(kind: "list", children: content())
    anyElement.set("selected", selection)
  }

  /// This list marking the matches of `query` in each item's label (`filter`). It hides
  /// nothing: give it the items already filtered.
  public func filter(_ query: String?) -> Self {
    setting("filter", query)
  }

  /// This list reading `text` when it has no items (`empty`).
  public func empty(_ text: some SpansConvertible) -> Self {
    setting("empty", text.spans)
  }

  /// This list capped at `height`, scrolling inside itself (`max`).
  public func max(_ height: ListMax?) -> Self {
    setting("max", height)
  }

  /// This list mounting only the rows in view, even under 200 items (`virtual`).
  public func virtual(_ virtual: Bool = true) -> Self {
    setting("virtual", virtual)
  }

  /// This list sending what `action` makes of the id of the item the user clicks (the
  /// `select` event's `item`). The later of two handlers for one event wins.
  public func onSelect(_ action: @escaping (String) -> Action) -> Self {
    onSelect(.send(action))
  }

  /// This list running `action` with the id of the item the user clicks, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onSelect(_ action: @escaping (String) -> Void) -> Self {
    onSelect(.run(action))
  }

  /// The body of both `onSelect`s.
  private func onSelect(_ response: Response<String, Action>) -> Self {
    answering(.select, response) { event in
      guard case .select(let selection) = event, case .string(let id) = selection.item
      else {
        return nil
      }
      return id
    }
  }

  /// This list sending what `action` makes of the id of the item the user double-clicks
  /// (the `activate` event's `item`). The later of two handlers for one event wins.
  public func onActivate(_ action: @escaping (String) -> Action) -> Self {
    onActivate(.send(action))
  }

  /// This list running `action` with the id of the item the user double-clicks, where
  /// the overload above sends an action made of it.
  @_disfavoredOverload
  public func onActivate(_ action: @escaping (String) -> Void) -> Self {
    onActivate(.run(action))
  }

  /// The body of both `onActivate`s.
  private func onActivate(_ response: Response<String, Action>) -> Self {
    answering(.activate, response) { event in
      guard case .activate(let selection) = event,
        case .string(let id) = selection.item
      else {
        return nil
      }
      return id
    }
  }
}

/// One row: an icon, a label, a dim detail, a value and keycaps (`item`). Inside a
/// ``List`` a click sends `select` and a double-click `activate` carrying the list's id,
/// with the item's as `item`, so ``List/onSelect(_:)-((String)->Action)`` and
/// ``List/onActivate(_:)-((String)->Action)`` answer them and the item's own
/// ``onSelect(_:)-(Action)`` and ``onActivate(_:)-(Action)`` are never reached. An item
/// with its own `actions.click` (the common `onClick`) sends that in `select`'s place,
/// and `onDoubleClick` in `activate`'s. Outside a list, `id` and `item` are both
/// the item's own id and the item's handlers answer.
public struct Item<Action>: Element {
  /// This item, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// An item reading `label`.
  public init(_ label: some SpansConvertible) {
    anyElement = AnyElement(kind: "item")
    anyElement.set("label", label.spans)
  }

  /// This item with `detail` after its label, dim, which truncates first (`detail`).
  public func detail(_ detail: (any SpansConvertible)?) -> Self {
    setting("detail", detail?.spans)
  }

  /// This item with `value` at its right (`value`).
  public func value(_ value: (any SpansConvertible)?) -> Self {
    setting("value", value?.spans)
  }

  /// This item drawn after `icon` (`icon`).
  public func icon(_ icon: IconName?) -> Self {
    setting("icon", icon)
  }

  /// This item showing the keys `first` and `more` as keycaps at its end (`hint`, a list,
  /// even of one key): `"cmd", "enter"`. Display only: it binds nothing.
  public func hint(_ first: String, _ more: String...) -> Self {
    setting("hint", [first] + more)
  }

  /// This item showing `keys` as keycaps at its end (`hint`, a list). Display only: it
  /// binds nothing.
  public func hint(_ keys: [String]) -> Self {
    setting("hint", keys)
  }

  /// This item dimmed and inert, sending no `select` or `activate` (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    setting("disabled", disabled)
  }

  /// This item, outside a list, sending `action` when the user clicks it (`select`, whose
  /// `id` is then this item's own). Inside a list the event carries the list's id, so the
  /// list's ``List/onSelect(_:)-((String)->Action)`` answers it and this handler is never
  /// reached; an item with its own `onClick` sends that in `select`'s place.
  /// The later of two handlers for one event wins.
  public func onSelect(_ action: Action) -> Self {
    modified { $0.handle(.event(.select), .send(action)) }
  }

  /// This item, outside a list, running `action` when the user clicks it, where the
  /// overload above sends an action.
  @_disfavoredOverload
  public func onSelect(_ action: @escaping () -> Void) -> Self {
    modified { $0.handle(.event(.select), .run(action)) }
  }

  /// This item, outside a list, sending `action` when the user double-clicks it
  /// (`activate`). Inside a list the event carries the list's id, so the list's
  /// ``List/onActivate(_:)-((String)->Action)`` answers it and this handler is never
  /// reached; an item with its own `onDoubleClick` sends that in `activate`'s place.
  /// The later of two handlers for one event wins.
  public func onActivate(_ action: Action) -> Self {
    modified { $0.handle(.event(.activate), .send(action)) }
  }

  /// This item, outside a list, running `action` when the user double-clicks it, where
  /// the overload above sends an action.
  @_disfavoredOverload
  public func onActivate(_ action: @escaping () -> Void) -> Self {
    modified { $0.handle(.event(.activate), .run(action)) }
  }
}

/// A button that opens a popover of rows (`menu`). Running a row sends an `action` event
/// whose act is the row's id: answer it with `onAction(_:action:)`.
public struct Menu<Action>: Element {
  /// This menu, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A menu of `items`, its trigger reading `text` after `icon`.
  public init(_ text: String? = nil, icon: IconName? = nil, items: [MenuItem]) {
    anyElement = AnyElement(kind: "menu")
    anyElement.set("text", text)
    anyElement.set("icon", icon)
    anyElement.set("items", JSONValue.array(items.map(\.json)))
  }

  /// This menu's trigger drawn as `variant` (`trigger`).
  public func trigger(_ variant: ButtonVariant) -> Self {
    setting("trigger", variant)
  }

  /// This menu's trigger at `size` (`size`): ``ControlSize/sm`` or ``ControlSize/md``.
  public func controlSize(_ size: ControlSize) -> Self {
    setting("size", size)
  }

  /// This menu's popover look (`variant`): ``MenuVariant/dense``, else
  /// ``MenuVariant/default``.
  public func variant(_ variant: MenuVariant) -> Self {
    setting("variant", variant)
  }

  /// This menu's popover lined up with the `alignment` edge of its trigger (`align`).
  public func align(_ alignment: MenuAlign) -> Self {
    setting("align", alignment)
  }

  /// This menu's trigger with a caret after its text (`caret`).
  public func caret(_ caret: Bool = true) -> Self {
    setting("caret", caret)
  }

  /// This menu's popover showing when `open` is true (`open`). It wins over what the
  /// pointer did until it changes.
  public func open(_ open: Bool = true) -> Self {
    setting("open", open)
  }

  /// This menu with the row whose id is `active` highlighted, the keyboard cursor
  /// (`active`); a row in a submenu opens the submenus above it.
  public func active(_ active: String?) -> Self {
    setting("active", active)
  }

  /// This menu dimmed and inert (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    setting("disabled", disabled)
  }

  /// This menu dimmed and inert, with `reason` as its tooltip (`disabled`).
  public func disabled(reason: String) -> Self {
    setting("disabled", reason)
  }

  /// This menu sending what `action` makes of whether its popover is now open (the
  /// `toggle` event's `open`). The later of two handlers for one event wins.
  public func onToggle(_ action: @escaping (Bool) -> Action) -> Self {
    onToggle(.send(action))
  }

  /// This menu running `action` with whether its popover is now open, where the overload
  /// above sends an action made of it.
  @_disfavoredOverload
  public func onToggle(_ action: @escaping (Bool) -> Void) -> Self {
    onToggle(.run(action))
  }

  /// The body of both `onToggle`s.
  private func onToggle(_ response: Response<Bool, Action>) -> Self {
    answering(.toggle, response) { event in
      guard case .toggle(let toggle) = event, let open = toggle.open else {
        return nil
      }
      return open
    }
  }
}

/// A row of titles that open menus (`menubar`). Running a row sends an `action` event
/// whose act is the row's id and whose `item` is the menu's id (`onAction(_:action:)`).
public struct Menubar<Action>: Element {
  /// This menubar, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A menubar of `menus` in order.
  public init(_ menus: [MenubarMenu]) {
    anyElement = AnyElement(kind: "menubar")
    anyElement.set("menus", menus.map(\.json))
  }

  /// This menubar's look (`variant`): ``MenubarVariant/pill``, else
  /// ``MenubarVariant/strip``.
  public func variant(_ variant: MenubarVariant) -> Self {
    setting("variant", variant)
  }

  /// This menubar's mark, drawn before the titles (`icon`).
  public func icon(_ icon: IconName?) -> Self {
    setting("icon", icon)
  }

  /// This menubar with the menu whose id is `open` showing (`open`). It wins over what
  /// the pointer did until it changes.
  public func open(_ open: String?) -> Self {
    setting("open", open)
  }

  /// This menubar with the row whose id is `active` highlighted in the open menu, the
  /// keyboard cursor (`active`).
  public func active(_ active: String?) -> Self {
    setting("active", active)
  }

  /// This menubar sending what `action` makes of the id of the menu that opened or closed
  /// and whether it is now open (the `toggle` event's `item` and `open`).
  /// The later of two handlers for one event wins.
  public func onToggle(_ action: @escaping (_ menu: String, _ open: Bool) -> Action)
    -> Self
  {
    onToggle(.send { action($0.menu, $0.open) })
  }

  /// This menubar running `action` with the id of the menu that opened or closed and
  /// whether it is now open, where the overload above sends an action made of them.
  @_disfavoredOverload
  public func onToggle(_ action: @escaping (_ menu: String, _ open: Bool) -> Void)
    -> Self
  {
    onToggle(.run { action($0.menu, $0.open) })
  }

  /// The body of both `onToggle`s.
  private func onToggle(_ response: Response<(menu: String, open: Bool), Action>) -> Self
  {
    answering(.toggle, response) { event in
      guard case .toggle(let toggle) = event, let menu = toggle.item,
        let open = toggle.open
      else {
        return nil
      }
      return (menu, open)
    }
  }
}
