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

  /// This agent running `tool` now: its icon, name and intent on the second line, while
  /// it runs.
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
  /// unfolded it (the `toggle` event's `collapsed`).
  /// The later of two handlers for one event wins.
  public func onToggle(_ action: @escaping (Bool) -> Action) -> Self {
    answeringCollapsed(.send(action))
  }

  /// This agent running `action` with whether the user folded it, where the overload
  /// above sends an action made of it.
  @_disfavoredOverload
  public func onToggle(_ action: @escaping (Bool) -> Void) -> Self {
    answeringCollapsed(.run(action))
  }
}

/// One step of work (`tool`): a head drawn from its props and a body of its children. The
/// head reads left to right as a status bar, an icon, the title, the target, facts,
/// badges, a note, an exit chip, a timer and a chevron.
public struct Tool<Action>: Element {
  /// This tool, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A tool `name` (which picks its icon: `bash`, `read`, `edit`, …) titled `title` (the
  /// verb; none when nil), in `status` (``WorkStatus/pending`` when nil), acting on
  /// `target` drawn as `targetKind` (``ToolTargetKind/text`` when nil), with its output
  /// `content`.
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

  /// This tool with short facts after its target, each a string or spans; `"+8 −1"`
  /// reads like a diff stat.
  public func meta(_ meta: [any SpansConvertible]) -> Self {
    setting("meta", meta.isEmpty ? nil : meta.map(\.spans))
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
  /// unfolded it (the `toggle` event's `collapsed`).
  /// The later of two handlers for one event wins.
  public func onToggle(_ action: @escaping (Bool) -> Action) -> Self {
    answeringCollapsed(.send(action))
  }

  /// This tool running `action` with whether the user folded it, where the overload
  /// above sends an action made of it.
  @_disfavoredOverload
  public func onToggle(_ action: @escaping (Bool) -> Void) -> Self {
    answeringCollapsed(.run(action))
  }

  /// This tool sending what `action` makes of the scope selected when the person pressed
  /// Allow (the `action` event of the act `allow`, whose `value` is the scope).
  /// The later of two handlers for one event wins.
  public func onAllow(_ action: @escaping (String?) -> Action) -> Self {
    onApproval("allow", .send(action))
  }

  /// This tool running `action` with the scope selected when the person pressed Allow,
  /// where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onAllow(_ action: @escaping (String?) -> Void) -> Self {
    onApproval("allow", .run(action))
  }

  /// This tool sending what `action` makes of the scope selected when the person pressed
  /// Deny (the act `deny`). The later of two handlers for one event wins.
  public func onDeny(_ action: @escaping (String?) -> Action) -> Self {
    onApproval("deny", .send(action))
  }

  /// This tool running `action` with the scope selected when the person pressed Deny,
  /// where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onDeny(_ action: @escaping (String?) -> Void) -> Self {
    onApproval("deny", .run(action))
  }

  /// This tool sending what `action` makes of the scope selected when the person pressed
  /// Always (the act `always`). The later of two handlers for one event wins.
  public func onAlways(_ action: @escaping (String?) -> Action) -> Self {
    onApproval("always", .send(action))
  }

  /// This tool running `action` with the scope selected when the person pressed Always,
  /// where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onAlways(_ action: @escaping (String?) -> Void) -> Self {
    onApproval("always", .run(action))
  }

  private func onApproval(_ act: Act, _ response: Response<String?, Action>) -> Self {
    answering(act: act, response) { event in
      guard case .string(let scope)? = event.value else {
        return .some(nil)
      }
      return scope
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
  /// default). A click runs the act, which an `onAction` of the act answers. On a message
  /// `actions` is this list, so a message takes no `gestures(…)`: given before, they are
  /// replaced; given after, they leave the list as it is.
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
  /// event's `value` and `on`). The later of two handlers for one event wins.
  public func onChange(_ action: @escaping (String, Bool) -> Action) -> Self {
    onChange(.send { action($0.text, $0.on) })
  }

  /// This message running `action` with the reaction's `text` and whether the local
  /// user's reaction is now on, where the overload above sends an action made of them.
  @_disfavoredOverload
  public func onChange(_ action: @escaping (String, Bool) -> Void) -> Self {
    onChange(.run { action($0.text, $0.on) })
  }

  /// The body of both `onChange`s.
  private func onChange(_ response: Response<(text: String, on: Bool), Action>) -> Self {
    answering(.change, response) { event in
      guard case .change(let change) = event, case .string(let text)? = change.value,
        let on = change.on
      else {
        return nil
      }
      return (text, on)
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
  /// over the user's last pick) and `language` highlighting the excerpts (`lang`; by the
  /// first excerpt's file name when nil). No frames sends none.
  public init(
    variant: StacktraceVariant? = nil, error: StackError? = nil,
    frames: [StackFrame] = [],
    selected: Int? = nil, language: String? = nil
  ) {
    anyElement = AnyElement(kind: "stacktrace")
    anyElement.set("variant", variant)
    anyElement.set("error", error)
    anyElement.set("frames", frames.isEmpty ? nil : frames)
    anyElement.set("selected", selected)
    anyElement.set("lang", language)
  }

  /// This stack trace sending what `action` makes of the index of the frame the user
  /// clicks (the `select` event's `item`), which shows selected at once.
  /// The later of two handlers for one event wins.
  public func onSelect(_ action: @escaping (Int) -> Action) -> Self {
    onFrame(.select, .send(action))
  }

  /// This stack trace running `action` with the index of the frame the user clicks,
  /// where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onSelect(_ action: @escaping (Int) -> Void) -> Self {
    onFrame(.select, .run(action))
  }

  /// This stack trace sending what `action` makes of the index of the frame the user
  /// double clicks (the `activate` event's `item`), as Tern opens its file at its line.
  /// The later of two handlers for one event wins.
  public func onActivate(_ action: @escaping (Int) -> Action) -> Self {
    onFrame(.activate, .send(action))
  }

  /// This stack trace running `action` with the index of the frame the user double
  /// clicks, where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onActivate(_ action: @escaping (Int) -> Void) -> Self {
    onFrame(.activate, .run(action))
  }

  private func onFrame(_ event: EventName, _ response: Response<Int, Action>) -> Self {
    answering(event, response) { event in
      let item: JSONValue
      switch event {
      case .select(let found), .activate(let found): item = found.item
      default: return nil
      }
      guard case .integer(let index) = item else {
        return nil
      }
      return index
    }
  }
}

/// A trace of work (`trace`): an agent's steps, a chain of thought, a reasoning block
/// with its sources. Its children are the body, except a child keyed as one of its lines'
/// ids, which opens under that line.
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
  /// The later of two handlers for one event wins.
  public func onToggle(_ action: @escaping (String?, Bool) -> Action) -> Self {
    onToggle(.send { action($0.item, $0.open) })
  }

  /// This trace running `action` with the id of the line the user flipped, nil for the
  /// head, and whether it is now open, where the overload above sends an action made of
  /// them.
  @_disfavoredOverload
  public func onToggle(_ action: @escaping (String?, Bool) -> Void) -> Self {
    onToggle(.run { action($0.item, $0.open) })
  }

  /// The body of both `onToggle`s.
  private func onToggle(_ response: Response<(item: String?, open: Bool), Action>) -> Self
  {
    answering(.toggle, response) { event in
      guard case .toggle(let toggle) = event, let open = toggle.open else {
        return nil
      }
      return (toggle.item, open)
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
  /// `submit` label for the last step (`"Submit"` when nil). The `content` holds the
  /// Other input fields.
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
  /// is picked or flipped. The later of two handlers for one event wins.
  public func onChange(_ action: @escaping (String, QuestionAnswer) -> Action) -> Self {
    onChange(.send { action($0.item, $0.answer) })
  }

  /// This questionnaire running `action` with the id of the question the user answered
  /// and its new answer, where the overload above sends an action made of them.
  @_disfavoredOverload
  public func onChange(_ action: @escaping (String, QuestionAnswer) -> Void) -> Self {
    onChange(.run { action($0.item, $0.answer) })
  }

  /// The body of both `onChange`s.
  private func onChange(
    _ response: Response<(item: String, answer: QuestionAnswer), Action>
  )
    -> Self
  {
    answering(.change, response) { event in
      guard case .change(let change) = event, let item = change.item,
        let value = change.value, let answer = QuestionAnswer(json: value)
      else {
        return nil
      }
      return (item, answer)
    }
  }

  /// This questionnaire sending what `action` makes of the id of the question the user
  /// left, when Next is clicked. The later of two handlers for one event wins.
  public func onNext(_ action: @escaping (String) -> Action) -> Self {
    onStep("next", .send(action))
  }

  /// This questionnaire running `action` with the id of the question the user left, when
  /// Next is clicked, where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onNext(_ action: @escaping (String) -> Void) -> Self {
    onStep("next", .run(action))
  }

  /// This questionnaire sending what `action` makes of the id of the question the user
  /// left, when Back is clicked. The later of two handlers for one event wins.
  public func onBack(_ action: @escaping (String) -> Action) -> Self {
    onStep("back", .send(action))
  }

  /// This questionnaire running `action` with the id of the question the user left, when
  /// Back is clicked, where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onBack(_ action: @escaping (String) -> Void) -> Self {
    onStep("back", .run(action))
  }

  /// This questionnaire sending what `action` makes of the id of the question the user
  /// left, when Skip is clicked. The later of two handlers for one event wins.
  public func onSkip(_ action: @escaping (String) -> Action) -> Self {
    onStep("skip", .send(action))
  }

  /// This questionnaire running `action` with the id of the question the user left, when
  /// Skip is clicked, where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onSkip(_ action: @escaping (String) -> Void) -> Self {
    onStep("skip", .run(action))
  }

  /// This questionnaire sending what `action` makes of every answer, the user's over the
  /// `answers` prop, when Submit is clicked with every required question answered.
  /// The later of two handlers for one event wins.
  public func onSubmit(_ action: @escaping ([String: QuestionAnswer]) -> Action) -> Self {
    onSubmit(.send(action))
  }

  /// This questionnaire running `action` with every answer when Submit is clicked, where
  /// the overload above sends an action made of them.
  @_disfavoredOverload
  public func onSubmit(_ action: @escaping ([String: QuestionAnswer]) -> Void) -> Self {
    onSubmit(.run(action))
  }

  /// The body of both `onSubmit`s.
  private func onSubmit(_ response: Response<[String: QuestionAnswer], Action>) -> Self {
    answering(act: Act(rawValue: "submit"), response) { submit in
      guard case .object(let fields)? = submit.value
      else {
        return nil
      }
      return fields.compactMapValues(QuestionAnswer.init(json:))
    }
  }

  /// This questionnaire sending what `action` makes of the id of the question the user
  /// clicked, a folded one of a `list` (the `select` event's `item`).
  /// The later of two handlers for one event wins.
  public func onSelect(_ action: @escaping (String) -> Action) -> Self {
    onSelect(.send(action))
  }

  /// This questionnaire running `action` with the id of the question the user clicked,
  /// where the overload above sends an action made of it.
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

  private func onStep(_ act: String, _ response: Response<String, Action>) -> Self {
    answering(act: Act(rawValue: act), response) { step in
      step.item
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
  /// The later of two handlers for one event wins.
  public func onPage(_ action: @escaping (String) -> Action) -> Self {
    onPage(.send(action))
  }

  /// This settings page running `action` with the id of the page the user opened, where
  /// the overload above sends an action made of it.
  @_disfavoredOverload
  public func onPage(_ action: @escaping (String) -> Void) -> Self {
    onPage(.run(action))
  }

  /// The body of both `onPage`s.
  private func onPage(_ response: Response<String, Action>) -> Self {
    answering(act: Act(rawValue: "page"), response) { page in
      guard case .string(let id)? = page.value else {
        return nil
      }
      return id
    }
  }

  /// This settings page sending what `action` makes of the row whose popup the user
  /// closed, nil for the Close button or the sheet's x (the `close` act).
  /// The later of two handlers for one event wins.
  public func onClose(_ action: @escaping (String?) -> Action) -> Self {
    onClose(.send(action))
  }

  /// This settings page running `action` with the row whose popup the user closed, nil
  /// for the Close button or the sheet's x, where the overload above sends an action
  /// made of it.
  @_disfavoredOverload
  public func onClose(_ action: @escaping (String?) -> Void) -> Self {
    onClose(.run(action))
  }

  /// The body of both `onClose`s.
  private func onClose(_ response: Response<String?, Action>) -> Self {
    answering(act: Act(rawValue: "close"), response) { close in
      guard case .string(let row)? = close.value else {
        return .some(nil)
      }
      return row
    }
  }

  /// This settings page sending what `action` makes of the row whose control the user
  /// changed and the new value, a Reset included (the `change` event's `item` and
  /// `value`). The later of two handlers for one event wins.
  public func onChange(_ action: @escaping (String, PrefsValue) -> Action) -> Self {
    onChange(.send { action($0.row, $0.value) })
  }

  /// This settings page running `action` with the row whose control the user changed
  /// and the new value, where the overload above sends an action made of them.
  @_disfavoredOverload
  public func onChange(_ action: @escaping (String, PrefsValue) -> Void) -> Self {
    onChange(.run { action($0.row, $0.value) })
  }

  /// The body of both `onChange`s.
  private func onChange(_ response: Response<(row: String, value: PrefsValue), Action>)
    -> Self
  {
    answering(.change, response) { event in
      guard case .change(let change) = event, let row = change.item,
        let json = change.value,
        let value = PrefsValue(json: json)
      else {
        return nil
      }
      return (row, value)
    }
  }

  /// This settings page sending what `action` makes of the row whose popup button or text
  /// field the user clicked (the `activate` event's `item`).
  /// The later of two handlers for one event wins.
  public func onActivate(_ action: @escaping (String) -> Action) -> Self {
    onActivate(.send(action))
  }

  /// This settings page running `action` with the row whose popup button or text field
  /// the user clicked, where the overload above sends an action made of it.
  @_disfavoredOverload
  public func onActivate(_ action: @escaping (String) -> Void) -> Self {
    onActivate(.run(action))
  }

  /// The body of both `onActivate`s.
  private func onActivate(_ response: Response<String, Action>) -> Self {
    answering(.activate, response) { event in
      guard case .activate(let activation) = event,
        case .string(let row) = activation.item
      else {
        return nil
      }
      return row
    }
  }

  /// This settings page sending what `action` makes of a click on a row off its control,
  /// or of the pointer on an option of an open menu (the `select` event's `item`, split
  /// at its first `=` into the row and the option).
  /// The later of two handlers for one event wins.
  public func onSelect(_ action: @escaping (PrefsSelection) -> Action) -> Self {
    onSelect(.send(action))
  }

  /// This settings page running `action` with a click on a row off its control, or the
  /// pointer on an option of an open menu, where the overload above sends an action
  /// made of it.
  @_disfavoredOverload
  public func onSelect(_ action: @escaping (PrefsSelection) -> Void) -> Self {
    onSelect(.run(action))
  }

  /// The body of both `onSelect`s.
  private func onSelect(_ response: Response<PrefsSelection, Action>) -> Self {
    answering(.select, response) { event in
      guard case .select(let selection) = event,
        case .string(let item) = selection.item
      else {
        return nil
      }
      guard let split = item.firstIndex(of: "=") else {
        return .row(item)
      }
      return .option(
        row: String(item[..<split]),
        value: String(item[item.index(after: split)...]))
    }
  }
}
