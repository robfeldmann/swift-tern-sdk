public import TernWire

/// A program's side of a session with one terminal on the Tern Surface Protocol: it asks
/// the terminal's capabilities, opens and closes the program's surfaces, turns each view
/// into frames within the credits the terminal grants, offers blobs and routes the
/// terminal's events to the surface and node they name.
///
/// It does no I/O and keeps no clock: everything it does is a return value, and what its
/// owner did arrives as the next call. The owner writes each response's
/// ``ProgramSessionResponse/writes`` to the terminal, in order, one write each, and
/// tells the session of a write the terminal refused with ``writeRefused(_:)`` before
/// its next call; hands every byte it reads from the terminal to ``read(_:)-(Span<UInt8>)``;
/// handles each response's ``ProgramSessionResponse/inputs`` in order (the bytes that are
/// not the protocol's go to its own key parser, unchanged); and starts a timer for each
/// of ``ProgramSessionResponse/waits``, calling ``timeOut(_:)`` once it runs out.
///
/// It writes no terminal mode: raw mode, bracketed paste, the keyboard protocol and their
/// resets at close are its owner's, written around the session's own writes.
///
/// It holds the protocol's state for the terminal, so it has one owner, which keeps it in
/// its own isolation.
public struct ProgramSession: ~Copyable {
  /// How a session starts.
  public struct Configuration: Equatable, Sendable {
    /// The `hello` query the session opens with: the protocol versions it speaks, the
    /// program's name and version, and the features it handles.
    public var hello: HelloQuery
    /// Whether the `hello` query goes out with a DA1 query in the same write.
    public var probe: Probe
    /// Whether the session waits for the `hello` reply before it may open surfaces.
    public var start: Start

    /// A session that sends `hello` with DA1 and waits for the reply.
    public init(
      hello: HelloQuery, probe: Probe = .withDeviceAttributes,
      start: Start = .afterReply(timeout: ProgramSession.helloTimeout)
    ) {
      self.hello = hello
      self.probe = probe
      self.start = start
    }
  }

  /// What goes out with the `hello` query.
  public enum Probe: Equatable, Sendable {
    /// `hello` then `ESC [ c` in one write. A terminal that is not Tern answers DA1 and
    /// not `hello`, so a DA1 answer read before the reply ends the handshake as
    /// ``NotTernReason/deviceAttributesFirst``.
    case withDeviceAttributes
    /// `hello` alone, for an owner that asks DA1 itself (in its own probe round, or
    /// under a multiplexer that answers DA1 for the terminal). The session reads no DA1
    /// answer as the handshake's; its owner calls
    /// ``ProgramSession/deviceAttributesAnswered()`` when the DA1 it sent after the
    /// `hello` query is answered. Nothing the terminal says is held while the reply is
    /// awaited, except events: the owner's own probe round sees each answer, a DA1
    /// answer above all, as it arrives.
    case alone
  }

  /// When a session may open surfaces.
  public enum Start: Equatable, Sendable {
    /// Once the `hello` reply arrives; a DA1 answer first, or no reply within
    /// `timeout`, ends the session as not Tern.
    case afterReply(timeout: Duration)
    /// At once, on `capabilities` its owner assumes, as the reference allows where the
    /// environment names Tern and no multiplexer sits between; the reply then replaces
    /// them. A DA1 answer first, or no reply within `timeout`, still ends the session as
    /// not Tern, and the response that says so writes an `x` with `keep: false` for each
    /// surface then open, in the order they opened, whatever its options say: the
    /// surfaces are closed, a frame held for credit is dropped, and the program paints
    /// with its own renderer. A refusal of one of those writes changes nothing back.
    case assuming(TerminalCapabilities, timeout: Duration)
  }

  /// Where the handshake is.
  public enum Phase: Equatable, Sendable {
    /// Made, and ``ProgramSession/start()`` not yet called: nothing is sent, and a read
    /// hands every byte back unchanged as one ``ProgramSessionInput/bytes(_:)`` input.
    case unstarted
    /// The `hello` query is out and no reply has come; no surface may open. With
    /// ``Probe/withDeviceAttributes`` the terminal's other bytes are held until the
    /// reply decides; with ``Probe/alone`` they, failures and DA1 answers are handed out
    /// as they come, and only events wait.
    case waiting
    /// The `hello` query is out and no reply has come; surfaces work on the assumed
    /// capabilities. If the session then ends as not Tern, it closes each open surface
    /// (`x` with `keep: false`) and hands out the `blobs` query that waits as
    /// unanswered.
    case assumed
    /// The `hello` reply came; the capabilities are the terminal's.
    case answered
    /// The terminal is not Tern, or the query never reached it: every call but
    /// ``ProgramSession/close()`` is refused.
    case notTern(NotTernReason)
  }

  /// Why a session ended its handshake without Tern.
  public enum NotTernReason: Equatable, Sendable {
    /// A DA1 answer came before the `hello` reply.
    case deviceAttributesFirst
    /// The wait for the `hello` reply ran out.
    case unanswered
    /// The terminal refused the write that held the `hello` query.
    case queryRefused
  }

  /// How a session's owner names one of its surfaces: the protocol's id for it, and
  /// which opening of that id it is, so a surface closed and opened again under the
  /// same id is a new one and the old name is refused.
  public struct SurfaceID: Hashable, Sendable, CustomStringConvertible {
    /// The surface's id on the wire (`sf`, `o`'s `id`).
    public let wireID: String
    /// How many surfaces this session had opened before this one.
    public let opening: Int

    /// The surface's id on the wire.
    public var description: String { wireID }

    /// Two names are equal when their wire ids hold the same scalars (a precomposed
    /// letter is not the letter and its combining mark, as the wire sends them) and
    /// they are the same opening.
    public static func == (lhs: Self, rhs: Self) -> Bool {
      lhs.opening == rhs.opening && lhs.wireID.hasSameScalars(as: rhs.wireID)
    }

    /// Hashes the opening and the wire id, which scalar-equal ids hash alike.
    public func hash(into hasher: inout Hasher) {
      hasher.combine(wireID)
      hasher.combine(opening)
    }
  }

  /// What a surface is opened with.
  public struct SurfaceOptions: Equatable, Sendable {
    /// The surface's id; nil for `s1`, `s2`, …, counting only the surfaces opened
    /// without one.
    public var id: String?
    /// How the surface sits in the pane.
    public var mode: SurfaceMode
    /// The surface's title.
    public var title: String?
    /// The surface's role.
    public var role: String?
    /// Whether the terminal sends the surface's events and acknowledges its frames;
    /// a surface that does not listen sends every frame at once.
    public var listen: Bool
    /// Whether the surface takes over one the terminal still holds under `id`, kept by
    /// an earlier close.
    public var adopt: Bool
    /// Whether closing the surface keeps its `main` region on screen, unless
    /// ``ProgramSession/closeSurface(_:keep:)`` says otherwise.
    public var keep: Bool
    /// Whether closing the pane loses nothing, so the terminal closes it without asking;
    /// `closable` is written only when true, as the ports do.
    public var closable: Bool
    /// Whether the surface is a chat: `main` a transcript, `dock` its composer. The
    /// reference names no such field; both ports write `chat:true`, so it goes in the
    /// `o`'s ``/TernWire/Open/otherFields``.
    public var chat: Bool
    /// The surface's font.
    public var font: SurfaceFont?

    /// An inline surface that listens and is kept.
    public init(
      id: String? = nil, mode: SurfaceMode = .inline, title: String? = nil,
      role: String? = nil, listen: Bool = true, adopt: Bool = false, keep: Bool = true,
      closable: Bool = false, chat: Bool = false, font: SurfaceFont? = nil
    ) {
      self.id = id
      self.mode = mode
      self.title = title
      self.role = role
      self.listen = listen
      self.adopt = adopt
      self.keep = keep
      self.closable = closable
      self.chat = chat
      self.font = font
    }
  }

  /// How long a session waits for the `hello` reply unless its owner says otherwise
  /// (1 s, the Rust SDK's default).
  public static let helloTimeout = Duration.seconds(1)
  /// How long the start of an escape sequence may wait for the rest before it is handed
  /// on as bytes (30 ms, the Rust SDK's).
  public static let undecidedInputDelay = Duration.milliseconds(30)
  /// How long a `blobs` query waits for its reply (2 s, the Rust SDK's).
  public static let blobsTimeout = Duration.seconds(2)

  // The state, one stored property per part, each part's type in its own file.
  var handshake: HandshakeState
  var surfaces: SurfaceTable
  var blobs: BlobLedger
  var writes: WriteLedger
  var decoder: TerminalStreamDecoder
  var encoder: ProgramMessageEncoder

  // MARK: What it knows

  /// Where the handshake is.
  public var phase: Phase { handshake.phase }

  /// The terminal's capabilities: assumed until the reply when the session started
  /// without waiting, then the reply's, kept current by `resize`, `theme`, `motion` and
  /// `features` events; nil while the session waits for the reply or is not Tern.
  public var capabilities: TerminalCapabilities? { handshake.capabilities }

  /// What the session waits for now, each with how long; the owner times each one from
  /// the response that last named it.
  public var waits: [ProgramSessionWait] {
    var waits: [ProgramSessionWait] = []
    if let duration = handshake.replyTimeout {
      waits.append(ProgramSessionWait(reason: .helloReply, duration: duration))
    }
    if decoder.hasUndecidedBytes {
      waits.append(
        ProgramSessionWait(reason: .undecidedInput, duration: Self.undecidedInputDelay))
    }
    if blobs.isAsking {
      waits.append(ProgramSessionWait(reason: .blobsReply, duration: Self.blobsTimeout))
    }
    return waits
  }

  /// A session that has sent nothing: ``start()`` sends its `hello` query.
  public init(_ configuration: Configuration) {
    handshake = HandshakeState(configuration)
    surfaces = SurfaceTable()
    blobs = BlobLedger()
    writes = WriteLedger()
    decoder = TerminalStreamDecoder()
    encoder = ProgramMessageEncoder()
  }

  /// Starts the session: the write of its `hello` query, with DA1 when
  /// ``Configuration/probe`` says so, and the wait for the reply; with
  /// ``Start/assuming(_:timeout:)`` the session is ``Phase/assumed`` from here and may
  /// open surfaces. Nothing once started.
  public mutating func start() -> ProgramSessionResponse {
    guard handshake.phase == .unstarted else {
      return ProgramSessionResponse()
    }
    writes.beginResponse()
    if let assumed = handshake.begin() {
      encoder.limit = assumed.bodyLimit
    }
    let configuration = handshake.configuration
    let suffix =
      configuration.probe == .withDeviceAttributes ? WriteLedger.deviceAttributes : []
    // A `hello` query holds no blob, so encoding it cannot fail.
    guard
      let write = try? writes.write(
        .query(.hello(configuration.hello)), undo: .hello, encoder: &encoder,
        suffix: suffix)
    else {
      return ProgramSessionResponse()
    }
    return ProgramSessionResponse(writes: [write], waits: waits)
  }

  // MARK: Closing

  /// Ends the session: for each open surface, in the order they opened, the frame that
  /// waits for it and its `x`; and, as inputs, whatever the session held for the `hello`
  /// reply, in order, then what the terminal's stream still holds, as other bytes: an
  /// undecided prefix, or a message not yet ended with its introducer and the bytes
  /// that arrived (see ``/TernWire/TerminalStreamDecoder/finish()``), so an owner that
  /// reads the `.bytes` inputs in order and then the rest of the terminal's stream finds
  /// that message whole.
  /// Its owner writes every write, going on past one the terminal refuses, then resets
  /// its modes.
  public consuming func close() -> ProgramSessionResponse {
    var response = ProgramSessionResponse()
    switch handshake.phase {
    case .unstarted:
      break
    case .waiting:
      // What the session held for the reply is the program's, as no reply will decide it.
      handshake.fail(.unanswered)
      for item in handshake.takeHeld() {
        process(item, into: &response)
      }
    case .assumed, .answered:
      for index in surfaces.entries.indices where surfaces.entries[index].isOpen {
        let keep = surfaces.entries[index].options.keep
        for (message, undo) in surfaces.close(at: index, keep: keep) {
          // A frame or an `x` holds no blob, so encoding it cannot fail.
          if let write = try? writes.write(message, undo: undo, encoder: &encoder) {
            response.writes.append(write)
          }
        }
      }
    case .notTern:
      break
    }
    let unread = decoder.finish()
    if !unread.isEmpty {
      response.inputs.append(.bytes(unread))
    }
    return response
  }
}

#if compiler(>=6.4)
  extension ProgramSession: Equatable {}
#endif
