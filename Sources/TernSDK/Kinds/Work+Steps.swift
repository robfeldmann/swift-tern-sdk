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
  /// verb), in `status` (``WorkStatus/pending`` when nil), acting on `target` drawn as
  /// `targetKind` (``ToolTargetKind/text`` when nil), with its output `content`.
  public init(
    _ name: String, title: some SpansConvertible, status: WorkStatus? = nil,
    target: (any SpansConvertible)? = nil, targetKind: ToolTargetKind? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "tool", children: content())
    anyElement.set("name", name)
    anyElement.set("title", title.spans)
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
