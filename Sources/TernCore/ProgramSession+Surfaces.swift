public import TernWire

extension ProgramSession {
  /// The credits the terminal grants a surface: its reply's, or, before the reply, the
  /// assumed capabilities' (the protocol's default when none say).
  private var credits: Int {
    handshake.capabilities?.credits ?? TSPProtocol.defaultCredits
  }

  // MARK: What it knows of a surface

  /// Whether `surface` is open: opened by this session, and not closed or gone since.
  public func isOpen(_ surface: SurfaceID) -> Bool {
    surfaces.index(of: surface) != nil
  }

  /// Whether `surface` has no credit: it listens and `credits` frames wait for an
  /// acknowledgement. Renders and operations made meanwhile go out in one frame once an
  /// `ack` returns credit. A surface that is not open has none to lack.
  public func isBlocked(_ surface: SurfaceID) -> Bool {
    guard let index = surfaces.index(of: surface) else {
      return false
    }
    return surfaces.isBlocked(at: index, credits: credits)
  }

  // MARK: Opening and closing

  /// Opens a surface: its name, and the `o` that opens it. A surface opened without an
  /// id is `s1`, `s2`, …, counting only those. One that adopts goes on from the sequence
  /// and the `main` region an earlier ``closeSurface(_:keep:)`` with `keep` left under
  /// its id, or, for an id this session kept nothing under, resets `main` once in its
  /// first frame.
  ///
  /// - Throws: ``ProgramSessionError/notRunning(_:)`` before ``start()``, while the
  ///   session waits for the reply, or when it is not Tern;
  ///   ``ProgramSessionError/surfaceAlreadyOpen(_:)`` when a surface of this session is
  ///   open under the id.
  public mutating func openSurface(
    _ options: SurfaceOptions = SurfaceOptions()
  ) throws(ProgramSessionError) -> (SurfaceID, ProgramSessionResponse) {
    try requireRunning()
    let opened = try surfaces.open(options)
    return (opened.name, respond(with: [opened.outgoing]))
  }

  /// Closes `surface`: the frame that waits for it, credit or not, then its `x`, with
  /// the surface's own ``SurfaceOptions/keep``.
  ///
  /// - Throws: ``ProgramSessionError/notRunning(_:)`` while the session is not running;
  ///   ``ProgramSessionError/surfaceClosed(_:)`` for a surface that is not open.
  public mutating func closeSurface(
    _ surface: SurfaceID
  ) throws(ProgramSessionError) -> ProgramSessionResponse {
    let index = try openIndex(of: surface)
    return respond(
      with: surfaces.close(at: index, keep: surfaces.entries[index].options.keep))
  }

  /// Closes `surface` as ``closeSurface(_:)`` does, keeping its `main` region or not as
  /// `keep` says. A surface closed with `keep` and adopted again goes on from its
  /// sequence and its `main` region.
  ///
  /// - Throws: ``ProgramSessionError/notRunning(_:)`` while the session is not running;
  ///   ``ProgramSessionError/surfaceClosed(_:)`` for a surface that is not open.
  public mutating func closeSurface(
    _ surface: SurfaceID, keep: Bool
  ) throws(ProgramSessionError) -> ProgramSessionResponse {
    let index = try openIndex(of: surface)
    return respond(with: surfaces.close(at: index, keep: keep))
  }

  // MARK: Frames

  /// Renders `view` on `surface`: a frame of the operations that turn the view last
  /// rendered into this one, or, while the surface has no credit, nothing yet, the view
  /// kept to go out with the next frame. A view that changes nothing sends nothing.
  ///
  /// - Throws: ``ProgramSessionError/view(_:)`` for a view in which two siblings derive
  ///   one id or a node is deeper than ``/TernWire/TSPProtocol/depthLimit`` levels (64,
  ///   the surface being the first and a region's root the second); nothing is sent, the
  ///   sequence is not spent and the last view stays;
  ///   ``ProgramSessionError/notRunning(_:)`` while the session is not running;
  ///   ``ProgramSessionError/surfaceClosed(_:)`` for a surface that is not open.
  public mutating func render(
    _ view: SurfaceRegions, on surface: SurfaceID
  ) throws(ProgramSessionError) -> ProgramSessionResponse {
    let index = try openIndex(of: surface)
    let frame: SurfaceTable.Outgoing?
    do throws(ReconciliationError) {
      frame = try surfaces.render(view, at: index, credits: credits)
    } catch {
      throw .view(error)
    }
    return respond(with: frame.map { [$0] } ?? [])
  }

  /// Sends `operations` on `surface` as they are, after the view's own, in the next
  /// frame: at once with credit, or once an `ack` returns it.
  ///
  /// - Throws: ``ProgramSessionError/notRunning(_:)`` while the session is not running;
  ///   ``ProgramSessionError/surfaceClosed(_:)`` for a surface that is not open.
  public mutating func send(
    _ operations: [FrameOperation], on surface: SurfaceID
  ) throws(ProgramSessionError) -> ProgramSessionResponse {
    let index = try openIndex(of: surface)
    return respond(
      with: surfaces.send(operations, at: index, credits: credits).map { [$0] } ?? [])
  }

  /// Moves the focus to `node`, or clears it when nil; a focus not yet sent is
  /// replaced.
  ///
  /// - Throws: ``ProgramSessionError/notRunning(_:)`` while the session is not running;
  ///   ``ProgramSessionError/surfaceClosed(_:)`` for a surface that is not open.
  public mutating func focus(
    _ node: String?, on surface: SurfaceID
  ) throws(ProgramSessionError) -> ProgramSessionResponse {
    let index = try openIndex(of: surface)
    return respond(
      with: surfaces.focus(node, at: index, credits: credits).map { [$0] } ?? [])
  }

  /// Scrolls `node` into view at `position`, in the next frame.
  ///
  /// - Throws: ``ProgramSessionError/notRunning(_:)`` while the session is not running;
  ///   ``ProgramSessionError/surfaceClosed(_:)`` for a surface that is not open.
  public mutating func reveal(
    _ node: String, at position: RevealPosition, on surface: SurfaceID
  ) throws(ProgramSessionError) -> ProgramSessionResponse {
    try send([.reveal(id: node, position: position)], on: surface)
  }

  /// Scrolls `node` by `amount`, in the next frame.
  ///
  /// - Throws: ``ProgramSessionError/notRunning(_:)`` while the session is not running;
  ///   ``ProgramSessionError/surfaceClosed(_:)`` for a surface that is not open.
  public mutating func scroll(
    _ node: String, by amount: ScrollAmount, on surface: SurfaceID
  ) throws(ProgramSessionError) -> ProgramSessionResponse {
    try send([.scroll(id: node, by: amount)], on: surface)
  }

  /// Settles `node`: it will not change again. In the next frame.
  ///
  /// - Throws: ``ProgramSessionError/notRunning(_:)`` while the session is not running;
  ///   ``ProgramSessionError/surfaceClosed(_:)`` for a surface that is not open.
  public mutating func settle(
    _ node: String, on surface: SurfaceID
  ) throws(ProgramSessionError) -> ProgramSessionResponse {
    try send([.settle(id: node)], on: surface)
  }

  /// Asks the terminal to stop drawing `surface` until ``resume(on:)``, in the next
  /// frame.
  ///
  /// - Throws: ``ProgramSessionError/notRunning(_:)`` while the session is not running;
  ///   ``ProgramSessionError/surfaceClosed(_:)`` for a surface that is not open.
  public mutating func suspend(
    on surface: SurfaceID
  ) throws(ProgramSessionError) -> ProgramSessionResponse {
    try send([.suspend], on: surface)
  }

  /// Asks the terminal to draw `surface` again, in the next frame.
  ///
  /// - Throws: ``ProgramSessionError/notRunning(_:)`` while the session is not running;
  ///   ``ProgramSessionError/surfaceClosed(_:)`` for a surface that is not open.
  public mutating func resume(
    on surface: SurfaceID
  ) throws(ProgramSessionError) -> ProgramSessionResponse {
    try send([.resume], on: surface)
  }

  /// Sets the stylesheet `name` of `surface` to `css`, or removes it when `css` is nil;
  /// an empty `css` is sent as it is, as the Rust SDK does. It goes out at once, credit
  /// or not.
  ///
  /// - Throws: ``ProgramSessionError/notRunning(_:)`` while the session is not running;
  ///   ``ProgramSessionError/surfaceClosed(_:)`` for a surface that is not open.
  public mutating func setStylesheet(
    _ name: String, to css: String?, on surface: SurfaceID
  ) throws(ProgramSessionError) -> ProgramSessionResponse {
    let index = try openIndex(of: surface)
    let sheet = Stylesheet(
      surface: surfaces.entries[index].name.wireID, name: name, css: css)
    writes.beginResponse()
    var response = ProgramSessionResponse()
    // A stylesheet holds no blob, so encoding it cannot fail.
    if let write = try? writes.write(
      .stylesheet(sheet), undo: .stylesheet, encoder: &encoder)
    {
      response.writes.append(write)
    }
    return response
  }

  // MARK: Helpers

  /// Refuses a call before the handshake lets surfaces and blobs through: the session
  /// must be assumed or answered.
  func requireRunning() throws(ProgramSessionError) {
    switch handshake.phase {
    case .assumed, .answered:
      break
    case .unstarted, .waiting, .notTern:
      throw .notRunning(handshake.phase)
    }
  }

  /// The index of the entry `surface` names, when the session runs and it is open.
  private func openIndex(of surface: SurfaceID) throws(ProgramSessionError) -> Int {
    try requireRunning()
    guard let index = surfaces.index(of: surface) else {
      throw .surfaceClosed(surface)
    }
    return index
  }

  /// The response whose writes are `messages`, each one write that its undo takes back.
  private mutating func respond(
    with messages: [SurfaceTable.Outgoing]
  ) -> ProgramSessionResponse {
    writes.beginResponse()
    var response = ProgramSessionResponse()
    for (message, undo) in messages {
      // An `o`, a frame or an `x` holds no blob, so encoding it cannot fail.
      if let write = try? writes.write(message, undo: undo, encoder: &encoder) {
        response.writes.append(write)
      }
    }
    return response
  }
}
