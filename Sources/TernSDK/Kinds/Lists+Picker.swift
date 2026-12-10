import TernWire

/// A data-first modal sheet (`picker`): you send the catalog and what to show, and Tern
/// draws a sheet with a search head, scopes, tabs, fact columns, virtualized rows, a
/// preview pane and an action bar. Place it in the `layer` region; its keys are yours, so
/// handle them and render it again with a new `selection`, ``query(_:)`` and the rest.
/// Its trailing closure is the preview pane.
public struct Picker<Action>: Element {
  /// This picker, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A picker of the catalog `items`, the row whose id is `selection` selected
  /// (`selected`), and `preview` drawn in its pane. An empty catalog goes out as it is.
  public init(
    items: [PickerItem], selection: String? = nil,
    @ElementBuilder<Action> preview: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "picker", children: preview())
    anyElement.set("items", JSONValue.array(items.map(\.json)))
    anyElement.set("selected", selection)
  }

  /// A picker that leaves its catalog as it was, which an update changes with
  /// ``itemsAdd(_:)`` and ``itemsDel(_:)``, the row whose id is `selection` selected
  /// (`selected`), and `preview` drawn in its pane.
  public init(
    selection: String? = nil,
    @ElementBuilder<Action> preview: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "picker", children: preview())
    anyElement.set("selected", selection)
  }

  /// This picker's sheet size (`size`).
  public func size(_ size: PickerSize) -> Self {
    setting("size", size)
  }

  /// This picker's row template (`layout`).
  public func layout(_ layout: PickerLayout) -> Self {
    setting("layout", layout)
  }

  /// This picker's preview pane placement (`preview`).
  public func preview(_ preview: PickerPreview) -> Self {
    setting("preview", preview)
  }

  /// This picker headed `title` (`title`), else by its icon and the search alone. The
  /// common `help(_:)` writes this same prop, so a picker has no tooltip and a later
  /// `help` replaces this heading.
  public func title(_ title: some SpansConvertible) -> Self {
    setting("title", title.spans)
  }

  /// This picker's second part of the heading (`subtitle`).
  public func subtitle(_ subtitle: some SpansConvertible) -> Self {
    setting("subtitle", subtitle.spans)
  }

  /// This picker's head led by `icon` (`icon`).
  public func icon(_ icon: IconName) -> Self {
    setting("icon", icon)
  }

  /// This picker's search text (`query`); an empty one shows the placeholder, none hides
  /// the search.
  public func query(_ query: String?) -> Self {
    setting("query", query)
  }

  /// This picker's caret position in its query, in UTF-16 units (`cursor`).
  public func cursor(_ cursor: Int) -> Self {
    setting("cursor", cursor)
  }

  /// This picker's search placeholder (`placeholder`).
  public func placeholder(_ text: String) -> Self {
    setting("placeholder", text)
  }

  /// What this picker's rows are, used in its placeholder and empty text (`noun`).
  public func noun(_ noun: String) -> Self {
    setting("noun", noun)
  }

  /// The part of this picker your keys drive (`focus`).
  public func focus(_ focus: PickerFocus) -> Self {
    setting("focus", focus)
  }

  /// What this picker shows (`state`).
  public func state(_ state: PickerState) -> Self {
    setting("state", state)
  }

  /// This picker's error card text, for ``PickerState/error`` (`message`).
  public func message(_ message: some SpansConvertible) -> Self {
    setting("message", message.spans)
  }

  /// This picker's text when it has no rows and no query (`empty`).
  public func empty(_ text: some SpansConvertible) -> Self {
    setting("empty", text.spans)
  }

  /// This picker's catalog size, which its count reads against the rows shown (`total`).
  public func total(_ total: Int) -> Self {
    setting("total", total)
  }

  /// Items added to, or replacing in, this picker's catalog by id (`itemsAdd`). An empty
  /// list sends nothing.
  public func itemsAdd(_ items: [PickerItem]) -> Self {
    setting("itemsAdd", items.isEmpty ? nil : JSONValue.array(items.map(\.json)))
  }

  /// The ids of the items removed from this picker's catalog (`itemsDel`). An empty list
  /// sends nothing.
  public func itemsDel(_ ids: [String]) -> Self {
    setting("itemsDel", ids.isEmpty ? nil : JSONValue.array(ids.map(JSONValue.string)))
  }

  /// What this picker shows, in order: row ids and group headers (`order`). An empty list
  /// sends nothing.
  public func order(_ order: [PickerOrder]) -> Self {
    setting("order", order.isEmpty ? nil : JSONValue.array(order.map(\.json)))
  }

  /// The ids of the rows marked current with a check (`current`). An empty list sends
  /// nothing.
  public func current(_ ids: [String]) -> Self {
    setting("current", ids.isEmpty ? nil : JSONValue.array(ids.map(JSONValue.string)))
  }

  /// The ranges of each row's label a search matched, by row id (`hits`); they win over
  /// a row's own. An empty table sends nothing.
  public func hits(_ hits: [String: [PickerHit]]) -> Self {
    setting(
      "hits",
      hits.isEmpty
        ? nil : JSONValue.object(hits.mapValues { JSONValue.array($0.map(\.json)) }))
  }

  /// This picker's fact columns, at most eight (`columns`). An empty list sends nothing.
  public func columns(_ columns: [PickerColumn]) -> Self {
    setting("columns", columns.isEmpty ? nil : JSONValue.array(columns.map(\.json)))
  }

  /// This picker's confirm strip over the selected row (`confirm`).
  public func confirm(_ confirm: PickerConfirm?) -> Self {
    setting("confirm", confirm)
  }

  /// This picker's scope column (`scopes`). An empty list sends nothing.
  public func scopes(_ scopes: [PickerScope]) -> Self {
    setting("scopes", scopes.isEmpty ? nil : JSONValue.array(scopes.map(\.json)))
  }

  /// The id of the active scope (`scope`).
  public func scope(_ id: String?) -> Self {
    setting("scope", id)
  }

  /// This picker's tab row over the list (`tabs`). An empty list sends nothing.
  public func tabs(_ tabs: [PickerTab]) -> Self {
    setting("tabs", tabs.isEmpty ? nil : JSONValue.array(tabs.map(\.json)))
  }

  /// The id of the active tab (`tab`).
  public func tab(_ id: String?) -> Self {
    setting("tab", id)
  }

  /// This picker's row of switch chips above its action bar (`strip`).
  public func strip(_ strip: PickerStrip?) -> Self {
    setting("strip", strip)
  }

  /// This picker's action bar (`actions`). An empty list sends nothing.
  public func actions(_ actions: [PickerAction]) -> Self {
    setting("actions", actions.isEmpty ? nil : JSONValue.array(actions.map(\.json)))
  }

  /// This picker sending what `action` makes of the id of the row the user clicks (the
  /// `select` event's `item`). The later of two handlers for one event wins.
  public func onSelect(_ action: @escaping (String) -> Action) -> Self {
    onSelect(.send(action))
  }

  /// This picker running `action` with the id of the row the user clicks, where the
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

  /// This picker sending what `action` makes of the id of the row the user activates:
  /// clicks again or double-clicks, never a disabled one (the `activate` event's `item`).
  /// The later of two handlers for one event wins.
  public func onActivate(_ action: @escaping (String) -> Action) -> Self {
    onActivate(.send(action))
  }

  /// This picker running `action` with the id of the row the user activates, where the
  /// overload above sends an action made of it.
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

  /// This picker sending what `action` makes of the id of the scope the user clicks (the
  /// `action` event of the act `scope`, its `value`). A value that is not a string sends
  /// nothing. The later of two handlers for one event wins.
  public func onScope(_ action: @escaping (String) -> Action) -> Self {
    onValue(of: "scope", .send(action))
  }

  /// This picker running `action` with the id of the scope the user clicks, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onScope(_ action: @escaping (String) -> Void) -> Self {
    onValue(of: "scope", .run(action))
  }

  /// This picker sending what `action` makes of the id of the tab the user clicks (the
  /// `action` event of the act `tab`, its `value`). A value that is not a string sends
  /// nothing. The later of two handlers for one event wins.
  public func onTab(_ action: @escaping (String) -> Action) -> Self {
    onValue(of: "tab", .send(action))
  }

  /// This picker running `action` with the id of the tab the user clicks, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onTab(_ action: @escaping (String) -> Void) -> Self {
    onValue(of: "tab", .run(action))
  }

  /// This picker sending what `action` makes of the id of the strip chip the user clicks
  /// (the `action` event of the act `strip`, its `value`). A value that is not a string
  /// sends nothing. The later of two handlers for one event wins.
  public func onStrip(_ action: @escaping (String) -> Action) -> Self {
    onValue(of: "strip", .send(action))
  }

  /// This picker running `action` with the id of the strip chip the user clicks, where
  /// the overload above sends an action made of it.
  @_disfavoredOverload
  public func onStrip(_ action: @escaping (String) -> Void) -> Self {
    onValue(of: "strip", .run(action))
  }

  private func onValue(of act: String, _ response: Response<String, Action>) -> Self {
    answering(act: Act(rawValue: act), response) { payload in
      guard case .string(let id)? = payload.value
      else {
        return nil
      }
      return id
    }
  }
}
