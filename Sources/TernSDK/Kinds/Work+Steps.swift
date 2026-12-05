import TernWire

/// One worker as a row (`agent`): a status glyph, its name, badges, a one-line task and
/// stats, and a second line of what it runs now or its retry countdown. Its children are
/// its expanded content.
public struct Agent<Action>: Element {
  /// This agent, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The worker `name`, of type `agent` (the first badge), doing `task`, in `status`
  /// (``AgentStatus/pending`` when nil), with its expanded content `content`.
  public init(
    _ name: String, agent: String? = nil, task: (any SpansConvertible)? = nil,
    status: AgentStatus? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "agent", children: content())
    anyElement.set("name", name)
    anyElement.set("agent", agent)
    anyElement.set("task", task?.spans)
    anyElement.set("status", status)
  }

  /// This agent with more chips after its type (`badges`).
  public func badges(_ badges: [Chip]) -> Self {
    setting("badges", badges.isEmpty ? nil : badges)
  }

  /// This agent with a model chip showing the last segment of `model`, the full name as
  /// its tooltip, and with `thinking`, a span token, a dot in that token's color
  /// (`thinkingHigh`).
  public func model(_ model: String, thinking: SpanToken? = nil) -> Self {
    setting("model", model).setting("thinking", thinking)
  }

  /// This agent reporting `stats`.
  public func stats(_ stats: AgentStats) -> Self {
    setting("stats", stats)
  }

  /// This agent running `tool` now: its icon, name and intent on the second line, while it
  /// runs.
  public func tool(_ tool: AgentTool) -> Self {
    setting("tool", tool)
  }

  /// This agent counting down `retry` on its second line, which wins over its tool.
  public func retry(_ retry: AgentRetry) -> Self {
    setting("retry", retry)
  }

  /// This agent indented `depth` levels, capped at 6, in a tree of workers.
  public func depth(_ depth: Int) -> Self {
    setting("depth", depth)
  }

  /// This agent with a row that folds its children (`collapsible`).
  public func collapsible(_ collapsible: Bool = true) -> Self {
    setting("collapsible", collapsible)
  }

  /// This agent starting folded (`collapsed`).
  public func collapsed(_ collapsed: Bool = true) -> Self {
    setting("collapsed", collapsed)
  }

  /// This agent sending what `action` makes of whether the user folded it (`true`) or
  /// unfolded it (the `toggle` event's `collapsed`). A later handler replaces this.
  public func onToggle(_ action: @escaping (Bool) -> Action) -> Self {
    modified { $0.handleCollapsed(action) }
  }
}

/// One step of work (`tool`): a head drawn from its props and a body of its children. The
/// head reads left to right as a status bar, an icon, the title, the target, facts,
/// badges, a note, an exit chip, a timer and a chevron.
public struct Tool<Action>: Element {
  /// This tool, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A tool `name` (which picks its icon: `bash`, `read`, `edit`, …) titled `title` (the
  /// verb; none when nil), in `status` (``WorkStatus/pending`` when nil), acting on `target` drawn as
  /// `targetKind` (``ToolTargetKind/text`` when nil), with its output `content`.
  public init(
    _ name: String, title: (any SpansConvertible)? = nil, status: WorkStatus? = nil,
    target: (any SpansConvertible)? = nil, targetKind: ToolTargetKind? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "tool", children: content())
    anyElement.set("name", name)
    anyElement.set("title", title?.spans)
    anyElement.set("target", target?.spans)
    anyElement.set("targetKind", targetKind)
    anyElement.set("status", status)
  }

  /// This tool opening `href` on a ⌘-click, shown in the target's tooltip.
  public func href(_ href: String) -> Self {
    setting("href", href)
  }

  /// This tool with short facts after its target; `"+8 −1"` reads like a diff stat.
  public func meta(_ meta: [Spans]) -> Self {
    setting("meta", meta.isEmpty ? nil : meta)
  }

  /// This tool with `badges` in its head.
  public func badges(_ badges: [Chip]) -> Self {
    setting("badges", badges.isEmpty ? nil : badges)
  }

  /// This tool with a short state note before its timer (`note`): "timed out".
  public func note(_ note: some SpansConvertible) -> Self {
    setting("note", note.spans)
  }

  /// This tool with the exit code `exit`; a non-zero code shows an `exit N` chip.
  public func exit(_ exit: Int) -> Self {
    setting("exit", exit)
  }

  /// This tool `age` milliseconds into its run when sent: a live timer while it runs or
  /// waits, and a frozen fallback after.
  public func age(_ age: Int) -> Self {
    setting("age", age)
  }

  /// This tool's final duration in milliseconds once it settled.
  public func took(_ took: Int) -> Self {
    setting("took", took)
  }

  /// This tool with `intent` as its head's tooltip.
  public func intent(_ intent: String) -> Self {
    setting("intent", intent)
  }

  /// This tool drawn in `frame` (`frame`).
  public func framed(_ frame: ToolFrame) -> Self {
    setting("frame", frame)
  }

  /// This tool with a head that folds its body (`collapsible`).
  public func collapsible(_ collapsible: Bool = true) -> Self {
    setting("collapsible", collapsible)
  }

  /// This tool starting folded, when it is collapsible (`collapsed`).
  public func collapsed(_ collapsed: Bool = true) -> Self {
    setting("collapsed", collapsed)
  }

  /// This tool clamping its folded body as `preview` says.
  public func preview(_ preview: ToolPreview) -> Self {
    setting("preview", preview)
  }

  /// This tool with `command` as the raw command line its head's Copy command button
  /// copies, else a command target's.
  public func command(_ command: String) -> Self {
    setting("command", command)
  }

  /// This tool with hover buttons `tools`.
  public func tools(_ tools: [ToolButton]) -> Self {
    setting("tools", tools.isEmpty ? nil : tools)
  }

  /// This tool drawing its approval as `confirm` (``ToolConfirm/card`` when nil) while
  /// its status is ``WorkStatus/ask``.
  public func confirm(_ confirm: ToolConfirm) -> Self {
    setting("confirm", confirm)
  }

  /// This tool's approval panel.
  public func ask(_ ask: ToolAsk) -> Self {
    setting("ask", ask)
  }

  /// This tool showing how it was answered (`approved`), as a head chip.
  public func approved(_ approved: ToolApproval) -> Self {
    setting("approved", approved)
  }

  /// This tool sending what `action` makes of whether the user folded it (`true`) or
  /// unfolded it (the `toggle` event's `collapsed`). A later handler replaces this.
  public func onToggle(_ action: @escaping (Bool) -> Action) -> Self {
    modified { $0.handleCollapsed(action) }
  }

  /// This tool sending what `action` makes of the scope selected when the person pressed
  /// Allow (the `action` event of the act `allow`, whose `value` is the scope). A later
  /// handler of the act replaces this.
  public func onAllow(_ action: @escaping (String?) -> Action) -> Self {
    onApproval("allow", action)
  }

  /// This tool sending what `action` makes of the scope selected when the person pressed
  /// Deny (the act `deny`). A later handler of the act replaces this.
  public func onDeny(_ action: @escaping (String?) -> Action) -> Self {
    onApproval("deny", action)
  }

  /// This tool sending what `action` makes of the scope selected when the person pressed
  /// Always (the act `always`). A later handler of the act replaces this.
  public func onAlways(_ action: @escaping (String?) -> Action) -> Self {
    onApproval("always", action)
  }

  private func onApproval(_ act: Act, _ action: @escaping (String?) -> Action) -> Self {
    onAction(act) { event in
      if case .string(let scope)? = event.value {
        action(scope)
      } else {
        action(nil)
      }
    }
  }
}

/// One message of a conversation (`message`): in `auto`, `bubble` or `flat` look, with an
/// author, a time, reactions and hover actions. Its children are the body; its slot
/// `avatar` holds the avatar (an `avatar`, `icon` or `image`), so no child's key may be
/// `avatar`.
public struct Message<Action>: Element {
  /// This message, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A message in `variant` (``MessageVariant/auto`` when nil) on `side`
  /// (``MessageSide/start`` when nil) by `author` at `time`, whose body is `content` and
  /// whose avatar is `avatar`: nothing draws no avatar.
  public init(
    variant: MessageVariant? = nil, side: MessageSide? = nil, author: String? = nil,
    time: String? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>],
    @ElementBuilder<Action> avatar: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(
      kind: "message", children: content(), slots: ["avatar": avatar()])
    anyElement.set("variant", variant)
    anyElement.set("side", side)
    anyElement.set("author", author)
    anyElement.set("time", time)
  }

  /// This message by the same author as the one before: no header or avatar, 2px from it
  /// (`continued`).
  public func continued(_ continued: Bool = true) -> Self {
    setting("continued", continued)
  }

  /// This message with reaction chips `reactions`.
  public func reactions(_ reactions: [MessageReaction]) -> Self {
    setting("reactions", reactions.isEmpty ? nil : reactions)
  }

  /// This message with icon buttons `actions` shown when `reveal` says (on hover by
  /// default). A click runs the act, which an `onAction` of the act answers. The common
  /// `gestures(…)` writes the same `actions` prop, and the later call wins.
  public func actions(_ actions: [IconAct], reveal: MessageReveal? = nil) -> Self {
    setting("actions", actions.isEmpty ? nil : actions).setting("reveal", reveal)
  }

  /// This message with a quiet line under it (`status`): "Read 14:03".
  public func status(_ status: String) -> Self {
    setting("status", status)
  }

  /// This message still on its way: its status shimmers and an end-side bubble dims
  /// (`pending`).
  public func pending(_ pending: Bool = true) -> Self {
    setting("pending", pending)
  }

  /// This message sending what `action` makes of the reaction's `text` and whether the
  /// local user's reaction is now on, when the user flips a reaction chip (the `change`
  /// event's `value` and `on`). A later handler replaces this.
  public func onChange(_ action: @escaping (String, Bool) -> Action) -> Self {
    modified { element in
      element.handle(
        .event(.change),
        .derive { event in
          guard case .change(let change) = event, case .string(let text)? = change.value,
            let on = change.on
          else {
            return nil
          }
          return action(text, on)
        })
    }
  }
}

/// A stack trace (`stacktrace`): an error and its frames, innermost first, drawn as a
/// card, beside the selected frame's code, or as a mono well. It has no children.
public struct Stacktrace<Action>: Element {
  /// This stack trace, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A stack trace of `frames` under `error`, in `variant` (``StacktraceVariant/frames``
  /// when nil), with frame `selected` lit (the first app frame when nil; a change wins
  /// over the user's last pick) and `lang` highlighting the excerpts (by the first
  /// excerpt's file name when nil). No frames sends none.
  public init(
    variant: StacktraceVariant? = nil, error: StackError? = nil,
    frames: [StackFrame] = [],
    selected: Int? = nil, lang: String? = nil
  ) {
    anyElement = AnyElement(kind: "stacktrace")
    anyElement.set("variant", variant)
    anyElement.set("error", error)
    anyElement.set("frames", frames.isEmpty ? nil : frames)
    anyElement.set("selected", selected)
    anyElement.set("lang", lang)
  }

  /// This stack trace sending what `action` makes of the index of the frame the user
  /// clicks (the `select` event's `item`), which shows selected at once.
  public func onSelect(_ action: @escaping (Int) -> Action) -> Self {
    onFrame(.select, action)
  }

  /// This stack trace sending what `action` makes of the index of the frame the user
  /// double clicks (the `activate` event's `item`), as Tern opens its file at its line.
  public func onActivate(_ action: @escaping (Int) -> Action) -> Self {
    onFrame(.activate, action)
  }

  private func onFrame(_ event: EventName, _ action: @escaping (Int) -> Action) -> Self {
    modified { element in
      element.handle(
        .event(event),
        .derive { event in
          let item: JSONValue
          switch event {
          case .select(let found), .activate(let found): item = found.item
          default: return nil
          }
          guard case .integer(let index) = item else {
            return nil
          }
          return action(index)
        })
    }
  }
}

/// A trace of work (`trace`): an agent's steps, a chain of thought, a reasoning block with
/// its sources. Its children are the body, except a child keyed as one of its lines' ids,
/// which opens under that line.
public struct Trace<Action>: Element {
  /// This trace, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A trace in `variant` (``TraceVariant/rail`` when nil) whose head says `title` (a
  /// caption in `rail`), in state `status` (``WorkStatus/pending`` when nil), of `lines`
  /// (none are sent when empty), with `content` as the body.
  public init(
    variant: TraceVariant? = nil, title: (any SpansConvertible)? = nil,
    status: WorkStatus? = nil, lines: [TraceLine] = [],
    @ElementBuilder<Action> content: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "trace", children: content())
    anyElement.set("variant", variant)
    anyElement.set("title", title?.spans)
    anyElement.set("status", status)
    anyElement.set("lines", lines.isEmpty ? nil : lines)
  }

  /// This trace's `summary` head text: derived from `status` and the time when unset
  /// ("Worked for 12s").
  public func summary(_ summary: some SpansConvertible) -> Self {
    setting("summary", summary.spans)
  }

  /// This trace's head glyph when it is not running or failed (`lightbulb` on `card`).
  public func icon(_ icon: IconName) -> Self {
    setting("icon", icon)
  }

  /// This trace's milliseconds elapsed when sent: the head's live timer while it runs or
  /// waits.
  public func age(_ age: Int) -> Self {
    setting("age", age)
  }

  /// This trace's total milliseconds once settled (else `age`).
  public func took(_ took: Int) -> Self {
    setting("took", took)
  }

  /// This trace's head fold open or closed (`summary` and `card`; closed on `summary`,
  /// open otherwise unset), as written; a change wins over the user's choice.
  public func open(_ open: Bool = true) -> Self {
    setting("open", open)
  }

  /// This trace with a `Sources` row of `sources` at the foot, sent as given, an empty
  /// list too.
  public func sources(_ sources: [TraceSource]) -> Self {
    setting("sources", sources)
  }

  /// This trace sending what `action` makes of the id of the line the user flipped, nil
  /// for the head, and whether it is now open (the `toggle` event's `item` and `open`).
  public func onToggle(_ action: @escaping (String?, Bool) -> Action) -> Self {
    modified { element in
      element.handle(
        .event(.toggle),
        .derive { event in
          guard case .toggle(let toggle) = event, let open = toggle.open else {
            return nil
          }
          return action(toggle.item, open)
        })
    }
  }
}

/// A questionnaire (`questions`): questions with choices, answered one step at a time, as
/// cards (`steps`), as chips in the flow (`inline`) or as a list. Its children are only
/// the `input`s keyed `<question id>.other` of the questions that take free text.
public struct Questions<Action>: Element {
  /// This questionnaire, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A questionnaire of `items` in `variant` (``QuestionsVariant/steps`` when nil), at
  /// question `step` (from 0; the first when nil), with `answers` by question id (none
  /// sent when empty), a `hint` line for `inline` (`""` hides it; derived when nil) and a
  /// `submit` label for the last step (`"Submit"` when nil). The `content` holds the Other
  /// input fields.
  public init(
    variant: QuestionsVariant? = nil, items: [Question] = [], step: Int? = nil,
    answers: [String: QuestionAnswer] = [:], hint: String? = nil, submit: String? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "questions", children: content())
    anyElement.set("variant", variant)
    anyElement.set("items", items.isEmpty ? nil : items)
    anyElement.set("step", step)
    anyElement.set(
      "answers", answers.isEmpty ? nil : JSONValue.object(answers.mapValues(\.json)))
    anyElement.set("hint", hint)
    anyElement.set("submit", submit)
  }

  /// This questionnaire sending what `action` makes of the id of the question the user
  /// answered and its new answer (the `change` event's `item` and `value`), when a choice
  /// is picked or flipped.
  public func onChange(_ action: @escaping (String, QuestionAnswer) -> Action) -> Self {
    modified { element in
      element.handle(
        .event(.change),
        .derive { event in
          guard case .change(let change) = event, let item = change.item,
            let value = change.value, let answer = QuestionAnswer(json: value)
          else {
            return nil
          }
          return action(item, answer)
        })
    }
  }

  /// This questionnaire sending what `action` makes of the id of the question the user
  /// left, when Next is clicked.
  public func onNext(_ action: @escaping (String) -> Action) -> Self {
    onStep("next", action)
  }

  /// This questionnaire sending what `action` makes of the id of the question the user
  /// left, when Back is clicked.
  public func onBack(_ action: @escaping (String) -> Action) -> Self {
    onStep("back", action)
  }

  /// This questionnaire sending what `action` makes of the id of the question the user
  /// left, when Skip is clicked.
  public func onSkip(_ action: @escaping (String) -> Action) -> Self {
    onStep("skip", action)
  }

  /// This questionnaire sending what `action` makes of every answer, the user's over the
  /// `answers` prop, when Submit is clicked with every required question answered.
  public func onSubmit(_ action: @escaping ([String: QuestionAnswer]) -> Action) -> Self {
    modified { element in
      element.handle(
        .act(Act(rawValue: "submit")),
        .derive { event in
          guard case .action(let submit) = event, case .object(let fields)? = submit.value
          else {
            return nil
          }
          return action(fields.compactMapValues(QuestionAnswer.init(json:)))
        })
    }
  }

  /// This questionnaire sending what `action` makes of the id of the question the user
  /// clicked, a folded one of a `list` (the `select` event's `item`).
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

  private func onStep(_ act: String, _ action: @escaping (String) -> Action) -> Self {
    modified { element in
      element.handle(
        .act(Act(rawValue: act)),
        .derive { event in
          guard case .action(let step) = event, let item = step.item else {
            return nil
          }
          return action(item)
        })
    }
  }
}

/// A settings page (`prefs`) drawn from data: a nav of pages, a search field and a
/// document of sections of rows, each with a control. The program owns every setting: the
/// page sends each pointer action as an event, and the program answers with new props. A
/// child's `role` places it: `omp.prefs.preview.status` goes after the `status-line`
/// section, `omp.prefs.editor` (or any `picker`) into the editor card over the page, and
/// the rest after the sections.
public struct Prefs<Action>: Element {
  /// This settings page, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A settings page titled `title` ("Settings" when nil) of the nav `pages` (none sent
  /// when empty), showing `page` with a paragraph `lead` under its title and the document
  /// `sections` (none sent when empty). A non-empty `query` shows search results: send
  /// only the matching sections, each with its page, and `cursor` the UTF-16 caret of the
  /// search field. `focus` is the row or section id with the focus ring, and `editing`
  /// the row being edited with the keyboard.
  public init(
    title: String? = nil, pages: [PrefsPage] = [], page: String? = nil,
    lead: String? = nil, sections: [PrefsSection] = [], query: String? = nil,
    cursor: Int? = nil, focus: String? = nil, editing: PrefsEditing? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "prefs", children: content())
    anyElement.set("title", title)
    anyElement.set("pages", pages.isEmpty ? nil : pages)
    anyElement.set("page", page)
    anyElement.set("lead", lead)
    anyElement.set("sections", sections.isEmpty ? nil : sections)
    anyElement.set("query", query)
    anyElement.set("cursor", cursor)
    anyElement.set("focus", focus)
    anyElement.set("editing", editing)
  }

  /// This settings page sending what `action` makes of the id of the page the user opened
  /// from the nav or a search result heading, never a disabled one.
  public func onPage(_ action: @escaping (String) -> Action) -> Self {
    modified { element in
      element.handle(
        .act(Act(rawValue: "page")),
        .derive { event in
          guard case .action(let page) = event, case .string(let id)? = page.value else {
            return nil
          }
          return action(id)
        })
    }
  }

  /// This settings page sending what `action` makes of the row whose popup the user
  /// closed, nil for the Close button or the sheet's x (the `close` act).
  public func onClose(_ action: @escaping (String?) -> Action) -> Self {
    modified { element in
      element.handle(
        .act(Act(rawValue: "close")),
        .derive { event in
          guard case .action(let close) = event else {
            return nil
          }
          if case .string(let row)? = close.value {
            return action(row)
          }
          return action(nil)
        })
    }
  }

  /// This settings page sending what `action` makes of the row whose control the user
  /// changed and the new value, a Reset included (the `change` event's `item` and
  /// `value`).
  public func onChange(_ action: @escaping (String, PrefsValue) -> Action) -> Self {
    modified { element in
      element.handle(
        .event(.change),
        .derive { event in
          guard case .change(let change) = event, let row = change.item,
            let json = change.value,
            let value = PrefsValue(json: json)
          else {
            return nil
          }
          return action(row, value)
        })
    }
  }

  /// This settings page sending what `action` makes of the row whose popup button or text
  /// field the user clicked (the `activate` event's `item`).
  public func onActivate(_ action: @escaping (String) -> Action) -> Self {
    modified { element in
      element.handle(
        .event(.activate),
        .derive { event in
          guard case .activate(let activation) = event,
            case .string(let row) = activation.item
          else {
            return nil
          }
          return action(row)
        })
    }
  }

  /// This settings page sending what `action` makes of a click on a row off its control,
  /// or of the pointer on an option of an open menu (the `select` event's `item`, split
  /// at its first `=` into the row and the option).
  public func onSelect(_ action: @escaping (PrefsSelection) -> Action) -> Self {
    modified { element in
      element.handle(
        .event(.select),
        .derive { event in
          guard case .select(let selection) = event,
            case .string(let item) = selection.item
          else {
            return nil
          }
          guard let split = item.firstIndex(of: "=") else {
            return action(.row(item))
          }
          return action(
            .option(
              row: String(item[..<split]),
              value: String(item[item.index(after: split)...])))
        })
    }
  }
}
