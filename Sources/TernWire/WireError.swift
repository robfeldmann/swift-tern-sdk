/// Why a message's body could not be read: it is not JSON, not base64, or not the shape
/// its verb takes.
///
/// A terminal answers such a message with an `error` event whose `msg` names the verb and
/// this reason, as in `malformed f body: …`.
public enum WireError: Error, Equatable, Sendable {
  /// A blob's body (`b`) is not standard base64 with `=` padding and no line breaks.
  case invalidBase64
  /// The body is not JSON: what is wrong, and the byte offset in the body where it was
  /// found.
  case invalidJSON(reason: String, offset: Int)
  /// The body is JSON, but `field` is absent or does not hold what the protocol puts
  /// there; `expected` says what that is (`a string`, `5 elements`).
  case malformed(field: String, expected: String)
  /// A frame operation's name is not one this package knows.
  case unknownOperation(String)
}

extension WireError: CustomStringConvertible {
  /// The reason as an `error` event's `msg` carries it.
  public var description: String {
    switch self {
    case .invalidBase64:
      "invalid base64"
    case .invalidJSON(let reason, let offset):
      "\(reason) at byte \(offset)"
    case .malformed(let field, let expected):
      "\(field): expected \(expected)"
    case .unknownOperation(let name):
      "unknown op \(name)"
    }
  }
}
