import Foundation
import TernCore
import TernSDK
import TernWire
import Testing

/// What a page's sample nodes send: the act named, so a page written with the SDK's
/// builders can give a handler where the recorded page names an act (`"refresh"`).
struct SampleAction: ExpressibleByStringLiteral, Hashable {
  /// The act's name.
  var name: String

  init(stringLiteral value: String) {
    name = value
  }
}

/// A page of the reference as the elements program sent it on Tern's TypeScript SDK: the
/// surface's regions after each of the recording's frames, and the comparison of a page
/// written with the SDK's builders against them.
///
/// The program sends each screen of the page under a `rule` naming it: its nodes in a
/// `col` keyed by the screen's name (lowercased, each run of other characters than `a-z`
/// and `0-9` a `-`, trimmed of them), `gap` `sm`, after the screens before it. A screen's
/// later frames replace its nodes, and each frame's `dock` and `layer` replace what those
/// regions held. A screen's states are the regions after each of its frames, the first
/// state its own frame's, the last what the recording's last frame leaves of it.
///
/// <!-- snippet: Tests/TernSDKTests/RecordedPage.swift#recorded-page-calls -->
/// ```swift
/// let page = try RecordedPage("layout")
/// page.expect(screen: "card") {
///   Card("Deploy", meta: "2 min") { Text("Ready") }
/// }
/// page.expect(node: "main.card.0") { Card("Deploy") { Text("Ready") } }
/// ```
struct RecordedPage {
  /// A recording that is not what the elements program writes.
  struct Unreadable: Error, CustomStringConvertible {
    var description: String
  }

  /// The surface's regions after one frame.
  struct State {
    /// The frame's 0-based place among the recording's frames.
    var frame: Int
    /// The frame's number among the recording's messages as the viewer numbers them, from
    /// 1 (`render --message`): its line in the `.jsonl` less the terminal's `hello`
    /// reply, which the viewer does not list.
    var message: Int
    /// The frame's line in the `.jsonl`, from 1.
    var line: Int
    /// The key of the screen the frame shows: the last `rule` in `main` names it.
    var screen: String
    /// The regions after the frame.
    var regions: SurfaceRegions
  }

  /// The recording's name: `tern-sdk-0.2.0-elements-<page>`.
  let name: String
  /// The page's name, as the reference names it (`layout`).
  let page: String
  /// The surface's id.
  let surface: String
  /// The program's `hello` query, as the recording holds it.
  let query: JSONValue
  /// The terminal's `hello` reply, as the recording holds it.
  let reply: JSONValue
  /// The program's `o` for the surface, as the recording holds it.
  let open: JSONValue
  /// The blobs the program sent (`b`), in order.
  let blobs: [Blob]
  /// The regions after each frame, in order.
  let states: [State]

  /// The recording of the reference's page `page` (`"layout"`), replayed.
  init(_ page: String) throws {
    self.page = page
    name = "tern-sdk-0.2.0-elements-\(page)"
    let file = URL(filePath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appending(path: "TernWireTests/Fixtures/\(name).jsonl")
    var surface: String?
    var query: JSONValue?
    var reply: JSONValue?
    var open: JSONValue?
    var blobs: [Blob] = []
    var regions = SurfaceRegions()
    var states: [State] = []
    var line = 0
    var message = 0
    for text in try Data(contentsOf: file).split(separator: UInt8(ascii: "\n")) {
      line += 1
      guard case .object(let fields) = try JSONValue(parsing: Array(text)),
        case .string(let verb)? = fields["verb"], let body = fields["body"]
      else {
        throw Unreadable(description: "\(name): a line is not a message")
      }
      if verb != "r" {
        message += 1
      }
      switch verb {
      case "q":
        query = query ?? body
      case "r":
        reply = reply ?? body
      case "o":
        guard case .object(let fields) = body, case .string(let id)? = fields["id"] else {
          throw Unreadable(description: "\(name): an open names no surface")
        }
        surface = id
        open = body
      case "b":
        guard case .array(let parameters)? = fields["params"],
          case .object(let blob) = body, case .string(let encoded)? = blob["raw"],
          let bytes = Data(base64Encoded: encoded)
        else {
          throw Unreadable(description: "\(name): a blob is not base64")
        }
        let mime = parameters.compactMap { parameter -> String? in
          guard case .string(let text) = parameter, text.hasPrefix("mime=") else {
            return nil
          }
          return String(text.dropFirst("mime=".count))
        }.last
        blobs.append(Blob(mime: mime, bytes: Array(bytes)))
      case "f":
        let frame = try Frame(json: body)
        guard frame.surface == surface else {
          throw Unreadable(description: "\(name): a frame of a surface it never opened")
        }
        for operation in frame.operations {
          try Self.apply(operation, to: &regions, surface: frame.surface)
        }
        let screen = regions.main?.children.last { $0.kind == "rule" }
          .map { String($0.id.dropFirst("main.".count).dropLast("-rule".count)) }
        states.append(
          State(
            frame: states.count, message: message, line: line, screen: screen ?? "",
            regions: regions))
      default:
        continue
      }
    }
    guard let surface, let query, let reply, let open, !states.isEmpty else {
      throw Unreadable(description: "\(name): no hello, surface or frame")
    }
    self.surface = surface
    self.query = query
    self.reply = reply
    self.open = open
    self.blobs = blobs
    self.states = states
  }

  /// The key of the screen named `name`, as the program keys it.
  static func key(_ name: String) -> String {
    var key = ""
    var gap = false
    for character in name.lowercased() {
      if character.isASCII, character.isLetter || character.isNumber {
        if gap, !key.isEmpty {
          key.append("-")
        }
        key.append(character)
        gap = false
      } else {
        gap = true
      }
    }
    return key
  }

  /// The states of the screen `screen` (its name or key), first to last.
  func states(of screen: String) -> [State] {
    let key = Self.key(screen)
    return states.filter { $0.screen == key }
  }

  // MARK: Comparing

  /// Expects the screen `screen` (its name or key) in its state `state` (0 its own frame,
  /// 1 the next; by default its last) to hold the nodes of `content`, as the SDK's
  /// builders render them and its reconciler derives their ids.
  ///
  /// Where ``PageRecordings`` writes recordings, the screen's too, under the `rule` of
  /// the recorded state.
  func expect(
    screen: String, state: Int? = nil,
    sourceLocation: SourceLocation = #_sourceLocation,
    @ElementBuilder<SampleAction> _ content: () -> [AnyElement<SampleAction>]
  ) {
    let key = Self.key(screen)
    let column = Col(spacing: .sm, content: content).id(key)
    let page = Page(main: column)
    guard
      let chosen = compare(
        node: "main.\(key)", screen: key, state: state, sourceLocation: sourceLocation,
        rendered: { try ReconciledDocument(page.render().regions).regions.main })
    else {
      return
    }
    guard PageRecordings.folder != nil else {
      return
    }
    guard
      let rule = chosen.regions.main?.children.last(where: { $0.kind == "rule" }),
      case .string(let label)? = rule.props["label"]
    else {
      Issue.record(
        "\(name): the rule of the screen \(key) has no label",
        sourceLocation: sourceLocation)
      return
    }
    let screen = Page(
      main: Col {
        Rule<SampleAction>(label).id(key + "-rule")
        column
      })
    PageRecordings.add(
      screen.render().regions.main, as: .main, of: chosen, in: self,
      sourceLocation: sourceLocation)
  }

  /// Expects the node whose id is `id`, in the state `state` of the screen `screen` (by
  /// default the one its id is under in `main`, else the last frame that holds it), to be
  /// `element` as the SDK's builders render it and its reconciler derives its ids, its
  /// root's id taken for `id`. Nothing is recorded: the node is a part of a screen.
  func expect(
    node id: String, screen: String? = nil, state: Int? = nil,
    sourceLocation: SourceLocation = #_sourceLocation,
    _ element: () -> some Element<SampleAction>
  ) {
    let page = Page(main: element())
    compare(node: id, screen: screen, state: state, sourceLocation: sourceLocation) {
      try ReconciledDocument(page.render().regions).regions.main
    }
  }

  /// Expects `dock`, in the state `state` of the screen `screen` (by default the last
  /// frame), to hold the nodes of `content`. Where ``PageRecordings`` writes recordings,
  /// that state's too.
  func expect(
    dock screen: String? = nil, state: Int? = nil,
    sourceLocation: SourceLocation = #_sourceLocation,
    @ElementBuilder<SampleAction> _ content: () -> [AnyElement<SampleAction>]
  ) {
    let regions = Page(dock: Col(content: content)).render().regions
    if let chosen = compare(
      node: "dock", screen: screen, state: state, sourceLocation: sourceLocation,
      rendered: { try ReconciledDocument(regions).regions.dock })
    {
      PageRecordings.add(
        regions.dock, as: .dock, of: chosen, in: self, sourceLocation: sourceLocation)
    }
  }

  /// Expects `layer`, in the state `state` of the screen `screen` (by default the last
  /// frame), to hold the nodes of `content`. Where ``PageRecordings`` writes recordings,
  /// that state's too.
  func expect(
    layer screen: String? = nil, state: Int? = nil,
    sourceLocation: SourceLocation = #_sourceLocation,
    @ElementBuilder<SampleAction> _ content: () -> [AnyElement<SampleAction>]
  ) {
    let regions = Page(layer: Col(content: content)).render().regions
    if let chosen = compare(
      node: "layer", screen: screen, state: state, sourceLocation: sourceLocation,
      rendered: { try ReconciledDocument(regions).regions.layer })
    {
      PageRecordings.add(
        regions.layer, as: .layer, of: chosen, in: self, sourceLocation: sourceLocation)
    }
  }

  /// Expects the node `id` of the chosen state to be the root `rendered` gives, with its
  /// ids rebased onto `id`; records an issue for each difference. Returns the chosen
  /// state, nil when the page does not reconcile or the recording has no such node.
  @discardableResult
  private func compare(
    node id: String, screen: String?, state: Int?, sourceLocation: SourceLocation,
    rendered: () throws -> Node?
  ) -> State? {
    let swift: Node
    do {
      guard let root = try rendered() else {
        Issue.record("the page renders no region", sourceLocation: sourceLocation)
        return nil
      }
      swift = root
    } catch {
      Issue.record(
        "the page does not reconcile: \(error)", sourceLocation: sourceLocation)
      return nil
    }
    guard
      let (recorded, chosen) = recordedNode(
        id, screen: screen, state: state, sourceLocation)
    else {
      return nil
    }
    var differences: [String] = []
    Self.compare(
      recorded, Self.rebased(swift, from: swift.id, to: id), into: &differences)
    for difference in differences.prefix(20) {
      Issue.record(Comment(rawValue: difference), sourceLocation: sourceLocation)
    }
    if differences.count > 20 {
      Issue.record(
        "and \(differences.count - 20) differences more", sourceLocation: sourceLocation)
    }
    return chosen
  }

  /// The node `id` in the chosen state, with that state, or nil after recording why there
  /// is none.
  private func recordedNode(
    _ id: String, screen: String?, state: Int?, _ sourceLocation: SourceLocation
  ) -> (Node, State)? {
    let parts = id.split(separator: ".", maxSplits: 2)
    let key =
      screen.map(Self.key)
      ?? (parts.first == "main" && parts.count > 1
        ? String(parts[1]) : nil)
    let candidates =
      key.map(states(of:)) ?? states.filter { Self.node(id, in: $0) != nil }
    guard !candidates.isEmpty else {
      let screens = states.reduce(into: [String]()) { screens, state in
        if screens.last != state.screen { screens.append(state.screen) }
      }
      Issue.record(
        """
        \(name) has no frame of the screen \(key ?? "?") holding \(id); its screens are \
        \(screens.joined(separator: ", "))
        """,
        sourceLocation: sourceLocation)
      return nil
    }
    let index = state ?? candidates.count - 1
    guard candidates.indices.contains(index) else {
      Issue.record(
        "\(name): the screen \(key ?? "?") has \(candidates.count) states, not \(index + 1)",
        sourceLocation: sourceLocation)
      return nil
    }
    guard let node = Self.node(id, in: candidates[index]) else {
      Issue.record(
        """
        \(name): no node \(id) in frame \(candidates[index].frame); the nearest are \
        \(Self.nearest(id, in: candidates[index]).joined(separator: ", "))
        """,
        sourceLocation: sourceLocation)
      return nil
    }
    return (node, candidates[index])
  }
}

extension RecordedPage {
  /// The ids of `state` nearest `id`: the children of its nearest ancestor that `state`
  /// holds (its parent, else its grandparent), sorted; else the regions' roots.
  static func nearest(_ id: String, in state: State) -> [String] {
    var ancestor = Substring(id)
    while let dot = ancestor.lastIndex(of: ".") {
      ancestor = ancestor[..<dot]
      if let node = node(String(ancestor), in: state) {
        return node.children.map(\.id).sorted()
      }
    }
    return [state.regions.main, state.regions.dock, state.regions.layer]
      .compactMap { $0?.id }
  }
}

extension RecordedPage {
  /// The regions, in the order a frame adds them.
  private static var allRegions: [WritableKeyPath<SurfaceRegions, Node?>] {
    [\.main, \.dock, \.layer]
  }

  /// The region named `name`, or nil for another name.
  private static func region(named name: String) -> WritableKeyPath<
    SurfaceRegions, Node?
  >? {
    switch name {
    case "main": \.main
    case "dock": \.dock
    case "layer": \.layer
    default: nil
    }
  }

  /// The node `id` of `state`'s regions.
  private static func node(_ id: String, in state: State) -> Node? {
    let regions = state.regions
    for root in [regions.main, regions.dock, regions.layer].compactMap(\.self) {
      var pending = [root]
      while let next = pending.popLast() {
        if next.id == id {
          return next
        }
        pending.append(contentsOf: next.children)
      }
    }
    return nil
  }

  /// `node` with each id under `old` moved under `new`, and each string prop that names a
  /// node under it (a slot's child) moved with it. A prop that reads as the root's own id
  /// stays, since the root is no slot's child and a rendered root is always `main`, which
  /// a tag or a text may also say.
  private static func rebased(_ node: Node, from old: String, to new: String) -> Node {
    var ids: Set<String> = []
    var pending = node.children
    while let next = pending.popLast() {
      ids.insert(next.id)
      pending.append(contentsOf: next.children)
    }
    func rebase(_ id: String) -> String {
      id == old ? new : id.hasPrefix(old + ".") ? new + id.dropFirst(old.count) : id
    }
    func rebased(_ node: Node) -> Node {
      var node = node
      node.id = rebase(node.id)
      for (name, value) in node.props {
        if case .string(let string) = value, ids.contains(string) {
          node.props[name] = .string(rebase(string))
        }
      }
      node.children = node.children.map(rebased)
      return node
    }
    return rebased(node)
  }

  /// Appends to `differences` each way `swift` differs from `recorded`: its id, kind,
  /// props and children, naming the node and prop. Numbers compare by value, so the
  /// integer 1 is the number 1.0; props compare by name, whatever their order.
  private static func compare(
    _ recorded: Node, _ swift: Node, into differences: inout [String]
  ) {
    let at = recorded.id
    guard recorded.id == swift.id else {
      differences.append("\(at): the SDK's node is \(swift.id)")
      return
    }
    if recorded.kind != swift.kind {
      differences.append(
        "\(at): kind \(recorded.kind.rawValue), the SDK's \(swift.kind.rawValue)")
    }
    for name in Set(recorded.props.keys).union(swift.props.keys).sorted() {
      switch (recorded.props[name], swift.props[name]) {
      case (let left?, let right?) where !same(left, right):
        differences.append(
          "\(at): prop \(name) is \(text(left)), the SDK's \(text(right))")
      case (let left?, nil):
        differences.append("\(at): prop \(name) is \(text(left)), the SDK has none")
      case (nil, let right?):
        differences.append("\(at): prop \(name) is absent, the SDK's \(text(right))")
      default:
        continue
      }
    }
    let swiftChildren = Dictionary(swift.children.map { ($0.id, $0) }) { first, _ in first
    }
    let recordedIDs = recorded.children.map(\.id)
    if recordedIDs != swift.children.map(\.id) {
      differences.append(
        "\(at): children \(recordedIDs), the SDK's \(swift.children.map(\.id))")
    }
    for child in recorded.children {
      if let match = swiftChildren[child.id] {
        compare(child, match, into: &differences)
      }
    }
  }

  /// Whether two values are the same JSON, a number equal to an integer of its value. A
  /// span holding only its text (`{"t": "Commits "}`) is the same as the text's string,
  /// as the reference reads the two alike; a span with any other field is not.
  static func same(_ left: JSONValue, _ right: JSONValue) -> Bool {
    switch (left, right) {
    case (.integer(let integer), .number(let number)),
      (.number(let number), .integer(let integer)):
      Double(integer) == number
    case (.array(let left), .array(let right)):
      left.count == right.count && zip(left, right).allSatisfy(same)
    case (.object(let left), .object(let right)):
      left.count == right.count
        && left.allSatisfy { name, value in right[name].map { same(value, $0) } ?? false }
    case (.object(let span), .string(let text)), (.string(let text), .object(let span)):
      span == ["t": .string(text)]
    default:
      left == right
    }
  }

  /// `value` as compact JSON.
  private static func text(_ value: JSONValue) -> String {
    String(bytes: value.encoded(), encoding: .utf8) ?? "\(value)"
  }

  // MARK: Replaying

  /// Applies `operation` of a frame of the surface `surface` to `regions`: a node added
  /// keeps no null prop, as a terminal keeps none.
  private static func apply(
    _ operation: FrameOperation, to regions: inout SurfaceRegions, surface: String
  ) throws {
    switch operation {
    case .add(let id, let parent, let before, let node):
      let node = withoutNulls(node)
      if parent == surface {
        guard let region = Self.region(named: id) else {
          throw Unreadable(description: "an add under the surface of \(id), not a region")
        }
        regions[keyPath: region] = node
      } else {
        try insert(node, under: parent, before: before, in: &regions)
      }
    case .delete(let id):
      try remove(id, from: &regions)
    case .move(let id, let parent, let before):
      try insert(
        try remove(id, from: &regions), under: parent, before: before, in: &regions)
    case .set(let id, let props):
      try change(id, in: &regions) { node in
        for (name, value) in props {
          // `JSONValue` takes a nil literal as `null`, so the removal is written out.
          if value == .null {
            node.props[name] = nil
          } else {
            node.props[name] = value
          }
        }
      }
    case .text(let id, let mode, let text):
      try change(id, in: &regions) { node in
        let old = mode == .append ? node.text ?? "" : ""
        node.props["text"] = .string(old + text)
      }
    case .splice(let id, let at, let delete, let text):
      try change(id, in: &regions) { node in
        var units = Array((node.text ?? "").utf16)
        units.replaceSubrange(at..<min(at + delete, units.count), with: text.utf16)
        node.props["text"] = .string(String(decoding: units, as: UTF16.self))
      }
    case .focus, .resume, .reveal, .scroll, .settle, .suspend:
      return
    case .other(let json):
      throw Unreadable(description: "an operation not read: \(text(json))")
    }
  }

  /// `node` with no null prop anywhere in it.
  private static func withoutNulls(_ node: Node) -> Node {
    var node = node
    node.props = node.props.filter { $0.value != .null }
    node.children = node.children.map(withoutNulls)
    return node
  }

  /// Changes the node `id` of `regions` with `change`.
  private static func change(
    _ id: String, in regions: inout SurfaceRegions, _ change: (inout Node) -> Void
  ) throws {
    for region in allRegions {
      if var root = regions[keyPath: region], visit(id, in: &root, change) {
        regions[keyPath: region] = root
        return
      }
    }
    throw Unreadable(description: "no node \(id) to change")
  }

  /// Changes the node `id` at or under `node` with `change`; false when there is none.
  private static func visit(
    _ id: String, in node: inout Node, _ change: (inout Node) -> Void
  ) -> Bool {
    if node.id == id {
      change(&node)
      return true
    }
    for index in node.children.indices where visit(id, in: &node.children[index], change)
    {
      return true
    }
    return false
  }

  /// Inserts `node` under the node `parent`, before its child `before` or last.
  private static func insert(
    _ node: Node, under parent: String, before: String?, in regions: inout SurfaceRegions
  ) throws {
    try change(parent, in: &regions) { parent in
      let index = before.flatMap { id in parent.children.firstIndex { $0.id == id } }
      parent.children.insert(node, at: index ?? parent.children.endIndex)
    }
  }

  /// Removes the node `id` and its subtree, returning it.
  @discardableResult
  private static func remove(_ id: String, from regions: inout SurfaceRegions) throws
    -> Node
  {
    var removed: Node?
    for region in allRegions where removed == nil {
      guard var root = regions[keyPath: region] else {
        continue
      }
      if root.id == id {
        removed = root
        regions[keyPath: region] = nil
        continue
      }
      _ = visit(id, parentOf: &root) { parent, index in
        removed = parent.children.remove(at: index)
      }
      regions[keyPath: region] = root
    }
    guard let removed else {
      throw Unreadable(description: "no node \(id) to remove")
    }
    return removed
  }

  /// Calls `found` with the parent of the node `id` at or under `node` and its index.
  private static func visit(
    _ id: String, parentOf node: inout Node, _ found: (inout Node, Int) -> Void
  ) -> Bool {
    if let index = node.children.firstIndex(where: { $0.id == id }) {
      found(&node, index)
      return true
    }
    for index in node.children.indices
    where visit(id, parentOf: &node.children[index], found) {
      return true
    }
    return false
  }
}

/// The calls the documentation of ``RecordedPage`` shows, which builds them; never called.
private func recordedPageCalls() throws {
  // snippet.recorded-page-calls
  let page = try RecordedPage("layout")
  page.expect(screen: "card") {
    Card("Deploy", meta: "2 min") { Text("Ready") }
  }
  page.expect(node: "main.card.0") { Card("Deploy") { Text("Ready") } }
  // snippet.end
}
