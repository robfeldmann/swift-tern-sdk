public import TernCore
public import TernWire

/// A program's side of a session with one terminal whose surfaces draw pages: a
/// ``/TernCore/ProgramSession`` that keeps, for each surface it rendered a page on, that
/// page's handlers, and gives back each event a handler answers as the program's
/// `Action`.
///
/// It does no I/O and keeps no clock, as ``/TernCore/ProgramSession`` does not: each call
/// returns what to write, what the terminal said and what to wait for, and its owner
/// writes, reads and times as that type's documentation says. Its action type is written
/// where it is made (`PageSession<AppAction>(configuration)`), never taken from a page.
///
/// A surface whose page changed is marked with ``markStale(_:)``; its owner takes the
/// marks with ``takeStaleSurfaces()`` and renders those surfaces again.
public struct PageSession<Action>: ~Copyable {
  /// The session under the pages, for what it knows: its phase, the terminal's
  /// capabilities, its waits and which surfaces are open or blocked.
  public private(set) var program: ProgramSession
  /// The handlers of the page each surface last rendered, by surface. A surface's id
  /// names one opening, so a closed surface's handlers never answer an event; they are
  /// dropped once its close can no longer be refused.
  private var tables: [SurfaceID: Handlers<Action>] = [:]
  /// The surfaces marked as needing a render, in the order they were first marked; a
  /// closed one stays only while its close can still be refused.
  private var marks: [SurfaceID] = []
  /// The surface the latest call closed, whose `x` the terminal may still refuse and so
  /// open it again with its page.
  private var closing: SurfaceID?

  /// The open surfaces marked as needing a render, in the order they were first marked.
  public var staleSurfaces: [SurfaceID] {
    marks.filter { program.isOpen($0) }
  }

  /// A session that has sent nothing: ``start()`` sends its `hello` query.
  public init(_ configuration: SessionConfiguration) {
    program = ProgramSession(configuration)
  }

  // MARK: Pages

  /// Renders `page` on `surface`, as ``/TernCore/ProgramSession/render(_:on:)`` renders
  /// its regions, and keeps its handlers in place of the last page's: the events the
  /// terminal reports on the surface from here are answered by this page's handlers. The
  /// surface is no longer stale.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/render(_:on:)`` throws; nothing is sent,
  ///   and the last page's handlers stay, as its view does, and so does a stale mark.
  public mutating func render(
    _ page: Page<Action>, on surface: SurfaceID
  ) throws(ProgramSessionError) -> PageSessionResponse<Action> {
    let rendering = page.render()
    let response = try program.render(rendering.regions, on: surface)
    tables[surface] = rendering.handlers
    marks.removeAll { $0 == surface }
    return finish(response)
  }

  /// Marks `surface` as needing a render, because what its page shows changed. A surface
  /// that is not open is not marked, and one marked already keeps its place.
  public mutating func markStale(_ surface: SurfaceID) {
    guard program.isOpen(surface), !marks.contains(surface) else {
      return
    }
    marks.append(surface)
  }

  /// The open surfaces marked as needing a render, in the order they were first marked,
  /// and no mark left on them.
  public mutating func takeStaleSurfaces() -> [SurfaceID] {
    let stale = staleSurfaces
    if !stale.isEmpty {
      marks = marks.filter { !program.isOpen($0) }
    }
    return stale
  }

  // MARK: Reading the terminal

  /// Reads `bytes` the terminal wrote, as
  /// ``/TernCore/ProgramSession/read(_:)-(Span<UInt8>)`` does, each event a handler of
  /// its surface's page answers given back as that handler's action.
  public mutating func read(_ bytes: Span<UInt8>) -> PageSessionResponse<Action> {
    finish(program.read(bytes))
  }

  /// Reads `bytes` the terminal wrote; see ``read(_:)-(Span<UInt8>)``.
  public mutating func read(_ bytes: [UInt8]) -> PageSessionResponse<Action> {
    finish(program.read(bytes))
  }

  /// The DA1 its owner sent was answered, as
  /// ``/TernCore/ProgramSession/deviceAttributesAnswered()`` says.
  public mutating func deviceAttributesAnswered() -> PageSessionResponse<Action> {
    finish(program.deviceAttributesAnswered())
  }

  /// The wait for `reason` ran out, as ``/TernCore/ProgramSession/timeOut(_:)`` says.
  public mutating func timeOut(
    _ reason: ProgramSessionWait.Reason
  ) -> PageSessionResponse<Action> {
    finish(program.timeOut(reason))
  }

  /// The terminal refused the write `write` of the latest response, as
  /// ``/TernCore/ProgramSession/writeRefused(_:)`` says. A surface whose `x` was refused
  /// is open again with its page's handlers and its mark; one whose `o` was refused is
  /// closed.
  public mutating func writeRefused(
    _ write: ProgramSessionWrite.ID
  ) -> PageSessionResponse<Action> {
    let response = resolve(program.writeRefused(write))
    dropClosed()
    return response
  }

  // MARK: Starting and closing

  /// Starts the session, as ``/TernCore/ProgramSession/start()`` does. Once started it
  /// does nothing, so a close written before it can still be refused after it.
  public mutating func start() -> PageSessionResponse<Action> {
    guard program.phase == .unstarted else {
      return resolve(program.start())
    }
    return finish(program.start())
  }

  /// Ends the session, as ``/TernCore/ProgramSession/close()`` does; what the terminal
  /// still said comes back unanswered, for no surface is left to answer it.
  public consuming func close() -> PageSessionResponse<Action> {
    let response = program.close()
    return PageSessionResponse(
      writes: response.writes, inputs: response.inputs.map { .input($0) },
      waits: response.waits)
  }

  /// Opens a surface, as ``/TernCore/ProgramSession/openSurface(_:)`` does. A surface
  /// that adopts one closed with `keep` answers no event on the `main` region it goes on
  /// from until a page is rendered on it: the closed surface's handlers are not carried
  /// over.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/openSurface(_:)`` throws.
  public mutating func openSurface(
    _ options: SurfaceOptions = SurfaceOptions()
  ) throws(ProgramSessionError) -> (SurfaceID, PageSessionResponse<Action>) {
    let (surface, response) = try program.openSurface(options)
    return (surface, finish(response))
  }

  /// Closes `surface` with its own ``/TernCore/ProgramSession/SurfaceOptions/keep``, as
  /// ``/TernCore/ProgramSession/closeSurface(_:)`` does. Its handlers answer nothing and
  /// it is not stale from here, unless the terminal refuses the `x`.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/closeSurface(_:)`` throws.
  public mutating func closeSurface(
    _ surface: SurfaceID
  ) throws(ProgramSessionError) -> PageSessionResponse<Action> {
    let response = try program.closeSurface(surface)
    return finish(response, closing: surface)
  }

  /// Closes `surface`, keeping its `main` region or not as `keep` says, as
  /// ``/TernCore/ProgramSession/closeSurface(_:keep:)`` does. Its handlers answer nothing
  /// and it is not stale from here, unless the terminal refuses the `x`.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/closeSurface(_:keep:)`` throws.
  public mutating func closeSurface(
    _ surface: SurfaceID, keep: Bool
  ) throws(ProgramSessionError) -> PageSessionResponse<Action> {
    let response = try program.closeSurface(surface, keep: keep)
    return finish(response, closing: surface)
  }

  // MARK: Frames and blobs

  /// Sends `operations` on `surface` after the view's own, as
  /// ``/TernCore/ProgramSession/send(_:on:)`` does.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/send(_:on:)`` throws.
  public mutating func send(
    _ operations: [FrameOperation], on surface: SurfaceID
  ) throws(ProgramSessionError) -> PageSessionResponse<Action> {
    finish(try program.send(operations, on: surface))
  }

  /// Moves the focus to `node`, or clears it when nil, as
  /// ``/TernCore/ProgramSession/focus(_:on:)`` does.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/focus(_:on:)`` throws.
  public mutating func focus(
    _ node: String?, on surface: SurfaceID
  ) throws(ProgramSessionError) -> PageSessionResponse<Action> {
    finish(try program.focus(node, on: surface))
  }

  /// Scrolls `node` into view at `position`, as
  /// ``/TernCore/ProgramSession/reveal(_:at:on:)`` does.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/reveal(_:at:on:)`` throws.
  public mutating func reveal(
    _ node: String, at position: RevealPosition, on surface: SurfaceID
  ) throws(ProgramSessionError) -> PageSessionResponse<Action> {
    finish(try program.reveal(node, at: position, on: surface))
  }

  /// Scrolls `node` by `amount`, as ``/TernCore/ProgramSession/scroll(_:by:on:)`` does.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/scroll(_:by:on:)`` throws.
  public mutating func scroll(
    _ node: String, by amount: ScrollAmount, on surface: SurfaceID
  ) throws(ProgramSessionError) -> PageSessionResponse<Action> {
    finish(try program.scroll(node, by: amount, on: surface))
  }

  /// Settles `node`, as ``/TernCore/ProgramSession/settle(_:on:)`` does.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/settle(_:on:)`` throws.
  public mutating func settle(
    _ node: String, on surface: SurfaceID
  ) throws(ProgramSessionError) -> PageSessionResponse<Action> {
    finish(try program.settle(node, on: surface))
  }

  /// Asks the terminal to stop drawing `surface`, as
  /// ``/TernCore/ProgramSession/suspend(on:)`` does.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/suspend(on:)`` throws.
  public mutating func suspend(
    on surface: SurfaceID
  ) throws(ProgramSessionError) -> PageSessionResponse<Action> {
    finish(try program.suspend(on: surface))
  }

  /// Asks the terminal to draw `surface` again, as
  /// ``/TernCore/ProgramSession/resume(on:)`` does.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/resume(on:)`` throws.
  public mutating func resume(
    on surface: SurfaceID
  ) throws(ProgramSessionError) -> PageSessionResponse<Action> {
    finish(try program.resume(on: surface))
  }

  /// Sets the stylesheet `name` of `surface` to `css`, or removes it when `css` is nil,
  /// as ``/TernCore/ProgramSession/setStylesheet(_:to:on:)`` does.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/setStylesheet(_:to:on:)`` throws.
  public mutating func setStylesheet(
    _ name: String, to css: String?, on surface: SurfaceID
  ) throws(ProgramSessionError) -> PageSessionResponse<Action> {
    finish(try program.setStylesheet(name, to: css, on: surface))
  }

  /// Offers `blob`, as ``/TernCore/ProgramSession/offer(_:)`` does.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/offer(_:)`` throws.
  public mutating func offer(
    _ blob: Blob
  ) throws(ProgramSessionError) -> (id: String, response: PageSessionResponse<Action>) {
    let (id, response) = try program.offer(blob)
    return (id, finish(response))
  }

  /// Asks which of `ids` the terminal holds, as
  /// ``/TernCore/ProgramSession/askForBlobs(_:)`` does.
  ///
  /// - Throws: what ``/TernCore/ProgramSession/askForBlobs(_:)`` throws.
  public mutating func askForBlobs(
    _ ids: [String]
  ) throws(ProgramSessionError) -> PageSessionResponse<Action> {
    finish(try program.askForBlobs(ids))
  }

  // MARK: Helpers

  /// `response`, the answer to a call that began a new response, resolved. The close
  /// of an earlier response can no longer be refused, so every closed surface but
  /// `closing`, the one this call closed, drops its handlers and its mark.
  private mutating func finish(
    _ response: ProgramSessionResponse, closing: SurfaceID? = nil
  ) -> PageSessionResponse<Action> {
    let resolved = resolve(response)
    self.closing = closing
    dropClosed()
    return resolved
  }

  /// `response`, each event a handler of its surface's page answers turned into the
  /// handler's action, or the closure it runs.
  private func resolve(_ response: ProgramSessionResponse) -> PageSessionResponse<Action>
  {
    PageSessionResponse(
      writes: response.writes,
      inputs: response.inputs.map { input in
        guard case .event(let event) = input, let surface = event.surface,
          let outcome = tables[surface]?.outcome(for: event)
        else {
          return .input(input)
        }
        switch outcome {
        case .send(let action): return .action(action, from: event)
        case .run(let body): return .closure(body, from: event)
        }
      },
      waits: response.waits)
  }

  /// Drops the handlers and the marks of the closed surfaces whose close can no longer
  /// be refused: all but ``closing``.
  private mutating func dropClosed() {
    for surface in tables.keys where isClosedForGood(surface) {
      tables[surface] = nil
    }
    if marks.contains(where: { isClosedForGood($0) }) {
      marks = marks.filter { !isClosedForGood($0) }
    }
  }

  /// Whether `surface` is closed and its close can no longer be refused.
  private func isClosedForGood(_ surface: SurfaceID) -> Bool {
    surface != closing && !program.isOpen(surface)
  }
}

/// What a ``PageSession`` gives back for each thing it is told: a
/// ``/TernCore/ProgramSessionResponse`` whose events a handler answered are its actions.
public struct PageSessionResponse<Action> {
  /// What to write to the terminal, in order, each one write.
  public var writes: [ProgramSessionWrite]
  /// What the terminal said, in order: the actions of the events a handler answered,
  /// and every other input as the program's session gave it.
  public var inputs: [PageSessionInput<Action>]
  /// The waits to start, or start again, each with how long.
  public var waits: [ProgramSessionWait]

  /// The writes' bytes, one after another.
  public var bytes: [UInt8] { writes.flatMap(\.bytes) }
}

/// Something the terminal said, to a program whose surfaces draw pages.
public enum PageSessionInput<Action> {
  /// The action a handler of the event's surface's page gives for `event`, which the
  /// handler took.
  case action(Action, from: RoutedEvent)
  /// The closure a handler of the event's surface's page runs for `event`, with what the
  /// event carries bound, which the handler took. The session's owner calls it, once,
  /// in its turn among the inputs: the session never does.
  case closure(() -> Void, from: RoutedEvent)
  /// Everything else, as ``/TernCore/ProgramSession`` gives it: the events no handler
  /// takes (on a node with none for it, an unknown node, a closed surface or none),
  /// bytes, blobs answers, capabilities, DA1 answers, failures, the handshake's end and
  /// surfaces gone.
  case input(ProgramSessionInput)
}
