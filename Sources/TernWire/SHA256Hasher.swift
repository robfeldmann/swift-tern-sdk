/// The SHA-256 function of FIPS 180-4, written out here so the wire needs no hashing
/// library and builds wherever Swift does. A blob's id is the lowercase hex SHA-256 of
/// its bytes (`Blob.id`); a blob that arrives in pieces is hashed with
/// ``update(_:)-(Span<UInt8>)`` and ``finish()``, without joining the pieces.
///
/// The hasher is a value with one owner, so it is noncopyable: ``finish()`` consumes it,
/// and a hash cannot go on from a state that was already finished.
public struct SHA256Hasher: ~Copyable {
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
    fileprivate init(bytes: [UInt8]) {
      self.bytes = bytes
    }

    private static func digit(_ value: UInt8) -> Unicode.Scalar {
      Unicode.Scalar(value < 10 ? 48 + value : 87 + value)
    }
  }

  /// The round constants: the first 32 bits of the fractional parts of the cube roots of
  /// the first 64 primes.
  private static let constants: InlineArray<64, UInt32> = [
    0x428A_2F98, 0x7137_4491, 0xB5C0_FBCF, 0xE9B5_DBA5, 0x3956_C25B, 0x59F1_11F1,
    0x923F_82A4, 0xAB1C_5ED5, 0xD807_AA98, 0x1283_5B01, 0x2431_85BE, 0x550C_7DC3,
    0x72BE_5D74, 0x80DE_B1FE, 0x9BDC_06A7, 0xC19B_F174, 0xE49B_69C1, 0xEFBE_4786,
    0x0FC1_9DC6, 0x240C_A1CC, 0x2DE9_2C6F, 0x4A74_84AA, 0x5CB0_A9DC, 0x76F9_88DA,
    0x983E_5152, 0xA831_C66D, 0xB003_27C8, 0xBF59_7FC7, 0xC6E0_0BF3, 0xD5A7_9147,
    0x06CA_6351, 0x1429_2967, 0x27B7_0A85, 0x2E1B_2138, 0x4D2C_6DFC, 0x5338_0D13,
    0x650A_7354, 0x766A_0ABB, 0x81C2_C92E, 0x9272_2C85, 0xA2BF_E8A1, 0xA81A_664B,
    0xC24B_8B70, 0xC76C_51A3, 0xD192_E819, 0xD699_0624, 0xF40E_3585, 0x106A_A070,
    0x19A4_C116, 0x1E37_6C08, 0x2748_774C, 0x34B0_BCB5, 0x391C_0CB3, 0x4ED8_AA4A,
    0x5B9C_CA4F, 0x682E_6FF3, 0x748F_82EE, 0x78A5_636F, 0x84C8_7814, 0x8CC7_0208,
    0x90BE_FFFA, 0xA450_6CEB, 0xBEF9_A3F7, 0xC671_78F2,
  ]

  /// The eight words of the running hash.
  private var state: InlineArray<8, UInt32> = [
    0x6A09_E667, 0xBB67_AE85, 0x3C6E_F372, 0xA54F_F53A,
    0x510E_527F, 0x9B05_688C, 0x1F83_D9AB, 0x5BE0_CD19,
  ]
  /// The bytes of the last, unfinished block; the first `pendingCount` hold input.
  private var pending = InlineArray<64, UInt8>(repeating: 0)
  /// How many bytes of `pending` hold input, fewer than 64.
  private var pendingCount = 0
  /// How many bytes have been taken in, modulo 2⁶⁴.
  private var length: UInt64 = 0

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
    hash(bytes.span)
  }

  /// The last one or two 64-byte blocks of a message: the `pending` bytes that did not
  /// fill a block, a `1` bit, zeros, and the message's `length` in bits as 64 bits, most
  /// significant byte first (FIPS 180-4, section 5.1.1).
  ///
  /// - Parameters:
  ///   - pending: The message's last bytes, fewer than 64.
  ///   - length: How many bytes the whole message holds, modulo 2⁶⁴.
  static func finalBlocks(pending: Span<UInt8>, length: UInt64) -> [UInt8] {
    let size = pending.count < 56 ? 64 : 128
    var blocks = [UInt8](repeating: 0, count: size)
    for index in 0..<pending.count {
      blocks[index] = pending[index]
    }
    blocks[pending.count] = 0x80
    let bits = length &<< 3
    for index in 0..<8 {
      blocks[size - 8 + index] = UInt8(
        truncatingIfNeeded: bits &>> UInt64(56 - 8 * index))
    }
    return blocks
  }

  private static func rotateRight(_ value: UInt32, _ count: UInt32) -> UInt32 {
    (value &>> count) | (value &<< (32 &- count))
  }

  /// Mixes the 64 bytes of `block` from `offset` into `state`.
  private static func compress(
    _ state: inout InlineArray<8, UInt32>, _ block: Span<UInt8>, at offset: Int
  ) {
    var schedule = InlineArray<64, UInt32>(repeating: 0)
    for index in 0..<16 {
      let start = offset + 4 * index
      schedule[index] =
        UInt32(block[start]) &<< 24 | UInt32(block[start + 1]) &<< 16
        | UInt32(block[start + 2]) &<< 8 | UInt32(block[start + 3])
    }
    for index in 16..<64 {
      let first = schedule[index - 15]
      let second = schedule[index - 2]
      let small0 = rotateRight(first, 7) ^ rotateRight(first, 18) ^ (first &>> 3)
      let small1 = rotateRight(second, 17) ^ rotateRight(second, 19) ^ (second &>> 10)
      schedule[index] = schedule[index - 16] &+ small0 &+ schedule[index - 7] &+ small1
    }

    var a = state[0]
    var b = state[1]
    var c = state[2]
    var d = state[3]
    var e = state[4]
    var f = state[5]
    var g = state[6]
    var h = state[7]
    for index in 0..<64 {
      let big1 = rotateRight(e, 6) ^ rotateRight(e, 11) ^ rotateRight(e, 25)
      let choice = (e & f) ^ (~e & g)
      let first = h &+ big1 &+ choice &+ constants[index] &+ schedule[index]
      let big0 = rotateRight(a, 2) ^ rotateRight(a, 13) ^ rotateRight(a, 22)
      let majority = (a & b) ^ (a & c) ^ (b & c)
      let second = big0 &+ majority
      h = g
      g = f
      f = e
      e = d &+ first
      d = c
      c = b
      b = a
      a = first &+ second
    }
    state[0] &+= a
    state[1] &+= b
    state[2] &+= c
    state[3] &+= d
    state[4] &+= e
    state[5] &+= f
    state[6] &+= g
    state[7] &+= h
  }

  /// Takes in the next bytes of the message. Any split of a message into pieces gives
  /// the digest the whole message does.
  public mutating func update(_ bytes: Span<UInt8>) {
    let count = bytes.count
    length &+= UInt64(truncatingIfNeeded: count)
    var offset = 0
    if pendingCount > 0 {
      let taken = min(64 - pendingCount, count)
      for index in 0..<taken {
        pending[pendingCount + index] = bytes[index]
      }
      pendingCount += taken
      offset = taken
      guard pendingCount == 64 else {
        return
      }
      Self.compress(&state, pending.span, at: 0)
      pendingCount = 0
    }
    while count - offset >= 64 {
      Self.compress(&state, bytes, at: offset)
      offset += 64
    }
    while offset < count {
      pending[pendingCount] = bytes[offset]
      pendingCount += 1
      offset += 1
    }
  }

  /// Takes in the next bytes of the message; see ``update(_:)-(Span<UInt8>)``.
  public mutating func update(_ bytes: [UInt8]) {
    update(bytes.span)
  }

  /// The digest of every byte taken in, ending the hash.
  public consuming func finish() -> Digest {
    let blocks = Self.finalBlocks(
      pending: pending.span.extracting(0..<pendingCount), length: length)
    let tail = blocks.span
    for offset in stride(from: 0, to: tail.count, by: 64) {
      Self.compress(&state, tail, at: offset)
    }

    var bytes: [UInt8] = []
    bytes.reserveCapacity(32)
    for index in 0..<8 {
      let word = state[index]
      bytes.append(UInt8(truncatingIfNeeded: word &>> 24))
      bytes.append(UInt8(truncatingIfNeeded: word &>> 16))
      bytes.append(UInt8(truncatingIfNeeded: word &>> 8))
      bytes.append(UInt8(truncatingIfNeeded: word))
    }
    return Digest(bytes: bytes)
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
    id(of: bytes.span)
  }
}
