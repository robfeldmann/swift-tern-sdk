public import TernWire

/// Why a session refused a call. A refused call changes nothing and sends nothing.
public enum ProgramSessionError: Error, Equatable {
  /// A `blobs` query already waits for its reply.
  case blobsQueryPending
  /// A message could not be encoded: a blob over ``/TernWire/TSPProtocol/blobLimit``.
  case encoding(ProgramEncodingError)
  /// The session is not started, waits for the `hello` reply, or is not Tern.
  case notRunning(ProgramSession.Phase)
  /// A surface of this session is open under the id.
  case surfaceAlreadyOpen(String)
  /// The surface is closed or gone, or not this session's.
  case surfaceClosed(ProgramSession.SurfaceID)
  /// The view was refused: two siblings derive one id, or a node is deeper than a
  /// surface may hold.
  case view(ReconciliationError)
}
