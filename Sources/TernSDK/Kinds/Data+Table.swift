import TernWire

/// Rows of cells under column headers (`table`): rows that can be picked, sorted and
/// acted on. Cells are keyed by column, so a row whose cells change patches in place.
///
/// A click on a selectable row sends `select` and a double click `activate`, with the
/// table as the event's node and the row as its `item`, so a handler is the table's
/// (`onSelect`, `onActivate`), and so are those of a row's menu, a button cell and the
/// selection bar (`onAction`, whose event carries the row as `item`). The table keeps no
/// selection, picks or sort of its own: the program sends them back (`selected`,
/// `picked`, `sort`), and a value wins over the user's last click only when it changes
/// from what the program sent last.
public struct Table<Action>: Element {
  /// This table, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A table of `rows`, top to bottom (`rows`: an id already used is skipped), under
  /// `columns`, left to right (`cols`). The header row exists only when some column has
  /// a `head`.
  public init(columns: [TableColumn], rows: [TableRow]) {
    anyElement = AnyElement(kind: "table")
    anyElement.set("cols", columns)
    anyElement.set("rows", rows)
  }

  /// This table whose rows take clicks when `selectable` is true (`selectable`): a hover
  /// tint, a pointer, `select` on a click and `activate` on a double click.
  public func selectable(_ selectable: Bool = true) -> Self {
    setting("selectable", selectable)
  }

  /// This table with the row whose id is `id` drawn selected (`selected`), and brought
  /// into view when it changes while the table is on screen. It draws without
  /// `selectable` too, for a selection moved only by keys.
  public func selected(_ id: String?) -> Self {
    setting("selected", id)
  }

  /// This table with `text` shown, muted and centered, when it has no rows (`empty`).
  public func empty(_ text: some SpansConvertible) -> Self {
    modified { $0.set("empty", text.spans) }
  }

  /// This table sorted by `sort` (`sort`), the column's header drawn with its arrow.
  public func sort(_ sort: TableSort?) -> Self {
    setting("sort", sort)
  }

  /// This table whose rows are picked several at a time when `multi` is true (`multi`):
  /// a click toggles one, a shift-click picks a range, and each change sends `change`
  /// (`onChange`).
  public func multi(_ multi: Bool = true) -> Self {
    setting("multi", multi)
  }

  /// This table with the rows whose ids are `ids` picked (`picked`), counting ids the
  /// rows don't hold.
  public func picked(_ ids: [String]) -> Self {
    setting("picked", ids)
  }

  /// This table's look of picks and sort (`variant`), by default
  /// ``TableVariant/check``.
  public func variant(_ variant: TableVariant) -> Self {
    setting("variant", variant)
  }

  /// This table with `buttons` in its selection bar, left to right (`bar`), each sending
  /// an `action` event of its act while rows are picked.
  public func bar(_ buttons: [TableButton]) -> Self {
    setting("bar", buttons)
  }

  /// This table with `hint` after the count in its selection bar (`hint`), muted: the
  /// keys the program takes, say.
  public func hint(_ hint: some SpansConvertible) -> Self {
    modified { $0.set("hint", hint.spans) }
  }

  /// This table sending what `action` makes of the id of the row the user clicks (the
  /// `select` event's `item`). The event's node is the table, so the handler is the
  /// table's. A table picked with `multi` that is also selectable sends it after
  /// `change`. The later of two handlers for one event wins.
  public func onSelect(_ action: @escaping (String) -> Action) -> Self {
    onSelect(.send(action))
  }

  /// This table running `action` with the id of the row the user clicks, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onSelect(_ action: @escaping (String) -> Void) -> Self {
    onSelect(.run(action))
  }

  /// The body of both `onSelect`s.
  private func onSelect(_ response: Response<String, Action>) -> Self {
    answering(.select, response) { event in
      guard case .select(let selection) = event,
        case .string(let id) = selection.item
      else {
        return nil
      }
      return id
    }
  }

  /// This table sending what `action` makes of the id of the row the user double-clicks
  /// (the `activate` event's `item`). The event's node is the table, so the handler is
  /// the table's. The later of two handlers for one event wins.
  public func onActivate(_ action: @escaping (String) -> Action) -> Self {
    onActivate(.send(action))
  }

  /// This table running `action` with the id of the row the user double-clicks, where
  /// the overload above sends an action made of it.
  @_disfavoredOverload
  public func onActivate(_ action: @escaping (String) -> Void) -> Self {
    onActivate(.run(action))
  }

  /// The body of both `onActivate`s.
  private func onActivate(_ response: Response<String, Action>) -> Self {
    answering(.activate, response) { event in
      guard case .activate(let activation) = event,
        case .string(let id) = activation.item
      else {
        return nil
      }
      return id
    }
  }

  /// This table sending what `action` makes of the ids of the picked rows when the picks
  /// change (the `change` event's `value`, a list, or an empty object after Clear).
  /// The later of two handlers for one event wins.
  public func onChange(_ action: @escaping ([String]) -> Action) -> Self {
    onChange(.send(action))
  }

  /// This table running `action` with the ids of the picked rows when the picks change,
  /// where the overload above sends an action made of them.
  @_disfavoredOverload
  public func onChange(_ action: @escaping ([String]) -> Void) -> Self {
    onChange(.run(action))
  }

  /// The body of both `onChange`s.
  private func onChange(_ response: Response<[String], Action>) -> Self {
    answering(.change, response) { event in
      guard case .change(let change) = event else {
        return nil
      }
      // The reference writes events in Lua, where an empty list and an empty table
      // are one `{}`; swift-tsp's table sends `[]` after Clear. An empty object is
      // taken so a terminal that encodes an empty Lua table as an object is read.
      if case .object(let fields) = change.value, fields.isEmpty {
        return []
      }
      guard case .array(let values) = change.value else {
        return nil
      }
      return values.compactMap { value in
        guard case .string(let id) = value else {
          return nil
        }
        return id
      }
    }
  }

  /// This table sending what `action` makes of the sort a click on the header of a
  /// `sortable` column asks for (the `sort` action's `value`, `{col, dir}`). The program
  /// sorts the rows and sends the sort back with ``sort(_:)``. A `sort` without a string
  /// `col` is declined, and any `dir` but `desc` reads as ascending.
  /// The later of two handlers for one event wins.
  public func onSort(_ action: @escaping (TableSort) -> Action) -> Self {
    onSort(.send(action))
  }

  /// This table running `action` with the sort a click on a sortable column's header
  /// asks for, where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onSort(_ action: @escaping (TableSort) -> Void) -> Self {
    onSort(.run(action))
  }

  /// The body of both `onSort`s.
  private func onSort(_ response: Response<TableSort, Action>) -> Self {
    answering(act: "sort", response) { payload in
      guard case .object(let fields) = payload.value,
        case .string(let column) = fields["col"]
      else {
        return nil
      }
      var direction = TableSortDirection.ascending
      if case .string("desc") = fields["dir"] {
        direction = .descending
      }
      return TableSort(column, direction)
    }
  }
}
