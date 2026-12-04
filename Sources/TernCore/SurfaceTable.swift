import TernWire

/// The surfaces' part of a session: each opening's state, and what a close with `keep`
/// leaves for an adopt.
struct SurfaceTable: Equatable {
  /// One message a table has to send, with what takes its write back.
  typealias Outgoing = (message: ProgramMessage, undo: WriteLedger.Undo)

  struct Entry: Equatable {
    var name: ProgramSession.SurfaceID
    var options: ProgramSession.SurfaceOptions
    var isOpen: Bool
    var sequence: Int
    var acknowledged: Int
    var sent: ReconciledDocument
    var pending: ReconciledDocument?
    var queued: [FrameOperation]
    var resetsMain: Bool
  }

  struct Kept: Equatable {
    var sequence: Int
    var sent: ReconciledDocument
  }

  var entries: [Entry] = []
  var kept: [ScalarString: Kept] = [:]
  var generatedIDs = 0

  /// The index of the newest open entry whose wire id is `wireID`, scalar for scalar.
  func openIndex(of wireID: String) -> Int? {
    entries.lastIndex { $0.isOpen && $0.name.wireID.hasSameScalars(as: wireID) }
  }

  /// The index of the entry `surface` names, when that opening is still open.
  func index(of surface: ProgramSession.SurfaceID) -> Int? {
    guard entries.indices.contains(surface.opening), entries[surface.opening].isOpen,
      entries[surface.opening].name == surface
    else {
      return nil
    }
    return surface.opening
  }

  /// Whether the entry at `index` listens and has `credits` frames out that no `ack`
  /// covers. An `ack` covers the frames sent when it comes, up to the sequence it names,
  /// and none sent later.
  func isBlocked(at index: Int, credits: Int) -> Bool {
    entries[index].options.listen
      && entries[index].sequence - entries[index].acknowledged >= credits
  }

  /// Opens a surface, as its options say: its name and the `o` that opens it. An
  /// adopting surface goes on from the sequence and `main` that a close with `keep` left
  /// under its id, or, with none, resets `main` in its first frame.
  ///
  /// - Throws: ``ProgramSessionError/surfaceAlreadyOpen(_:)`` when a surface is open
  ///   under the id; nothing changes then.
  mutating func open(
    _ options: ProgramSession.SurfaceOptions
  ) throws(ProgramSessionError) -> (name: ProgramSession.SurfaceID, outgoing: Outgoing) {
    let wireID = options.id ?? "s\(generatedIDs + 1)"
    guard openIndex(of: wireID) == nil else {
      throw .surfaceAlreadyOpen(wireID)
    }
    if options.id == nil {
      generatedIDs += 1
    }
    let name = ProgramSession.SurfaceID(wireID: wireID, opening: entries.count)
    let previous = options.adopt ? kept[ScalarString(value: wireID)] : nil
    entries.append(
      Entry(
        name: name, options: options, isOpen: true, sequence: previous?.sequence ?? 0,
        acknowledged: previous?.sequence ?? 0,
        sent: previous?.sent ?? ReconciledDocument(),
        pending: nil, queued: [], resetsMain: options.adopt && previous == nil))
    let open = Open(
      id: wireID, mode: options.mode, title: options.title, role: options.role,
      adopt: options.adopt ? true : nil, listen: options.listen ? nil : false,
      closable: options.closable ? true : nil, font: options.font,
      otherFields: options.chat ? ["chat": .bool(true)] : [:])
    return (name, (.open(open), .open(name)))
  }

  /// Renders `view` on the entry at `index`: it replaces the document that waits, and
  /// goes out as one frame unless the surface has no credit.
  ///
  /// - Throws: The view's refusal; nothing changes then.
  mutating func render(
    _ view: SurfaceRegions, at index: Int, credits: Int
  ) throws(ReconciliationError) -> Outgoing? {
    entries[index].pending = try (entries[index].pending ?? entries[index].sent)
      .reconciling(view)
    return isBlocked(at: index, credits: credits) ? nil : flush(at: index)
  }

  /// Queues `operations` after the view's own on the entry at `index`, and sends the
  /// frame unless the surface has no credit.
  mutating func send(
    _ operations: [FrameOperation], at index: Int, credits: Int
  ) -> Outgoing? {
    entries[index].queued += operations
    return isBlocked(at: index, credits: credits) ? nil : flush(at: index)
  }

  /// Moves the focus on the entry at `index`: a focus that waits is replaced.
  mutating func focus(
    _ node: String?, at index: Int, credits: Int
  ) -> Outgoing? {
    entries[index].queued.removeAll {
      if case .focus = $0 { true } else { false }
    }
    return send([.focus(id: node)], at: index, credits: credits)
  }

  /// The frame that carries what waits on the entry at `index`: the operations that turn
  /// the sent document into the pending one, then the queued ones, and, for a surface
  /// that adopts one the terminal does not know, a delete of `main` before them, once.
  /// None when nothing changes; the pending document is then the sent one all the same.
  private mutating func flush(at index: Int) -> Outgoing? {
    let before = entries[index]
    var entry = before
    let target = entry.pending ?? entry.sent
    var operations = entry.sent.operations(to: target, surface: entry.name.wireID)
    if entry.resetsMain, entry.pending != nil || !entry.queued.isEmpty {
      operations.insert(.delete(id: "main"), at: 0)
    }
    operations += entry.queued
    entry.sent = target
    entry.pending = nil
    entry.queued = []
    guard !operations.isEmpty else {
      entries[index] = entry
      return nil
    }
    entry.sequence += 1
    entry.resetsMain = false
    entries[index] = entry
    let frame = Frame(
      surface: entry.name.wireID, sequence: entry.sequence, operations: operations)
    return (.frame(frame), .frame(entry.name, before))
  }

  /// The messages that close the entry at `index`: the frame that waits, with credit or
  /// not, then its `x`. The entry is closed, and what an adopt takes up is kept under
  /// its id: its sequence and, with `keep`, its `main`.
  mutating func close(at index: Int, keep: Bool) -> [Outgoing] {
    var outgoing: [Outgoing] = []
    if let frame = flush(at: index) {
      outgoing.append(frame)
    }
    let before = entries[index]
    var left = before.sent
    if keep {
      left.removeTransientRegions()
    } else {
      left = ReconciledDocument()
    }
    kept[ScalarString(value: before.name.wireID)] = Kept(
      sequence: before.sequence, sent: left)
    entries[index].isOpen = false
    outgoing.append(
      (.close(Close(id: before.name.wireID, keep: keep)), .close(before.name, before)))
    return outgoing
  }

  /// The `x` that closes the entry at `index` without keeping anything, for a session
  /// that turned out not to be Tern: whatever waits for credit is dropped, not sent.
  mutating func abandon(at index: Int) -> Outgoing {
    let before = entries[index]
    kept[ScalarString(value: before.name.wireID)] = Kept(
      sequence: before.sequence, sent: ReconciledDocument())
    entries[index].isOpen = false
    entries[index].pending = nil
    entries[index].queued = []
    return (.close(Close(id: before.name.wireID, keep: false)), .abandon)
  }

  /// What the terminal said about a surface: `ack` returns credit, and the frame that
  /// waits goes out; `gone` closes surfaces; and every event is routed to the open
  /// surface and node it names.
  mutating func receive(
    _ event: Event, credits: Int
  ) -> (messages: [Outgoing], inputs: [ProgramSessionInput]) {
    switch event {
    case .ack(let ack):
      guard let index = openIndex(of: ack.surface) else {
        return ([], [])
      }
      entries[index].acknowledged = max(
        entries[index].acknowledged, min(ack.sequence, entries[index].sequence))
      let frame = isBlocked(at: index, credits: credits) ? nil : flush(at: index)
      return (frame.map { [$0] } ?? [], [])
    case .gone(let gone):
      var inputs: [ProgramSessionInput] = []
      for index in entries.indices where entries[index].isOpen {
        let wireID = entries[index].name.wireID
        guard gone.ids.contains(where: { $0.hasSameScalars(as: wireID) }),
          gone.surface.map({ $0.hasSameScalars(as: wireID) }) ?? true
        else {
          continue
        }
        entries[index].isOpen = false
        kept[ScalarString(value: wireID)] = nil
        inputs.append(.surfaceGone(entries[index].name))
      }
      inputs.append(.event(RoutedEvent(surface: nil, node: nil, event: event)))
      return ([], inputs)
    default:
      let routed = RoutedEvent(
        surface: event.surfaceID.flatMap(openName), node: event.nodeID, event: event)
      return ([], [.event(routed)])
    }
  }

  /// Takes back what a refused write did to the table. A refused frame keeps its
  /// view, its queued operations and its credit for the next one: the sequence, the
  /// documents and the operations go back, and an `ack` that came since stays.
  mutating func undo(_ undo: WriteLedger.Undo) {
    switch undo {
    case .open(let name):
      if let index = entries.lastIndex(where: { $0.name == name }) {
        entries[index].isOpen = false
      }
    case .frame(let name, let before):
      if let index = entries.lastIndex(where: { $0.name == name }) {
        restore(index, from: before)
      }
    case .close(let name, let before):
      if let index = entries.lastIndex(where: { $0.name == name }) {
        restore(index, from: before)
        entries[index].isOpen = true
      }
    case .hello, .stylesheet, .blob, .blobsQuery, .abandon:
      break
    }
  }

  /// Puts back what a frame's flush changed in the entry at `index`.
  private mutating func restore(_ index: Int, from before: Entry) {
    entries[index].sequence = before.sequence
    entries[index].sent = before.sent
    entries[index].pending = before.pending
    entries[index].queued = before.queued
    entries[index].resetsMain = before.resetsMain
  }

  /// The name of the open entry whose wire id is `wireID`.
  private func openName(_ wireID: String) -> ProgramSession.SurfaceID? {
    openIndex(of: wireID).map { entries[$0].name }
  }
}

extension Event {
  /// The surface the event's `sf` names, if it has one.
  var surfaceID: String? {
    switch self {
    case .ack(let event): event.surface
    case .action(let event): event.surface
    case .activate(let event): event.surface
    case .change(let event): event.surface
    case .checkout(let event): event.surface
    case .comment(let event): event.surface
    case .edit(let event): event.surface
    case .editing(let event): event.surface
    case .error(let event): event.surface
    case .focus(let event): event.surface
    case .gone(let event): event.surface
    case .resize(let event): event.surface
    case .select(let event): event.surface
    case .send(let event): event.surface
    case .toggle(let event): event.surface
    case .uncomment(let event): event.surface
    case .undo(let event): event.surface
    case .visible(let event): event.surface
    case .features, .motion, .theme: nil
    case .other(let fields):
      if case .string(let surface)? = fields["sf"] { surface } else { nil }
    }
  }

  /// The node the event's `id` names, if it has one.
  var nodeID: String? {
    switch self {
    case .action(let event): event.id
    case .activate(let event): event.id
    case .change(let event): event.id
    case .comment(let event): event.id
    case .edit(let event): event.id
    case .editing(let event): event.id
    case .error(let event): event.id
    case .focus(let event): event.id
    case .select(let event): event.id
    case .send(let event): event.id
    case .toggle(let event): event.id
    case .uncomment(let event): event.id
    case .undo(let event): event.id
    case .ack, .checkout, .features, .gone, .motion, .resize, .theme, .visible:
      nil
    case .other(let fields):
      if case .string(let node)? = fields["id"] { node } else { nil }
    }
  }
}
