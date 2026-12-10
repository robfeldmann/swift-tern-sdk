import CustomDump
import TernComputeBound
import TernCore
import TernScripts
import TernWire
import Testing

/// The handshake of ``ProgramSession``: its scripts of the oracle, the value halves of
/// the Rust SDK's handshake tests, and what a scripted terminal makes of it.
struct ProgramSessionHandshakeTests {
  /// What a response holds, with each write as its bytes.
  private struct Seen: Equatable {
    var writes: [[UInt8]] = []
    var inputs: [ProgramSessionInput] = []
    var waits: [ProgramSessionWait] = []

    init(
      writes: [[UInt8]] = [], inputs: [ProgramSessionInput] = [],
      waits: [ProgramSessionWait] = []
    ) {
      self.writes = writes
      self.inputs = inputs
      self.waits = waits
    }
    init(_ response: ProgramSessionResponse) {
      self.init(
        writes: response.writes.map(\.bytes), inputs: response.inputs,
        waits: response.waits)
    }
  }
  /// A terminal that answers what the session writes, and keeps what it wrote.
  private struct ScriptedTerminal {
    /// Answers the `hello` query, then DA1.
    static var answering: Self {
      Self { _ in
        [
          ProgramSessionHandshakeTests.hello(credits: 2),
          ProgramSessionHandshakeTests.da1,
        ]
      }
    }
    /// Answers DA1 alone, as a terminal that is not Tern does.
    static var answeringDeviceAttributes: Self {
      Self { _ in [ProgramSessionHandshakeTests.da1] }
    }
    /// Says nothing.
    static var silent: Self { Self { _ in [] } }
    var respond: ([UInt8]) -> [[UInt8]]
    var written: [[UInt8]] = []

    /// Starts `session` and plays the terminal: every write is answered, and each
    /// answer read, until no write is left.
    mutating func drive(_ session: inout ProgramSession) -> [ProgramSessionResponse] {
      answer(session.start(), to: &session)
    }
    /// Answers the writes of `first` and of the responses that follow.
    mutating func answer(
      _ first: ProgramSessionResponse, to session: inout ProgramSession
    ) -> [ProgramSessionResponse] {
      var responses = [first]
      var pending = first.writes
      while !pending.isEmpty {
        let write = pending.removeFirst()
        written.append(write.bytes)
        for reply in respond(write.bytes) {
          let response = session.read(reply)
          pending += response.writes
          responses.append(response)
        }
      }
      return responses
    }
  }

  /// The scripts this suite plays: every handshake script and the ones that end in a
  /// close, a capability update, an unknown reply or a read cut inside a message. The
  /// surfaces' and blobs' suites play the others.
  private static let scriptNames: Set<String> = [
    "blobs", "blobs-event-before-reply", "capabilities-updated", "close-without-surfaces",
    "input-split-paste-end", "input-split-st", "input-split-utf8", "keys",
    "unknown-replies",
  ]
  private static let helloQuery =
    #"\#u{1B}_tsp;q;{"app":"demo","q":"hello","v":[1]}\#u{1B}\"#

  private static let da1 = Array("\u{1B}[?62;22c".utf8)

  private static let abandonedWrites: [ProgramMessage] = [
    .close(Close(id: "s1", keep: false)), .close(Close(id: "s2", keep: false)),
  ]

  private static func handshakeScripts() throws -> [String] {
    try SessionScripts.all().map(\.name).filter {
      $0.hasPrefix("handshake-") || scriptNames.contains($0)
    }
  }

  private static func configuration(
    probe: ProgramSession.Probe = .withDeviceAttributes,
    start: ProgramSession.Start = .afterReply(timeout: ProgramSession.helloTimeout)
  ) -> ProgramSession.Configuration {
    ProgramSession.Configuration(
      hello: HelloQuery(versions: [1], app: "demo"), probe: probe, start: start)
  }

  private static func session() -> ProgramSession {
    ProgramSession(configuration())
  }

  /// A session whose handshake the terminal answered.
  private static func answered() -> ProgramSession {
    var session = Self.session()
    _ = session.start()
    _ = session.read(hello(credits: 2))
    return session
  }

  /// An assuming session with credit for one frame, two surfaces open (`s1` to be kept,
  /// `s2` not) and a render on `s1` held for credit.
  private static func assumedWithSurfaces(
    _ session: inout ProgramSession
  ) throws -> [ProgramSession.SurfaceID] {
    let assumed = TerminalCapabilities(
      HelloReply(version: 1, terminal: "tern", kinds: [.col, .text], credits: 1))
    session = ProgramSession(
      configuration(start: .assuming(assumed, timeout: .seconds(1))))
    _ = session.start()
    let (first, _) = try session.openSurface(.init(mode: .flow, keep: true))
    let (second, _) = try session.openSurface(.init(mode: .flow, keep: false))
    for text in ["a", "ab"] {
      let node = Node(
        id: "", kind: Kind(rawValue: "text"),
        props: ["key": .string("t"), "text": .string(text)], children: [])
      let view = SurfaceRegions(
        main: Node(id: "", kind: Kind(rawValue: "col"), props: [:], children: [node]))
      _ = try session.render(view, on: first)
    }
    let blocked = session.isBlocked(first)
    #expect(blocked)
    return [first, second]
  }

  private static func reply(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;r;\(body)\u{1B}\\".utf8)
  }

  private static func event(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;e;\(body)\u{1B}\\".utf8)
  }

  private static func hello(credits: Int) -> [UInt8] {
    reply(
      #"{"r":"hello","v":1,"term":"tern","kinds":["col","text"],"features":["flow"],"#
        + #""credits":\#(credits),"cols":100,"dark":true}"#)
  }

  private static func text(_ bytes: [UInt8]) -> String {
    String(validating: bytes, as: UTF8.self) ?? "not UTF-8"
  }

  /// `inputs` with each run of `.bytes` one input.
  private static func merged(_ inputs: [ProgramSessionInput]) -> [ProgramSessionInput] {
    var merged: [ProgramSessionInput] = []
    for input in inputs {
      if case .bytes(let more) = input, case .bytes(let held)? = merged.last {
        merged[merged.count - 1] = .bytes(held + more)
      } else {
        merged.append(input)
      }
    }
    return merged
  }

  @Test(.computeBound, arguments: try handshakeScripts())
  func `the script plays as the oracle recorded it`(name: String) throws {
    let script = try #require(try SessionScripts.all().first { $0.name == name })
    let outcome = try SessionScripts.play(script)
    if let leftOut = outcome.leftOut {
      // swiftlint:disable:next no_print
      print("left out: \(name), because of \(leftOut)")
    }
    #expect(outcome.differences.isEmpty, "\(outcome.differences.joined(separator: "\n"))")
  }

  @Test(.computeBound)
  func `the scripts of this suite are not all left out`() throws {
    var played = 0
    for name in try Self.handshakeScripts() {
      let script = try #require(try SessionScripts.all().first { $0.name == name })
      if try SessionScripts.play(script).leftOut == nil { played += 1 }
    }
    #expect(played >= 20)
  }

  @Test
  func `hour12 follows the hello and defaults to the 24-hour clock`() throws {
    var older = Self.session()
    _ = older.start()
    _ = older.read(Self.hello(credits: 1))
    let olderCaps = older.capabilities
    #expect(try #require(olderCaps).hour12 == false)
    var newer = Self.session()
    _ = newer.start()
    _ = newer.read(
      Self.reply(#"{"r":"hello","v":1,"term":"tern","kinds":["col"],"hour12":true}"#))
    let newerCaps = newer.capabilities
    #expect(try #require(newerCaps).hour12)
  }

  @Test
  func `a DA1 answer before the reply means no TSP`() {
    var session = Self.session()
    _ = session.start()
    let response = session.read(Self.da1 + Self.hello(credits: 2))
    #expect(session.phase == .notTern(.deviceAttributesFirst))
    #expect(session.capabilities == nil)
    expectNoDifference(response.inputs, [.handshake(.notTern(.deviceAttributesFirst))])
    #expect(response.bytes.isEmpty)
    #expect(response.waits.isEmpty)
  }

  @Test
  func `silence ends the handshake when the wait runs out`() {
    var session = Self.session()
    _ = session.start()
    let response = session.timeOut(.helloReply)
    #expect(session.phase == .notTern(.unanswered))
    expectNoDifference(response.inputs, [.handshake(.notTern(.unanswered))])
    #expect(response.bytes.isEmpty)
    #expect(session.waits.isEmpty)
  }

  @Test
  func `the handshake keeps the input that followed the reply, in order`() throws {
    var session = Self.session()
    _ = session.start()
    var batch = Self.hello(credits: 2) + Self.da1
    batch += Array("x\u{1B}[200~paste\u{1B}[201~".utf8)
    batch += Self.event(#"{"ev":"theme","dark":false}"#)
    let response = session.read(batch)
    let current = session.capabilities
    let caps = try #require(current)
    #expect(caps.dark == false)
    let inputs = Self.merged(response.inputs)
    guard inputs.count == 5 else {
      Issue.record("\(inputs.count) inputs: \(String(customDumping: inputs))")
      return
    }
    #expect(inputs[0] == .handshake(.answered))
    var first = caps
    first.dark = true
    #expect(inputs[1] == .capabilities(first))
    #expect(inputs[3] == .capabilities(caps))
    #expect(inputs[2] == .bytes(Array("x\u{1B}[200~paste\u{1B}[201~".utf8)))
    guard case .event(let routed) = inputs[4] else {
      Issue.record("not an event: \(String(customDumping: inputs[4]))")
      return
    }
    #expect(routed.event == .theme(ThemeEvent(dark: false)))
    #expect(routed.surface == nil)
  }

  @Test
  func `a terminal that answers DA1 alone makes the session not Tern`() {
    var terminal = ScriptedTerminal.answeringDeviceAttributes
    var session = Self.session()
    let responses = terminal.drive(&session)
    #expect(session.phase == .notTern(.deviceAttributesFirst))
    expectNoDifference(
      responses.flatMap(\.inputs), [.handshake(.notTern(.deviceAttributesFirst))])
  }

  @Test
  func `a terminal that says nothing leaves the owner to time the wait out`() {
    var terminal = ScriptedTerminal.silent
    var session = Self.session()
    let responses = terminal.drive(&session)
    #expect(session.phase == .waiting)
    #expect(responses.count == 1)
    #expect(responses[0].waits.map(\.reason) == [.helloReply])
    _ = session.timeOut(responses[0].waits[0].reason)
    #expect(session.phase == .notTern(.unanswered))
  }

  @Test
  func `a terminal that answers after a start with assumed capabilities replaces them`()
    throws
  {
    var assumed = TerminalCapabilities(
      HelloReply(version: 1, terminal: "tern", kinds: [.col], credits: 5))
    assumed.columns = 40
    var terminal = ScriptedTerminal.answering
    var session = ProgramSession(
      Self.configuration(start: .assuming(assumed, timeout: .seconds(2))))
    let started = session.start()
    #expect(session.phase == .assumed)
    #expect(session.capabilities == assumed)
    expectNoDifference(
      started.waits, [ProgramSessionWait(reason: .helloReply, duration: .seconds(2))])
    let responses = terminal.answer(started, to: &session)
    #expect(session.phase == .answered)
    let current = session.capabilities
    let caps = try #require(current)
    #expect(caps.credits == 2)
    #expect(caps.columns == 100)
    #expect(caps != assumed)
    expectNoDifference(
      Self.merged(responses.flatMap(\.inputs)),
      [.capabilities(caps), .handshake(.answered)])
  }

  @Test
  func `a DA1 answer first ends an assuming session as not Tern`() {
    var session = ProgramSession(
      Self.configuration(
        start: .assuming(
          TerminalCapabilities(HelloReply(version: 1, terminal: "tern", kinds: nil)),
          timeout: .seconds(1))
      ))
    _ = session.start()
    let response = session.read(Self.da1)
    #expect(session.phase == .notTern(.deviceAttributesFirst))
    #expect(session.capabilities == nil)
    expectNoDifference(response.inputs, [.handshake(.notTern(.deviceAttributesFirst))])
  }

  @Test
  func `a hello alone hands out bytes and the DA1 answer as they are read, events wait`()
  {
    var session = ProgramSession(Self.configuration(probe: .alone))
    _ = session.start()
    let other = Array("ab".utf8)
    let first = session.read(other)
    expectNoDifference(first.inputs, [.bytes(other)])
    let second = session.read(Self.da1)
    expectNoDifference(second.inputs, [.deviceAttributes(Self.da1)])
    #expect(session.phase == .waiting)
    let both = session.read(other + Self.da1)
    expectNoDifference(both.inputs, [.bytes(other), .deviceAttributes(Self.da1)])
    expectNoDifference(
      session.deviceAttributesAnswered().inputs,
      [.handshake(.notTern(.deviceAttributesFirst))])
    #expect(session.phase == .notTern(.deviceAttributesFirst))
  }

  @Test
  func `a hello reply after the reads of a hello alone hands nothing out twice`() throws {
    var session = ProgramSession(Self.configuration(probe: .alone))
    _ = session.start()
    let other = Array("ab".utf8)
    #expect(session.read(other).inputs == [.bytes(other)])
    #expect(session.read(Self.da1).inputs == [.deviceAttributes(Self.da1)])
    let event = Self.event(#"{"ev":"theme","dark":false}"#)
    #expect(session.read(event).inputs.isEmpty)
    let answered = session.read(Self.hello(credits: 2))
    let current = session.capabilities
    let caps = try #require(current)
    var first = caps
    first.dark = true
    #expect(answered.inputs.first == .handshake(.answered))
    #expect(answered.inputs[1] == .capabilities(first))
    #expect(answered.inputs[2] == .capabilities(caps))
    #expect(answered.inputs.count == 4)
    #expect(session.deviceAttributesAnswered() == ProgramSessionResponse())
    #expect(session.phase == .answered)
  }

  @Test
  func `the owner's DA1 answer with the DA1 probe is nothing`() {
    var session = Self.session()
    _ = session.start()
    #expect(session.deviceAttributesAnswered() == ProgramSessionResponse())
    #expect(session.phase == .waiting)
  }

  @Test
  func `bytes read before the session starts come back unchanged`() {
    var session = Self.session()
    let response = session.read(Array("abc".utf8))
    expectNoDifference(response.inputs, [.bytes(Array("abc".utf8))])
    #expect(session.phase == .unstarted)
  }

  @Test
  func `a stream cut at every offset gives the inputs the whole read gives`() {
    var stream = Array("a\u{1B}[A".utf8)
    stream += Self.event(#"{"ev":"theme","dark":false}"#)
    stream += Array("é\u{1B}[200~p\u{1B}[201~".utf8)
    stream += Self.event(#"{"ev":"resize","cols":90,"rows":30}"#)
    stream += Array("z".utf8)
    var whole = Self.answered()
    let expected = Self.merged(whole.read(stream).inputs)
    #expect(expected.count >= 4)
    for offset in 0...stream.count {
      var cut = Self.answered()
      var inputs = cut.read(Array(stream[..<offset])).inputs
      inputs += cut.read(Array(stream[offset...])).inputs
      if cut.waits.contains(where: { $0.reason == .undecidedInput }) {
        inputs += cut.timeOut(.undecidedInput).inputs
      }
      #expect(Self.merged(inputs) == expected, "cut at \(offset)")
    }
  }

  @Test
  func `close in each phase writes nothing and hands back the undecided bytes`() {
    #expect(Self.session().close() == ProgramSessionResponse())

    var waiting = Self.session()
    _ = waiting.start()
    #expect(waiting.close() == ProgramSessionResponse())
    var assumed = ProgramSession(
      Self.configuration(
        start: .assuming(
          TerminalCapabilities(HelloReply(version: 1, terminal: "tern", kinds: nil)),
          timeout: .seconds(1))
      ))
    _ = assumed.start()
    #expect(assumed.close() == ProgramSessionResponse())
    let answered = Self.answered()
    #expect(answered.close() == ProgramSessionResponse())
    var notTern = Self.session()
    _ = notTern.start()
    _ = notTern.timeOut(.helloReply)
    #expect(notTern.close() == ProgramSessionResponse())
    var undecided = Self.answered()
    _ = undecided.read([0x1B])
    let closed = undecided.close()
    expectNoDifference(closed.inputs, [.bytes([0x1B])])
  }

  // MARK: A session that assumed Tern and was not

  @Test
  func `a DA1 answer first closes the surfaces an assuming session opened`() throws {
    var session = ProgramSession(Self.configuration())
    let surfaces = try Self.assumedWithSurfaces(&session)
    let response = session.read(Self.da1)
    expectNoDifference(response.writes.map(\.message), Self.abandonedWrites)
    expectNoDifference(response.inputs, [.handshake(.notTern(.deviceAttributesFirst))])
    for surface in surfaces {
      let open = session.isOpen(surface)
      #expect(!open)
    }
    do {
      _ = try session.closeSurface(surfaces[0])
      Issue.record("closeSurface did not throw")
    } catch {
      #expect(error == .notRunning(.notTern(.deviceAttributesFirst)))
    }
    let waits = session.waits
    #expect(waits.isEmpty)
    let closedWrites = session.close().writes
    #expect(closedWrites.isEmpty)
    var refused = ProgramSession(Self.configuration())
    _ = try Self.assumedWithSurfaces(&refused)
    let writes = refused.read(Self.da1).writes
    // The session is not Tern whether or not the terminal got the `x`.
    let afterRefusal = refused.writeRefused(try #require(writes.first).id)
    expectNoDifference(afterRefusal.writes.map(\.message), [])
    expectNoDifference(afterRefusal.inputs, [])
    let refusedPhase = refused.phase
    #expect(refusedPhase == .notTern(.deviceAttributesFirst))
    let refusedClose = refused.close().writes
    #expect(refusedClose.isEmpty)
  }

  @Test
  func
    `the wait for the reply running out closes the surfaces an assuming session opened`()
    throws
  {
    var session = ProgramSession(Self.configuration())
    _ = try Self.assumedWithSurfaces(&session)
    let response = session.timeOut(.helloReply)
    expectNoDifference(response.writes.map(\.message), Self.abandonedWrites)
    expectNoDifference(response.inputs, [.handshake(.notTern(.unanswered))])
    let phase = session.phase
    #expect(phase == .notTern(.unanswered))
    let closedWrites = session.close().writes
    #expect(closedWrites.isEmpty)
  }

  // MARK: Closing while the reply is awaited

  @Test(arguments: [ProgramSession.Probe.withDeviceAttributes, .alone])
  func `close hands out what was held for the reply, then the undecided bytes`(
    probe: ProgramSession.Probe
  ) {
    var session = ProgramSession(Self.configuration(probe: probe))
    _ = session.start()
    let other = Array("ab".utf8)
    _ = session.read(other)
    _ = session.read(Self.event(#"{"ev":"theme","dark":false}"#))
    _ = session.read([0x1B])
    let closed = session.close()
    let theme = ProgramSessionInput.event(
      RoutedEvent(surface: nil, node: nil, event: .theme(ThemeEvent(dark: false))))
    let held: [ProgramSessionInput] =
      probe == .alone ? [theme] : [.bytes(other), theme]
    expectNoDifference(closed.inputs, held + [.bytes([0x1B])])
    #expect(closed.writes.isEmpty)
  }

  @Test
  func `close while a reply is cut gives bytes that read with the rest as that reply`() {
    let reply = Self.hello(credits: 2)
    var expected = TerminalStreamDecoder()
    let whole = expected.feed(reply)
    #expect(whole.count == 1)

    for cut in 1..<reply.count {
      var session = Self.session()
      _ = session.start()
      _ = session.read(Array(reply[..<cut]))
      let closed = session.close()
      let given = Self.merged(closed.inputs)
      #expect(given == [.bytes(Array(reply[..<cut]))], "cut at \(cut)")

      var decoder = TerminalStreamDecoder()
      var items: [TerminalStreamDecoder.Item] = []
      for case .bytes(let bytes) in given {
        items += decoder.feed(bytes)
      }
      items += decoder.feed(Array(reply[cut...]))
      #expect(items == whole, "cut at \(cut)")
      #expect(decoder.finish().isEmpty, "cut at \(cut)")
    }
  }
}
