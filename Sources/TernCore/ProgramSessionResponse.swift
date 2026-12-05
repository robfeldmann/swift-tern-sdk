public import TernWire

/// What a program's session gives back for each thing it is told.
public struct ProgramSessionResponse: Equatable, Sendable {
  /// What to write to the terminal, in order, each one write.
  public var writes: [ProgramSessionWrite]
  /// What the terminal said that the program handles, in order: the bytes that are not
  /// the protocol's among the events and changes that came between them.
  public var inputs: [ProgramSessionInput]
  /// The waits to start, or start again, each with how long.
  public var waits: [ProgramSessionWait]

  /// The writes' bytes, one after another.
  public var bytes: [UInt8] { writes.flatMap { $0.bytes } }

  /// A response of `writes`, `inputs` and `waits`.
  public init(
    writes: [ProgramSessionWrite] = [], inputs: [ProgramSessionInput] = [],
    waits: [ProgramSessionWait] = []
  ) {
    self.writes = writes
    self.inputs = inputs
    self.waits = waits
  }
}

/// One write to the terminal: one message, every chunk of it, and for the `hello` query
/// sent with DA1 the `ESC [ c` after it.
public struct ProgramSessionWrite: Equatable, Identifiable, Sendable {
  /// A write's place among every write the session returned.
  public struct ID: Hashable, Sendable {
    let value: Int
  }

  /// The write's place, which ``ProgramSession/writeRefused(_:)`` names.
  public let id: ID
  /// The message, for a recorder.
  public let message: ProgramMessage
  /// The bytes to write.
  public let bytes: [UInt8]
}

/// Something the terminal said that a program handles.
public enum ProgramSessionInput: Equatable, Sendable {
  /// The answer to a `blobs` query.
  case blobs(BlobsAnswer)
  /// Bytes that are not the protocol's, as the terminal wrote them: keys, pastes,
  /// clipboard packets and the terminal's other reports.
  case bytes([UInt8])
  /// The capabilities changed, by the reply or by an event; the event, if any, follows.
  case capabilities(TerminalCapabilities)
  /// A DA1 answer, as the terminal wrote it; with
  /// ``ProgramSession/Probe/withDeviceAttributes`` the first one after the `hello` query
  /// answered the session's own.
  case deviceAttributes([UInt8])
  /// An event, with the surface and node it names.
  case event(RoutedEvent)
  /// A message the terminal sent whose body could not be read for its verb.
  case failure(FramingError)
  /// The handshake ended: ``ProgramSession/Phase/answered`` or
  /// ``ProgramSession/Phase/notTern(_:)``.
  case handshake(ProgramSession.Phase)
  /// A surface left: the terminal named it in a `gone`. The `gone` event follows.
  case surfaceGone(ProgramSession.SurfaceID)
}

/// An event, with where it goes.
public struct RoutedEvent: Equatable, Sendable {
  /// The open surface the event's `sf` names; nil when it names none, or one this
  /// session does not hold open.
  public var surface: ProgramSession.SurfaceID?
  /// The node the event's `id` names, when it names one; a `select` on a list's item
  /// names the list, and its `item` the item.
  public var node: String?
  /// The event as it arrived.
  public var event: Event

  /// An event that names `surface` and `node`.
  public init(surface: ProgramSession.SurfaceID?, node: String?, event: Event) {
    self.surface = surface
    self.node = node
    self.event = event
  }
}

/// The terminal's answer to a `blobs` query.
public enum BlobsAnswer: Equatable, Sendable {
  /// The terminal holds `held` of the ids `asked` about.
  case held([String], asked: [String])
  /// No answer came in time, or the query was not written.
  case unanswered(asked: [String])
}

/// Something a session waits for, and how long.
public struct ProgramSessionWait: Hashable, Sendable {
  /// What the session waits for.
  public enum Reason: Hashable, Sendable {
    /// The `hello` reply.
    case helloReply
    /// The rest of an escape sequence the terminal started.
    case undecidedInput
    /// The reply to a `blobs` query.
    case blobsReply
  }

  /// What the session waits for.
  public var reason: Reason
  /// How long, from the response that named it.
  public var duration: Duration

  /// A wait for `reason` of `duration`.
  public init(reason: Reason, duration: Duration) {
    self.reason = reason
    self.duration = duration
  }
}
