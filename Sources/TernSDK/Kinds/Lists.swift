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
