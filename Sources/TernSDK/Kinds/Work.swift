import TernWire

/// A phased todo list (`checklist`): in `full` mode every phase with its items, in `hud`
/// a pill with the open items in a popover, in `reminder` a "still open" disclosure. It
/// takes no children.
public struct Checklist<Action>: Element {
  /// This checklist, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A checklist of `phases` in `mode` (``ChecklistMode/full`` when nil).
  public init(mode: ChecklistMode? = nil, phases: [ChecklistPhase] = []) {
    anyElement = AnyElement(kind: "checklist")
    anyElement.set("mode", mode)
    anyElement.set("phases", phases.isEmpty ? nil : phases)
  }

  /// This checklist with `note` after the count of a `reminder` ("reminder 1/3")
  /// (`note`).
  public func note(_ note: some SpansConvertible) -> Self {
    setting("note", note.spans)
  }

  /// This checklist sending `action` when the user clicks the `hud` pill (the `activate`
  /// event, whose `item` is the literal `"hud"`). Phase folds and the reminder's
  /// disclosure are local and send nothing. The later of two handlers for one event wins.
  public func onActivate(_ action: Action) -> Self {
    modified { $0.handle(.event(.activate), .send(action)) }
  }

  /// This checklist running `action` when the user clicks the `hud` pill, where the
  /// overload above sends an action.
  @_disfavoredOverload
  public func onActivate(_ action: @escaping () -> Void) -> Self {
    modified { $0.handle(.event(.activate), .run(action)) }
  }
}

/// Prompts to ask next (`suggestions`): chips, numbered rows or small cards. It takes no
/// children.
public struct Suggestions<Action>: Element {
  /// These suggestions, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The suggestions `items` in order, in `variant` (``SuggestionsVariant/chips`` when
  /// nil).
  public init(_ items: [SuggestionsItem], variant: SuggestionsVariant? = nil) {
    anyElement = AnyElement(kind: "suggestions")
    anyElement.set("variant", variant)
    anyElement.set("items", items)
  }

  /// These suggestions sending what `action` makes of the id of the one the user clicks
  /// (the `activate` event's `item`: its `id`, else its text).
  /// The later of two handlers for one event wins.
  public func onActivate(_ action: @escaping (String) -> Action) -> Self {
    onActivate(.send(action))
  }

  /// These suggestions running `action` with the id of the one the user clicks, where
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
}

/// A command's output (`block`): the lens view or the raw output, a Native/Raw toggle and
/// Copy. Tern builds one around a lens view, so a program writes one only to draw such a
/// command itself. Its children are the `native` view, a `col`, and the `raw` output, an
/// `ansi`; it sends no event.
public struct Block<Action>: Element {
  /// This block, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A block of the command line `cmd` as typed (the lens label's tooltip), holding
  /// `content`. `line` is the recognized line the label derives from (`cmd` when nil),
  /// `cwd` the working directory, `lens` the lens id (`git.log`), `state` whether the
  /// command still runs, `exit` its exit status, `took` and `age` its duration in
  /// milliseconds.
  public init(
    _ cmd: String, line: String? = nil, cwd: String? = nil, lens: String? = nil,
    state: BlockState? = nil, exit: Int? = nil, took: Int? = nil, age: Int? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>]
  ) {
    anyElement = AnyElement(kind: "block", children: content())
    anyElement.set("cmd", cmd)
    anyElement.set("line", line)
    anyElement.set("cwd", cwd)
    anyElement.set("lens", lens)
    anyElement.set("state", state)
    anyElement.set("exit", exit)
    anyElement.set("took", took)
    anyElement.set("age", age)
  }
}
