public import TernWire

extension ProgramSession {
  /// Offers `blob`: its id, the lowercase hex SHA-256 of its bytes that `image` nodes
  /// name, and its `b` write, unless this session sent the same bytes before, which
  /// takes no write. A refused write is forgotten, so the bytes go out again when they
  /// are offered again.
  ///
  /// - Throws: ``ProgramSessionError/notRunning(_:)`` before the `hello` reply (unless
  ///   the session assumes the terminal's capabilities) and after a session that is not
  ///   Tern; ``ProgramSessionError/encoding(_:)`` for a blob over
  ///   ``TSPProtocol/blobLimit``. A refused call changes nothing.
  public mutating func offer(
    _ blob: Blob
  ) throws(ProgramSessionError) -> (id: String, response: ProgramSessionResponse) {
    try requireRunning()
    let id = blob.id
    guard !blobs.sent.contains(id) else {
      writes.beginResponse()
      return (id, ProgramSessionResponse())
    }
    // An oversized blob is refused before the earlier response's writes stop being
    // refusable, so the call changes nothing.
    let earlier = writes.latest
    writes.beginResponse()
    let write: ProgramSessionWrite
    do {
      write = try writes.write(.blob(blob), undo: .blob(id), encoder: &encoder)
    } catch {
      writes.latest = earlier
      throw .encoding(error)
    }
    blobs.sent.insert(id)
    return (id, ProgramSessionResponse(writes: [write]))
  }

  /// Asks which of `ids` the terminal holds: the `blobs` query, and the wait
  /// ``ProgramSessionWait/Reason/blobsReply``. The answer arrives as a
  /// ``ProgramSessionInput/blobs(_:)`` input, or as unanswered once the wait runs out
  /// (or the terminal refuses the query's write). A reply names no query: it answers the
  /// oldest query the terminal has not answered, so one that comes after its query's
  /// wait ran out is dropped, and the next query gets its own reply.
  ///
  /// - Throws: ``ProgramSessionError/blobsQueryPending`` while an earlier query waits;
  ///   ``ProgramSessionError/notRunning(_:)`` as ``offer(_:)`` does. A refused call
  ///   changes nothing.
  public mutating func askForBlobs(
    _ ids: [String]
  ) throws(ProgramSessionError) -> ProgramSessionResponse {
    try requireRunning()
    guard !blobs.isAsking else {
      throw .blobsQueryPending
    }
    writes.beginResponse()
    let write: ProgramSessionWrite
    do {
      write = try writes.write(
        .query(.blobs(BlobsQuery(ids: ids))), undo: .blobsQuery, encoder: &encoder)
    } catch {
      // A query holds no blob, so encoding it cannot fail.
      throw .encoding(error)
    }
    blobs.ask(ids)
    return ProgramSessionResponse(
      writes: [write],
      waits: [ProgramSessionWait(reason: .blobsReply, duration: Self.blobsTimeout)])
  }

  /// Refuses a call before the handshake lets surfaces and blobs through.
  private func requireRunning() throws(ProgramSessionError) {
    switch handshake.phase {
    case .assumed, .answered:
      break
    case .unstarted, .waiting, .notTern:
      throw .notRunning(handshake.phase)
    }
  }
}
