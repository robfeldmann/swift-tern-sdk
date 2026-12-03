/// What a SHA-256 implementation does: take in bytes in pieces, then give the digest.
protocol SHA256Backend: ~Copyable {
  /// The name of the implementation.
  static var name: String { get }

  /// A hash that has taken in no bytes.
  init()

  /// Takes in the next bytes of the message.
  mutating func update(_ bytes: Span<UInt8>)

  /// Takes in the next bytes of the message.
  mutating func update(_ bytes: [UInt8])

  /// The 32 bytes of the digest of every byte taken in, ending the hash.
  consuming func finish() -> [UInt8]
}

/// The SHA-256 function of FIPS 180-4. A blob's id is the lowercase hex SHA-256 of its
/// bytes (`Blob.id`); a blob that arrives in pieces is hashed with
/// ``update(_:)-(Span<UInt8>)`` and ``finish()``, without joining the pieces.
///
/// On Apple's platforms CryptoKit does the hashing; everywhere else, a Swift
/// implementation in this module does, so the wire builds on Linux, Windows and
/// WebAssembly and links nothing there. Both give the same digest.
///
/// The hasher is a value with one owner, so it is noncopyable: ``finish()`` consumes it,
/// and a hash cannot go on from a state that was already finished.
public struct SHA256Hasher: ~Copyable {
  /// The implementation that hashes.
  #if canImport(CryptoKit)
    typealias Backend = CryptoKitSHA256
  #else
    typealias Backend = SwiftSHA256
  #endif

  /// A SHA-256 digest: the 32 bytes a hash comes to.
  public struct Digest: Equatable, Hashable, Sendable {
    /// The digest's 32 bytes, most significant first.
    public let bytes: [UInt8]

    /// The digest's 64 lowercase hexadecimal digits, the form a blob's id takes in the
    /// protocol.
    public var hexadecimal: String {
      var text = ""
      text.reserveCapacity(64)
      for byte in bytes {
        text.unicodeScalars.append(Self.digit(byte >> 4))
        text.unicodeScalars.append(Self.digit(byte & 0x0F))
      }
      return text
    }

    /// The digest of `bytes`, which are 32.
    init(bytes: [UInt8]) {
      self.bytes = bytes
    }

    private static func digit(_ value: UInt8) -> Unicode.Scalar {
      Unicode.Scalar(value < 10 ? 48 + value : 87 + value)
    }
  }

  /// The name of the implementation that hashes: `CryptoKit` or `Swift`.
  static var backendName: String { Backend.name }

  /// The implementation that hashes.
  private var backend = Backend()

  /// A hasher that has taken in no bytes.
  public init() {}

  /// The digest of `bytes`.
  public static func hash(_ bytes: Span<UInt8>) -> Digest {
    var hasher = Self()
    hasher.update(bytes)
    return hasher.finish()
  }

  /// The digest of `bytes`; see ``hash(_:)-(Span<UInt8>)``.
  public static func hash(_ bytes: [UInt8]) -> Digest {
    var hasher = Self()
    hasher.update(bytes)
    return hasher.finish()
  }

  /// Takes in the next bytes of the message. Any split of a message into pieces gives
  /// the digest the whole message does.
  public mutating func update(_ bytes: Span<UInt8>) {
    backend.update(bytes)
  }

  /// Takes in the next bytes of the message; see ``update(_:)-(Span<UInt8>)``. An array
  /// is hashed where it lies, not copied.
  public mutating func update(_ bytes: [UInt8]) {
    backend.update(bytes)
  }

  /// The digest of every byte taken in, ending the hash.
  public consuming func finish() -> Digest {
    Digest(bytes: backend.finish())
  }
}

extension Blob {
  /// The blob's id, the lowercase hex SHA-256 of its bytes, computed on each call: one
  /// pass over the bytes, so keep the id of a large blob rather than ask again.
  public var id: String {
    Self.id(of: bytes)
  }

  /// The id of a blob of `bytes`: the lowercase hex SHA-256 of its bytes, 64 digits. A
  /// blob is sent without its id, since Tern hashes what arrives; the program names the
  /// blob by this id in an `image` node and the `blobs` query.
  public static func id(of bytes: Span<UInt8>) -> String {
    SHA256Hasher.hash(bytes).hexadecimal
  }

  /// The id of a blob of `bytes`; see ``id(of:)-(Span<UInt8>)``.
  public static func id(of bytes: [UInt8]) -> String {
    SHA256Hasher.hash(bytes).hexadecimal
  }
}
