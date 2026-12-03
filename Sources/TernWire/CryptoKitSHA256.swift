// The one file of `TernWire` that imports a module, and only where the module exists:
// `ImportBoundaryTests` allows `CryptoKit` here and nowhere else. Keep this file to the
// hasher, so nothing else leans on what the import makes visible.
#if canImport(CryptoKit)
  import CryptoKit

  /// SHA-256 by CryptoKit, the hash `SHA256Hasher` runs on Apple's platforms, where it
  /// is several times faster than the Swift one: the processor's own instructions do it.
  struct CryptoKitSHA256: SHA256Backend, ~Copyable {
    /// The name of the implementation.
    static let name = "CryptoKit"

    /// How a span reaches CryptoKit: `in place` where CryptoKit takes a span, `in pieces`
    /// where it does not.
    static let spanPath: String = {
      #if canImport(CryptoKit, _version: 383)
        "in place"
      #else
        "in pieces"
      #endif
    }()

    /// The most bytes of a span copied at once on an SDK whose CryptoKit takes no span,
    /// which is a sixteenth of what a blob can hold.
    private static let chunk = 64 * 1_024

    /// CryptoKit's running hash.
    private var hasher = SHA256()

    /// A hash that has taken in no bytes.
    init() {}

    /// Takes in the next bytes of the message.
    ///
    /// An SDK whose CryptoKit is at least version 383 (Xcode 27, which added
    /// `update(bytes:)` taking a `RawSpan`; Xcode 26's carries 324) takes the span as it
    /// is. The module's version says what the SDK has, where the compiler's does not: a
    /// Swift 6.4 compiler can build against Xcode 26's SDK. Any other CryptoKit takes
    /// only an unsafe buffer or a `DataProtocol` value, and a span is neither, so the
    /// bytes go through ``updateInPieces(_:)``.
    mutating func update(_ bytes: Span<UInt8>) {
      #if canImport(CryptoKit, _version: 383)
        hasher.update(bytes: bytes.bytes)
      #else
        updateInPieces(bytes)
      #endif
    }

    /// Takes in the next bytes of the message by copying them, at most 64 KiB at a time,
    /// into an array that serves the pieces of this call and is allocated by it, rather
    /// than copying the whole input at once. It is compiled with every SDK so that a test
    /// holds it to the in-place path where both exist.
    mutating func updateInPieces(_ bytes: Span<UInt8>) {
      var piece: [UInt8] = []
      piece.reserveCapacity(min(bytes.count, Self.chunk))
      var offset = 0
      while offset < bytes.count {
        let end = min(offset + Self.chunk, bytes.count)
        piece.removeAll(keepingCapacity: true)
        piece.append(copying: bytes.extracting(offset..<end))
        hasher.update(data: piece)
        offset = end
      }
    }

    /// Takes in the next bytes of the message, which CryptoKit reads in place.
    mutating func update(_ bytes: [UInt8]) {
      hasher.update(data: bytes)
    }

    /// The 32 bytes of the digest of every byte taken in, ending the hash.
    consuming func finish() -> [UInt8] {
      Array(hasher.finalize())
    }
  }
#endif
