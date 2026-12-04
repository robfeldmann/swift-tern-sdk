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

  /// What the terminal said about a surface: `ack` returns credit, `gone` closes
  /// surfaces, and every event is routed to the open surface and node it names.
  mutating func receive(
    _ event: Event, credits: Int
  ) -> (messages: [Outgoing], inputs: [ProgramSessionInput]) {
    switch event {
    case .ack(let ack):
      if let index = openIndex(of: ack.surface) {
        entries[index].acknowledged = max(entries[index].acknowledged, ack.sequence)
      }
      return ([], [])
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

  /// The messages that close the entry at `index` as the session closes: its `x`, with
  /// the surface's own `keep`. The entry is closed.
  mutating func closing(at index: Int) -> [Outgoing] {
    entries[index].isOpen = false
    let name = entries[index].name
    let close = Close(id: name.wireID, keep: entries[index].options.keep)
    return [(.close(close), .close(name))]
  }

  /// Takes back what a refused write did to the table.
  mutating func undo(_ undo: WriteLedger.Undo) {
    switch undo {
    case .open(let name):
      if let index = entries.lastIndex(where: { $0.name == name }) {
        entries[index].isOpen = false
      }
    case .frame(let name, let before):
      if let index = entries.lastIndex(where: { $0.name == name }) {
        entries[index] = before
      }
    case .close(let name):
      if let index = entries.lastIndex(where: { $0.name == name }) {
        entries[index].isOpen = true
      }
    case .hello, .stylesheet, .blob, .blobsQuery:
      break
    }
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
