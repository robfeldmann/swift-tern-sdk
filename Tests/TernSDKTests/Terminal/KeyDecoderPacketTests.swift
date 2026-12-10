import CustomDump
import TernComputeBound
import Testing

@testable import TernSDK

/// What the key decoder does with an `OSC 5522` clipboard packet: split it out of the
/// keys around it, wait for its terminator, and leave a pasted one as pasted text.
@Suite(.timeLimit(.minutes(1)))
struct KeyDecoderPacketTests {
  private static func packet(_ text: String) -> TerminalInput {
    .clipboard(ClipboardPacket(payload: Array(text.utf8)))
  }

  private static func key(_ name: String, text: String? = nil) -> TerminalInput {
    .key(Key(name: name, text: text, modifiers: []))
  }

  @Test(arguments: ["\u{07}", "\u{1B}\\"])
  func `a packet between two keys comes out between them, ended by either terminator`(
    terminator: String
  ) {
    var decoder = KeyDecoder()
    let inputs = decoder.feed(
      Array(("a\u{1B}]5522;type=read;Zm9v" + terminator + "b").utf8))
    expectNoDifference(
      inputs,
      [
        Self.key("a", text: "a"), Self.packet("type=read;Zm9v"), Self.key("b", text: "b"),
      ])
    #expect(!decoder.hasPending)
  }

  @Test
  func `a packet cut anywhere comes out once, whole, when its terminator arrives`() {
    let bytes = Array("a\u{1B}]5522;type=write;Zm9v\u{1B}\\b".utf8)
    for split in 0...bytes.count {
      var decoder = KeyDecoder()
      var inputs = decoder.feed(Array(bytes[..<split]))
      inputs += decoder.feed(Array(bytes[split...]))
      inputs += decoder.flush()
      expectNoDifference(
        inputs,
        [
          Self.key("a", text: "a"), Self.packet("type=write;Zm9v"),
          Self.key("b", text: "b"),
        ], "split \(split)")
    }
  }

  @Test
  func `a flush leaves a packet that has not ended held, and its end still completes it`()
  {
    var decoder = KeyDecoder()
    #expect(decoder.feed(Array("\u{1B}]5522;type=re".utf8)).isEmpty)
    #expect(decoder.flush().isEmpty)
    expectNoDifference(
      decoder.feed(Array("ad\u{07}".utf8)), [Self.packet("type=read")])
    #expect(!decoder.hasPending)
  }

  @Test
  func `a flush gives the keys before an introducer that is not complete, as keys`() {
    var decoder = KeyDecoder()
    #expect(decoder.feed(Array("x\u{1B}]55".utf8)) == [Self.key("x", text: "x")])
    #expect(decoder.hasPending)
    // The Escape and the characters held were not an introducer, so they are keys.
    let flushed = decoder.flush()
    #expect(!decoder.hasPending)
    #expect(flushed.first == .key(Key(name: "]", text: nil, modifiers: .option)))
  }

  @Test
  func `the text of a bracketed paste is text, a packet in it included`() {
    var decoder = KeyDecoder()
    let inputs = decoder.feed(
      Array("\u{1B}[200~\u{1B}]5522;x\u{07}\u{1B}[201~".utf8))
    expectNoDifference(inputs, [Self.key("paste", text: "\u{1B}]5522;x\u{07}")])
    #expect(!decoder.hasPending)
  }

  @Test(.computeBound)
  func `a packet that is over the size limit when a feed ends in it is dropped`() {
    var decoder = KeyDecoder()
    let start = Array("\u{1B}]5522;".utf8)
    let body = [UInt8](repeating: UInt8(ascii: "a"), count: (32 << 20) - start.count + 1)
    #expect(decoder.feed(start + body).isEmpty)
    // The rest of the packet is skipped to its terminator, and the keys after it are
    // read.
    expectNoDifference(
      decoder.feed(Array("more\u{07}q".utf8)), [Self.key("q", text: "q")])
    #expect(!decoder.hasPending)
  }

  @Test(.computeBound)
  func `a packet just inside the size limit is read`() {
    var decoder = KeyDecoder()
    let start = Array("\u{1B}]5522;".utf8)
    let body = [UInt8](repeating: UInt8(ascii: "a"), count: (32 << 20) - start.count)
    #expect(decoder.feed(start + body).isEmpty)
    let inputs = decoder.feed([0x07])
    #expect(inputs == [.clipboard(ClipboardPacket(payload: body))])
  }
}
