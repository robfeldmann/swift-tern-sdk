import TernComputeBound
import Testing

@testable import TernWire

#if canImport(CryptoKit)
  import CryptoKit
#endif

/// The Swift SHA-256 and, where it exists, CryptoKit's: each held to the standard's
/// digests and to the other's, since `SHA256Hasher` runs one or the other by platform.
@Suite(.timeLimit(.minutes(1)))
struct SHA256BackendTests {
  /// An implementation of SHA-256 that `SHA256Hasher` may run.
  enum Implementation: CaseIterable, CustomTestStringConvertible, Sendable {
    case swift
    #if canImport(CryptoKit)
      case cryptoKit
    #endif

    var testDescription: String {
      switch self {
      case .swift: SwiftSHA256.name
      #if canImport(CryptoKit)
        case .cryptoKit: CryptoKitSHA256.name
      #endif
      }
    }

    private static func digest<Backend: SHA256Backend & ~Copyable>(
      _ backend: consuming Backend, _ pieces: [[UInt8]], _ asSpans: Bool
    ) -> [UInt8] {
      for piece in pieces {
        if asSpans {
          backend.update(piece.span)
        } else {
          backend.update(piece)
        }
      }
      return backend.finish()
    }

    /// The digest of `pieces` taken in one after another, as spans or as arrays.
    func digest(_ pieces: [[UInt8]], asSpans: Bool) -> [UInt8] {
      switch self {
      case .swift: Self.digest(SwiftSHA256(), pieces, asSpans)
      #if canImport(CryptoKit)
        case .cryptoKit: Self.digest(CryptoKitSHA256(), pieces, asSpans)
      #endif
      }
    }

    /// The digest of `bytes` in one piece, as a span and as an array, which must agree.
    func digest(_ bytes: [UInt8]) -> [UInt8] {
      let array = digest([bytes], asSpans: false)
      #expect(array == digest([bytes], asSpans: true), "\(self): \(bytes.count) bytes")
      return array
    }
  }

  /// A seeded source of the same numbers on every run (xorshift64*).
  struct Generator {
    var state: UInt64

    mutating func next() -> UInt64 {
      state ^= state >> 12
      state ^= state << 25
      state ^= state >> 27
      return state &* 2_685_821_657_736_338_717
    }

    mutating func below(_ limit: Int) -> Int {
      Int(next() % UInt64(limit))
    }

    mutating func bytes(_ count: Int) -> [UInt8] {
      (0..<count).map { _ in UInt8(truncatingIfNeeded: next() >> 32) }
    }
  }

  private static func hex(_ bytes: [UInt8]) -> String {
    SHA256Hasher.Digest(bytes: bytes).hexadecimal
  }

  @Test(.computeBound, arguments: Implementation.allCases)
  func `the standard's vectors hash to their digests`(implementation: Implementation) {
    let vectors: [(String, String)] = [
      ("", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
      ("abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
      (
        "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",
        "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
      ),
      (
        "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopq"
          + "klmnopqrlmnopqrsmnopqrstnopqrstu",
        "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1"
      ),
    ]
    for (text, digest) in vectors {
      #expect(Self.hex(implementation.digest(Array(text.utf8))) == digest, "\(text)")
    }
    #expect(
      Self.hex(
        implementation.digest([UInt8](repeating: UInt8(ascii: "a"), count: 1_000_000)))
        == "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
  }

  @Test(arguments: Implementation.allCases)
  func `each length from 0 to 130 bytes hashes to the digest shasum gave`(
    implementation: Implementation
  ) {
    for (count, digest) in SHA256Tests.digestsByLength.enumerated() {
      #expect(
        Self.hex(implementation.digest(SHA256Tests.message(count))) == digest,
        "\(implementation): \(count) bytes")
    }
  }

  @Test(.computeBound, arguments: Implementation.allCases)
  func `a message of up to four blocks cut in two anywhere hashes as it does whole`(
    implementation: Implementation
  ) {
    // The cuts are collected and judged once: `#expect` costs more than a digest in a
    // debug build. Every cut of every length to two blocks (0 to 130 bytes) takes each
    // place a cut may fall in a block and each place the padding may start or end a
    // block; the lengths each side of the third and fourth blocks' padding limit and
    // end (181 to 194, 245 to 260) add the same with more blocks behind the cut.
    var differing: [String] = []
    for count in Array(0...130) + Array(181...194) + Array(245...260) {
      let bytes = SHA256Tests.message(count)
      let whole = implementation.digest(bytes)
      for cut in 0...count {
        let pieces = [Array(bytes[..<cut]), Array(bytes[cut...])]
        for asSpans in [false, true]
        where implementation.digest(pieces, asSpans: asSpans) != whole {
          differing.append(
            "\(implementation): \(count) bytes cut at \(cut), asSpans \(asSpans)")
        }
      }
    }
    #expect(
      differing.isEmpty, "\(differing.count) differ, the first: \(differing.prefix(10))")
  }

  @Test(arguments: Implementation.allCases)
  func `a message cut in three around the block boundaries hashes as it does whole`(
    implementation: Implementation
  ) {
    let cuts = [
      0, 1, 2, 55, 56, 57, 62, 63, 64, 65, 119, 120, 127, 128, 129, 191, 192, 193,
    ]
    let bytes = SHA256Tests.message(200)
    let whole = implementation.digest(bytes)
    for first in cuts {
      for second in cuts where second >= first {
        let pieces = [
          Array(bytes[..<first]), Array(bytes[first..<second]), Array(bytes[second...]),
        ]
        #expect(
          implementation.digest(pieces, asSpans: true) == whole,
          "\(implementation): cut at \(first) and \(second)")
        #expect(
          implementation.digest(pieces, asSpans: false) == whole,
          "\(implementation): cut at \(first) and \(second)")
      }
    }
  }

  @Test(.computeBound, arguments: Implementation.allCases)
  func `random bytes in random pieces hash as they do whole`(
    implementation: Implementation
  ) {
    var generator = Generator(state: 0x9E37_79B9_7F4A_7C15)
    for round in 0..<200 {
      let bytes = generator.bytes(generator.below(1_500))
      var pieces: [[UInt8]] = []
      var start = 0
      while start < bytes.count {
        let end = min(bytes.count, start + generator.below(150))
        pieces.append(Array(bytes[start..<end]))
        start = end
      }
      #expect(
        implementation.digest(pieces, asSpans: round.isMultiple(of: 2))
          == implementation.digest(bytes),
        "\(implementation): round \(round)")
    }
  }

  @Test(.computeBound)
  func `the implementations agree on seeded random inputs of every small length`() {
    var generator = Generator(state: 0x2545_F491_4F6C_DD1D)
    for count in 0...700 {
      let bytes = generator.bytes(count)
      let swift = Implementation.swift.digest(bytes)
      #expect(swift.count == 32)
      for implementation in Implementation.allCases {
        #expect(
          implementation.digest(bytes) == swift, "\(implementation): \(count) bytes")
      }
      #expect(SHA256Hasher.hash(bytes).bytes == swift, "public API: \(count) bytes")
      #expect(SHA256Hasher.hash(bytes.span).bytes == swift, "public API: \(count) bytes")
    }
  }

  @Test(.computeBound)
  func `the public hasher and Blob id take the same bytes the Swift hash does`() {
    var generator = Generator(state: 0xDEAD_BEEF_CAFE_F00D)
    let bytes = generator.bytes(300_000)
    let swift = Implementation.swift.digest(bytes)

    #expect(SHA256Hasher.hash(bytes).bytes == swift)
    #expect(SHA256Hasher.hash(bytes.span).bytes == swift)
    #expect(Blob(bytes: bytes).id == Self.hex(swift))
    #expect(Blob.id(of: bytes.span) == Self.hex(swift))
  }

  #if canImport(CryptoKit)
    @Test(.computeBound)
    func `CryptoKit's own digest is the one both implementations give`() {
      var generator = Generator(state: 0x0123_4567_89AB_CDEF)
      for _ in 0..<100 {
        let bytes = generator.bytes(generator.below(5_000))
        let expected = Array(SHA256.hash(data: bytes))

        #expect(Implementation.swift.digest(bytes) == expected)
        #expect(Implementation.cryptoKit.digest(bytes) == expected)
      }
    }
  #endif

  #if canImport(CryptoKit)
    /// Which way a span reaches CryptoKit follows the SDK: in place where its CryptoKit
    /// takes a span, which only Xcode 27's does. The test names the SDK by SwiftUI's
    /// module version, 8 from Xcode 27 and 7 before it, and the source by CryptoKit's own,
    /// so a wrong number in either shows here.
    @Test
    func `a span reaches CryptoKit in place exactly where the SDK's CryptoKit takes one`()
    {
      #if canImport(SwiftUI, _version: 8)
        #expect(CryptoKitSHA256.spanPath == "in place")
      #else
        #expect(CryptoKitSHA256.spanPath == "in pieces")
      #endif
    }

    @Test(
      .computeBound, arguments: [0, 1, 63, 64, 65_535, 65_536, 65_537, 131_072, 200_001])
    func `a span taken in 64 KiB pieces hashes as it does in place`(count: Int) {
      var generator = Generator(state: UInt64(count) &+ 0x51ED_2701)
      let bytes = generator.bytes(count)
      var pieces = CryptoKitSHA256()
      pieces.updateInPieces(bytes.span)
      var direct = CryptoKitSHA256()
      direct.update(bytes.span)
      var array = CryptoKitSHA256()
      array.update(bytes)

      let expected = Implementation.swift.digest(bytes)
      #expect(pieces.finish() == expected)
      #expect(direct.finish() == expected)
      #expect(array.finish() == expected)
    }
  #endif

  /// Apple's platforms hash with CryptoKit and every other platform with Swift. The
  /// condition is `canImport(Darwin)`, not the one the source tests, so a wrong
  /// condition there cannot hide itself here.
  @Test
  func `the public hasher runs CryptoKit on Apple's platforms and Swift elsewhere`() {
    #if canImport(Darwin)
      #expect(SHA256Hasher.backendName == "CryptoKit")
    #else
      #expect(SHA256Hasher.backendName == "Swift")
    #endif
  }

  @Test
  func `the last block holds the message's length in bits across all 64`() {
    let last = { (length: UInt64) in
      Array(SwiftSHA256.finalBlocks(pending: [UInt8]().span, length: length).suffix(8))
    }

    #expect(last(0) == [0, 0, 0, 0, 0, 0, 0, 0])
    #expect(last(1) == [0, 0, 0, 0, 0, 0, 0, 8])
    // 2^29 bytes are 2^32 bits: the first bit past a 32-bit counter.
    #expect(last(1 << 29) == [0, 0, 0, 1, 0, 0, 0, 0])
    // 2^35 + 5 bytes are 2^38 + 40 bits.
    #expect(last(1 << 35 | 5) == [0, 0, 0, 0x40, 0, 0, 0, 0x28])
    #expect(last(UInt64.max) == [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xF8])
  }

  @Test
  func `a message of 56 bytes or more ends in a second block`() {
    let pending = SHA256Tests.message(63)
    let short = SwiftSHA256.finalBlocks(
      pending: pending.span.extracting(0..<55), length: 55)
    let long = SwiftSHA256.finalBlocks(
      pending: pending.span.extracting(0..<56), length: 56)

    #expect(short.count == 64)
    #expect(long.count == 128)
    #expect(short[55] == 0x80)
    #expect(long[56] == 0x80)
    #expect(long[120...] == [0, 0, 0, 0, 0, 0, 0x01, 0xC0])
  }
}
