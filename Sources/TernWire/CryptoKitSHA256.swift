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

    /// The most bytes of a span copied at once on a toolchain whose CryptoKit takes no
    /// span, which is a sixteenth of what a blob can hold.
    private static let chunk = 64 * 1_024

    /// CryptoKit's running hash.
    private var hasher = SHA256()

    /// A hash that has taken in no bytes.
    init() {}

    /// Takes in the next bytes of the message.
    ///
    /// Swift 6.4's CryptoKit takes the span as it is. Swift 6.3's takes only an unsafe
    /// buffer or a `DataProtocol` value, and a span is neither, so the bytes go through
    /// an array of at most 64 KiB, reused, rather than the whole input copied at once.
    mutating func update(_ bytes: Span<UInt8>) {
      #if compiler(>=6.4)
        hasher.update(bytes: bytes.bytes)
      #else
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
      #endif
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
