/// What a terminal's bytes say once the protocol's messages and DA1 answers are taken
/// out: the bytes ``/TernWire/TerminalStreamDecoder`` passes through, read as keys and
/// clipboard packets.
public enum TerminalInput: Hashable, Sendable {
  /// A clipboard packet.
  case clipboard(ClipboardPacket)
  /// A key, or a paste.
  case key(Key)
}

/// A clipboard packet (`OSC 5522`) a terminal sent, as it came: no SDK reads it further.
public struct ClipboardPacket: Hashable, Sendable {
  /// The bytes after `5522;` and before the packet's terminator (ST or BEL).
  public var payload: [UInt8]

  /// A packet of `payload`.
  public init(payload: [UInt8]) {
    self.payload = payload
  }
}
