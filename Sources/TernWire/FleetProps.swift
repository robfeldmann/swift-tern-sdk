// An optional Boolean prop is absent, `true` or `false` on the wire, and absent means the
// program says nothing about it.
// swiftlint:disable discouraged_optional_boolean

/// The state of a fleet item (a tray card, a tape lane, a receipt, a mention). omp's
/// `tsp.ts` (19.4.1) orders them by urgency: `failed`, `queued`, `running`, `done`,
/// `stopped`.
public enum TrayStatus: String, CaseIterable, Sendable {
  /// Ended well (✓).
  case done
  /// Ended in failure (▲).
  case failed
  /// Waiting to start (○).
  case queued
  /// At work (●).
  case running
  /// Killed, cancelled or aborted (■).
  case stopped
}

/// What a fleet item is (`kind` of a tape lane): a subagent or a background job.
public enum FleetKind: String, Sendable {
  /// A subagent.
  case agent
  /// A background job.
  case job
}

/// How a tape span went (`state`), or `run` while it is in flight.
public enum TapeState: String, Sendable {
  /// Went wrong.
  case err
  /// Went well.
  case ok
  /// In flight: open, with no `t1`.
  case run
}

/// The most consequential work a shell call did through its filesystem (`access` of a
/// `tool`): absent when it touched nothing or the run was not observed.
public enum ToolAccess: String, CaseIterable, Sendable {
  /// Ran a program outside the shell.
  case execute
  /// Read files or listed directories.
  case read
  /// Created, changed or removed entries.
  case write
}

/// What a fleet item is, as an `agent://<id>` or `job://<id>` address names it.
public struct FleetItem: Equatable, Hashable, Sendable {
  /// A subagent or a background job.
  public var kind: FleetKind
  /// The item's id (`UxDialogs`, `bg_4`).
  public var id: String

  /// The address `agent://<id>` or `job://<id>`.
  public var href: String {
    "\(kind.rawValue)://\(id)"
  }

  /// The item `href` addresses, or nil for a link that is not `agent://<id>` or
  /// `job://<id>`, or has no id.
  public init?(href: String) {
    for kind in [FleetKind.agent, .job] {
      let prefix = "\(kind.rawValue)://"
      if href.hasPrefix(prefix), href.count > prefix.count {
        self.init(kind: kind, id: String(href.dropFirst(prefix.count)))
        return
      }
    }
    return nil
  }

  /// The item `id` of `kind`.
  public init(kind: FleetKind, id: String) {
    self.kind = kind
    self.id = id
  }
}

/// A literal run an `md` node's `marks` draw as a span wherever it occurs in its prose: a
/// string, or a span with its style tokens and link.
///
/// A mark whose link is a fleet item's address (``fleetItem``) and that carries a
/// ``status`` is a fleet mark: drawn as the state's glyph and color, and a click on it
/// sends `fleet.thread=<id>` on the `md` node. A field of another type than omp's
/// `tsp.ts` (19.4.1) gives it stays in ``otherFields`` and reads as absent. A mark with
/// nothing but its text is written as a string, whichever form it arrived in.
public struct TextMark: JSONRepresentable {
  /// The literal text the mark stands for (`t`).
  public var text: String
  /// The span's style tokens, space-separated (`s`).
  public var style: String?
  /// The link a click opens (`href`).
  public var href: String?
  /// The state of the item a fleet mark names (`status`).
  public var status: TrayStatus?
  /// The span's fields other than the ones above (`fx`, …), kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The item `href` addresses when it is a fleet item's address.
  public var fleetItem: FleetItem? {
    href.flatMap(FleetItem.init(href:))
  }

  /// The mark as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    if style == nil, href == nil, status == nil, otherFields.isEmpty {
      return .string(text)
    }
    writer.set("t", text)
    writer.set("s", style)
    writer.set("href", href)
    writer.set("status", status?.rawValue)
    return writer.json
  }

  /// A mark of `text`.
  public init(
    _ text: String, style: String? = nil, href: String? = nil, status: TrayStatus? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.text = text
    self.style = style
    self.href = href
    self.status = status
    self.otherFields = otherFields
  }

  /// Reads a mark: a string, or a span with a `t` string. Anything else is an error.
  public init(json: JSONValue) throws(WireError) {
    if case .string(let text) = json {
      self.text = text
      otherFields = [:]
      return
    }
    var reader = try FieldReader(json, field: "mark")
    text = try reader.string("t")
    style = reader.tolerant("s", JSONValue.readString)
    href = reader.tolerant("href", JSONValue.readString)
    status = reader.tolerant("status") { value in
      JSONValue.readString(value).flatMap(TrayStatus.init(rawValue:))
    }
    otherFields = reader.others
  }
}

/// What a node's `actions.swipe` does with the node thrown to a side: a pointer drags the
/// node, and released past the threshold toward a side with an action, it flies off and
/// the action runs, as an `action` event from the node. Sides without an action do not
/// throw.
public struct Swipe: JSONRepresentable {
  /// The action of a throw to the left.
  public var left: String?
  /// The action of a throw to the right.
  public var right: String?
  /// The action of a throw upward.
  public var up: String?
  /// The action of a throw downward.
  public var down: String?
  /// The fields other than the four sides, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The swipe as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("left", left)
    writer.set("right", right)
    writer.set("up", up)
    writer.set("down", down)
    return writer.json
  }

  /// A swipe with the actions of its sides.
  public init(
    left: String? = nil, right: String? = nil, up: String? = nil, down: String? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.left = left
    self.right = right
    self.up = up
    self.down = down
    self.otherFields = otherFields
  }

  /// Reads a `swipe` object; a side that is not an action name is left out.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "swipe")
    left = reader.tolerant("left", JSONValue.readString)
    right = reader.tolerant("right", JSONValue.readString)
    up = reader.tolerant("up", JSONValue.readString)
    down = reader.tolerant("down", JSONValue.readString)
    otherFields = reader.others
  }
}

/// What a tape span acted on: a door the tape's inspector opens.
public struct FleetTarget: JSONRepresentable {
  /// What a target is.
  public enum Kind: String, Sendable {
    /// A subagent's thread.
    case agent
    /// A file at the pane's working folder.
    case file
    /// A background job's thread.
    case job
    /// A URL.
    case url
  }

  /// What the target is (`kind`).
  public var kind: Kind
  /// The file, id or URL (`value`).
  public var value: String
  /// A file's line, 1-based (`line`).
  public var line: Int?
  /// The fields other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The target as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("kind", kind.rawValue)
    writer.set("value", value)
    writer.set("line", line)
    return writer.json
  }

  /// A target of `kind`.
  public init(
    kind: Kind, value: String, line: Int? = nil, otherFields: [String: JSONValue] = [:]
  ) {
    self.kind = kind
    self.value = value
    self.line = line
    self.otherFields = otherFields
  }

  /// Reads a target; one without a known `kind` or a `value` string is an error.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "target")
    guard let kind = Kind(rawValue: try reader.string("kind")) else {
      throw WireError.malformed(field: "kind", expected: "file, agent, job or url")
    }
    self.kind = kind
    value = try reader.string("value")
    line = reader.tolerant("line", JSONValue.readInteger)
    otherFields = reader.others
  }
}

// MARK: - The props of the roles that carry them

// Each role's props are read from the node whose `role` is that role (the node is a `col`
// or a `row`), and a prop of another type than omp's `tsp.ts` (19.4.1) gives it, or a
// state it does not name, reads as absent and stays in `otherFields` as it arrived.

/// The props of the tray (`omp.tray`).
public struct TrayProps: JSONRepresentable {
  /// An `agents.open` action on the tray opens the agent hub (`hub`), as the HUD pill's
  /// agents segment does. A host that shows no tray opens the hub so; without it, it
  /// lists the tray's agents itself.
  public var hub: Bool?
  /// The props other than `hub`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The props as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("hub", hub)
    return writer.json
  }

  /// The props of a tray.
  public init(hub: Bool? = nil, otherFields: [String: JSONValue] = [:]) {
    self.hub = hub
    self.otherFields = otherFields
  }

  /// Reads the tray's props.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "p")
    hub = reader.tolerant("hub", JSONValue.readBool)
    otherFields = reader.others
  }
}

/// The props of the tape (`omp.tape`): the time axis of the fleet, a lane for each item.
public struct TapeProps: JSONRepresentable {
  /// Epoch ms the time axis starts at (`start`): the first item's start.
  public var start: Double?
  /// Epoch ms of the live edge (`now`), when the node was built.
  public var now: Double?
  /// Whether the cursor follows the live edge (`follow`).
  public var follow: Bool?
  /// The props other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The props as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("start", start)
    writer.set("now", now)
    writer.set("follow", follow)
    return writer.json
  }

  /// The props of a tape.
  public init(
    start: Double? = nil, now: Double? = nil, follow: Bool? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.start = start
    self.now = now
    self.follow = follow
    self.otherFields = otherFields
  }

  /// Reads the tape's props.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "p")
    start = reader.tolerant("start", JSONValue.readNumber)
    now = reader.tolerant("now", JSONValue.readNumber)
    follow = reader.tolerant("follow", JSONValue.readBool)
    otherFields = reader.others
  }
}

/// The props of a tape's lane (`omp.tape.lane`): one fleet item, its spans the children.
public struct TapeLaneProps: JSONRepresentable {
  /// The item's id (`ref`).
  public var ref: String?
  /// The item's name (`name`).
  public var name: String?
  /// What the lane stands for (`kind`).
  public var kind: FleetKind?
  /// The item's state (`status`).
  public var status: TrayStatus?
  /// A dim line after the name (`meta`): `6m 08s · $0.34`, `bg_4 · bash`.
  public var meta: String?
  /// The props other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The props as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("ref", ref)
    writer.set("name", name)
    writer.set("kind", kind?.rawValue)
    writer.set("status", status?.rawValue)
    writer.set("meta", meta)
    return writer.json
  }

  /// The props of a lane.
  public init(
    ref: String? = nil, name: String? = nil, kind: FleetKind? = nil,
    status: TrayStatus? = nil, meta: String? = nil, otherFields: [String: JSONValue] = [:]
  ) {
    self.ref = ref
    self.name = name
    self.kind = kind
    self.status = status
    self.meta = meta
    self.otherFields = otherFields
  }

  /// Reads a lane's props.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "p")
    ref = reader.tolerant("ref", JSONValue.readString)
    name = reader.tolerant("name", JSONValue.readString)
    kind = reader.tolerant("kind") { value in
      JSONValue.readString(value).flatMap(FleetKind.init(rawValue:))
    }
    status = reader.tolerant("status") { value in
      JSONValue.readString(value).flatMap(TrayStatus.init(rawValue:))
    }
    meta = reader.tolerant("meta", JSONValue.readString)
    otherFields = reader.others
  }
}

/// The props of a lane's span (`omp.tape.span`): one thing the item did.
public struct TapeSpanProps: JSONRepresentable {
  /// Epoch ms it began (`t0`).
  public var start: Double?
  /// Epoch ms it ended (`t1`); absent while it is open.
  public var end: Double?
  /// How it went (`state`), or `run` while it is in flight.
  public var state: TapeState?
  /// What happened, as a short sentence (`label`): "Edit dialog.css".
  public var label: String?
  /// What it acted on (`target`).
  public var target: FleetTarget?
  /// The tool the call ran (`tool`): `read`, `bash`; absent on a result or a job's life.
  public var tool: String?
  /// The props other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The props as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("t0", start)
    writer.set("t1", end)
    writer.set("state", state?.rawValue)
    writer.set("label", label)
    writer.set("target", target)
    writer.set("tool", tool)
    return writer.json
  }

  /// The props of a span.
  public init(
    start: Double? = nil, end: Double? = nil, state: TapeState? = nil,
    label: String? = nil, target: FleetTarget? = nil, tool: String? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.start = start
    self.end = end
    self.state = state
    self.label = label
    self.target = target
    self.tool = tool
    self.otherFields = otherFields
  }

  /// Reads a span's props; a `target` that is not one reads as absent.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "p")
    start = reader.tolerant("t0", JSONValue.readNumber)
    end = reader.tolerant("t1", JSONValue.readNumber)
    state = reader.tolerant("state") { value in
      JSONValue.readString(value).flatMap(TapeState.init(rawValue:))
    }
    label = reader.tolerant("label", JSONValue.readString)
    target = reader.tolerant("target") { try? FleetTarget(json: $0) }
    tool = reader.tolerant("tool", JSONValue.readString)
    otherFields = reader.others
  }
}

/// The props of the composer's addressee (`omp.composer.to`): where a draft that starts
/// with an agent's mention goes. Its children are text of the roles `omp.composer.to.name`
/// and `omp.composer.to.doing`, and a clear button sending `composer.to.clear`.
public struct ComposerToProps: JSONRepresentable {
  /// The addressed agent's id (`ref`).
  public var ref: String?
  /// The addressed agent's state (`status`).
  public var status: TrayStatus?
  /// The props other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The props as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("ref", ref)
    writer.set("status", status?.rawValue)
    return writer.json
  }

  /// The props of an addressee.
  public init(
    ref: String? = nil, status: TrayStatus? = nil, otherFields: [String: JSONValue] = [:]
  ) {
    self.ref = ref
    self.status = status
    self.otherFields = otherFields
  }

  /// Reads an addressee's props.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "p")
    ref = reader.tolerant("ref", JSONValue.readString)
    status = reader.tolerant("status") { value in
      JSONValue.readString(value).flatMap(TrayStatus.init(rawValue:))
    }
    otherFields = reader.others
  }
}

/// The props of a draft sent to an addressed agent (`omp.fleet.sent`): "You → UxDialogs:
/// …".
public struct FleetSentProps: JSONRepresentable {
  /// The addressed agent's id (`ref`).
  public var ref: String?
  /// The props other than `ref`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The props as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("ref", ref)
    return writer.json
  }

  /// The props of a sent row.
  public init(ref: String? = nil, otherFields: [String: JSONValue] = [:]) {
    self.ref = ref
    self.otherFields = otherFields
  }

  /// Reads a sent row's props.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "p")
    ref = reader.tolerant("ref", JSONValue.readString)
    otherFields = reader.others
  }
}

/// How an `agent` node is unfolded in a thread: the two props 19.4 adds to its card.
public struct AgentThreadProps: JSONRepresentable {
  /// Whether the agent is unfolded inline as a thread (`open`): its children are
  /// `omp.agent.tail`, `omp.agent.out` and `omp.agent.acts`.
  public var open: Bool?
  /// A counter bumped to ask the host to scroll the row into view and focus it
  /// (`reveal`), acted on at a change and never on first sight.
  public var reveal: Int?
  /// The props other than the two above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The props as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("open", open)
    writer.set("reveal", reveal)
    return writer.json
  }

  /// The thread props of an agent.
  public init(
    open: Bool? = nil, reveal: Int? = nil, otherFields: [String: JSONValue] = [:]
  ) {
    self.open = open
    self.reveal = reveal
    self.otherFields = otherFields
  }

  /// Reads an agent's thread props.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "p")
    open = reader.tolerant("open", JSONValue.readBool)
    reveal = reader.tolerant("reveal", JSONValue.readInteger)
    otherFields = reader.others
  }
}

extension Node {
  /// When the block began (`at`), in the program's own ms clock, the same live and
  /// rebuilt from history: on an `omp.assistant`, a tool and a read group's
  /// `omp.tool.read`. Nil when the prop is absent or not a number.
  public var at: Double? {
    props["at"].flatMap(JSONValue.readNumber)
  }

  /// Whether the reply stopped short (`interrupted`), on an `omp.assistant`: it was
  /// aborted. The host's work fold takes it as no answer and leaves the work before it
  /// open. Nil when the prop is absent or not a Boolean.
  public var interrupted: Bool? {
    props["interrupted"].flatMap(JSONValue.readBool)
  }

  /// The filesystem work a `tool` did (`access`), or nil when it touched nothing, was
  /// not observed, or names a work omp's `tsp.ts` (19.4.1) does not.
  public var toolAccess: ToolAccess? {
    string(prop: "access").flatMap(ToolAccess.init(rawValue:))
  }

  /// The pointer throw's actions (`actions.swipe`), or nil when the node has none.
  public var swipe: Swipe? {
    guard case .object(let actions)? = props["actions"], let value = actions["swipe"]
    else {
      return nil
    }
    return try? Swipe(json: value)
  }

  /// The marks of an `md` node (`marks`), in order: a string or span of the list that
  /// holds a `t` string each, and none for a node of another kind.
  public var markdownMarks: [TextMark] {
    guard kind == .md, case .array(let marks)? = props["marks"] else {
      return []
    }
    return marks.compactMap { try? TextMark(json: $0) }
  }

  /// The tray's props, or nil for a node whose role is not `omp.tray`.
  public var trayProps: TrayProps? {
    readProps(ofRole: "omp.tray", as: TrayProps.self)
  }

  /// The tape's props, or nil for a node whose role is not `omp.tape`.
  public var tapeProps: TapeProps? {
    readProps(ofRole: "omp.tape", as: TapeProps.self)
  }

  /// A tape lane's props, or nil for a node whose role is not `omp.tape.lane`.
  public var tapeLaneProps: TapeLaneProps? {
    readProps(ofRole: "omp.tape.lane", as: TapeLaneProps.self)
  }

  /// A tape span's props, or nil for a node whose role is not `omp.tape.span`.
  public var tapeSpanProps: TapeSpanProps? {
    readProps(ofRole: "omp.tape.span", as: TapeSpanProps.self)
  }

  /// The composer's addressee, or nil for a node whose role is not `omp.composer.to`.
  public var composerToProps: ComposerToProps? {
    readProps(ofRole: "omp.composer.to", as: ComposerToProps.self)
  }

  /// A sent row's props, or nil for a node whose role is not `omp.fleet.sent`.
  public var fleetSentProps: FleetSentProps? {
    readProps(ofRole: "omp.fleet.sent", as: FleetSentProps.self)
  }

  /// An `agent` node's thread props, or nil for a node of another kind.
  public var agentThreadProps: AgentThreadProps? {
    kind == "agent" ? try? AgentThreadProps(json: .object(props)) : nil
  }

  private func readProps<Props: JSONRepresentable>(
    ofRole role: String, as _: Props.Type
  ) -> Props? {
    guard string(prop: "role") == role else {
      return nil
    }
    return try? Props(json: .object(props))
  }

  private func string(prop name: String) -> String? {
    guard case .string(let value)? = props[name] else {
      return nil
    }
    return value
  }
}

// swiftlint:enable discouraged_optional_boolean
