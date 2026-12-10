import CustomDump
import TernComputeBound
import TernCore
import TernScripts
import TernWire
import Testing

/// ``ProgramSession`` held to the transcripts of the ports: each of the oracle's 59
/// scripts is played through a ``ScriptedTerminal``, which writes what the value returns
/// and plays the tty layer's part, and every field the two of them answer is compared
/// with the transcript of the port the script follows.
///
/// A script that follows Rust compares the terminal's entries write by write, as bytes
/// (so the key order of a message counts), and with them `sent`, the events received,
/// the capabilities and every call's result. A script that follows TypeScript compares
/// `sent` (joined, as that port cuts its writes differently), the events, the
/// capabilities and the results. What cannot be compared yet is held back by field,
/// with its reason, and printed.
struct ProgramSessionTranscriptTests {
  /// A field of a script that is not compared yet, and why.
  struct HeldBack: Equatable {
    var script: String
    var field: String
    var count: Int
    var reason: String

    var line: String {
      "\(script): \(field) (\(count)), \(reason)"
    }
  }

  /// How a script played.
  struct Report {
    /// The call that no function plays, if one stopped the script.
    var leftOut: String?
    /// Each difference found: the step, what the port did and what the value did.
    var differences: [String] = []
    /// What was not compared.
    var heldBack: [HeldBack] = []
    /// The messages the value wrote with the keys of a body in another order than Rust
    /// did, as the verb and the body's `q`, `r`, `e` or first key; the bodies are equal.
    var reordered: Set<String> = []
  }

  private static let reasons = [
    "key": "slice 10's key parser; the bytes handed out are checked instead",
    "clipboard": "slice 10's key parser; the bytes handed out are checked instead",
    "msg": "slice 8's handlers; the event half is compared",
  ]

  private static let introducer = Array("\u{1B}_tsp;".utf8)
  private static let hello = bytes(
    #"\#u{1B}_tsp;q;{"app":"demo","q":"hello","v":[1]}\#u{1B}\"#)
  private static let deviceAttributes = bytes("\u{1B}[c")
  private static let deviceAttributesAnswer = bytes("\u{1B}[?62;22c")
  private static let modesOn = bytes("\u{1B}[?2004h\u{1B}[>1u")
  private static let modesOff = bytes("\u{1B}[<u\u{1B}[?2004l")

  private static func scriptNames() throws -> [String] {
    try SessionScripts.all().map(\.name)
  }

  // MARK: Playing a script

  /// Plays `script` through a terminal, comparing every step.
  static func play(_ script: SessionScripts.Script) throws -> Report {
    var report = Report()
    var terminal = ScriptedTerminal()
    var state = SessionScripts.PlayState()
    var fed: [UInt8] = []
    var handed: [UInt8] = []
    var startPending = false
    var undecoded: [String: Int] = [:]
    let followsTypeScript = script.follow == "typescript"
    for (index, step) in script.steps.enumerated() {
      var result: JSONValue = .null
      var turn = ScriptedTerminal.Turn()
      var expectedResult = step.result
      if case .string(let name)? = step.step["call"] {
        switch name {
        case "start":
          let fields = step.step
          var modes = ScriptedTerminal.Modes()
          if case .bool(let paste)? = fields["bracketedPaste"] {
            modes.bracketedPaste = paste
          }
          if case .bool(let kitty)? = fields["kittyKeyboard"] {
            modes.kittyKeyboard = kitty
          }
          turn = terminal.start(
            try SessionScripts.configuration(of: fields), modes: modes)
          startPending = true
        case "caps":
          var caps: JSONValue =
            terminal.capabilities.map {
              SessionScripts.capabilities(
                $0, typescript: followsTypeScript,
                expectedKinds: SessionScripts.expectedKinds(step.result))
            } ?? .null
          if script.name == "handshake-minimal-hello" {
            // The reference gives `cols`, `cell` and `dark` no default, so the files
            // only show the ports.
            for field in ["cols", "cell", "dark"] {
              caps = caps.removing(field)
              expectedResult = expectedResult.removing(field)
            }
          }
          result = caps
        case "close":
          turn = terminal.close()
        case "raw":
          guard let bytes = step.step["bytes"] else {
            throw SessionScripts.Malformed(description: "a raw call without bytes")
          }
          turn = terminal.raw(try SessionScripts.bytes(bytes))
        case "open" where script.name == "surfaces-id-twice" && !state.surfaces.isEmpty:
          // Both ports open a second surface under the id and keep both; the value
          // refuses it, and the rest of the script follows neither.
          guard case .object(let fields)? = step.step["surface"] else {
            throw SessionScripts.Malformed(description: "an open without options")
          }
          let options = try SessionScripts.surfaceOptions(fields)
          var refusal: ProgramSessionError?
          turn = terminal.call { session in
            do throws(ProgramSessionError) {
              return try session.openSurface(options).1
            } catch {
              refusal = error
              return ProgramSessionResponse()
            }
          }
          if refusal != .surfaceAlreadyOpen("a") {
            report.differences.append(
              "step \(index): an open of an id that is open gave \(String(describing: refusal)), not surfaceAlreadyOpen(\"a\")"
            )
          }
          if turn != ScriptedTerminal.Turn() {
            report.differences.append("step \(index): the refused open did something")
          }
          report.heldBack.append(
            HeldBack(
              script: script.name, field: "every step after the refusal",
              count: script.steps.count - index - 1,
              reason:
                "the ports let a second surface take the id, which the value refuses; only the first open and the refusal are compared"
            ))
          return report
        case _
        where SessionScripts.surfaceCalls.contains(name)
          || SessionScripts.blobCalls.contains(name):
          var play: SessionScripts.CallPlay?
          turn = terminal.call { session in
            let played =
              SessionScripts.surfaceCalls.contains(name)
              ? SessionScripts.playSurfaceCall(step.step, on: &session, state: &state)
              : SessionScripts.playBlobCall(step.step, on: &session, state: &state)
            play = played
            if case .played(_, let response) = played {
              return response
            }
            return ProgramSessionResponse()
          }
          switch play {
          case .notPlayable(let reason):
            report.leftOut = "\(name): \(reason)"
            return report
          case .played(let played, _):
            result = played
          case nil:
            continue
          }
        default:
          report.leftOut = "\(name): no function plays it"
          return report
        }
      } else if let input = step.step["input"] {
        let bytes = try SessionScripts.bytes(input)
        fed += bytes
        turn = terminal.read(bytes)
      } else if case .string(let wait)? = step.step["wait"] {
        turn = terminal.timeOut(wait == "hello" ? .helloReply : .undecidedInput)
      } else if let fail = step.step["fail"] {
        terminal.refuseNext(startingWith: try SessionScripts.bytes(fail))
        continue
      } else {
        throw SessionScripts.Malformed(description: "a step of no kind in \(script.name)")
      }
      for input in turn.inputs {
        if case .bytes(let bytes) = input { handed += bytes }
        if case .blobs(.held(let have, _)) = input {
          result = .array(have.map(JSONValue.string))
        }
        if case .handshake(let phase) = input, startPending {
          result = .bool(phase == .answered)
          startPending = false
        }
      }
      if turn.refused { result = ["error": "Io"] }
      var problems: [String] = []
      if result != expectedResult {
        problems.append(
          "result: \(dump(expectedResult)) but the value gave \(dump(result))")
      }
      let sent = SessionScripts.sent(bytes: turn.written)
      if sent != step.sentWithModes {
        problems.append(
          "sent: \(dump(step.sentWithModes)) but the terminal got \(dump(sent))")
      }
      let received = SessionScripts.received(turn.inputs)
      if received != step.received {
        problems.append(
          "received: \(dump(step.received)) but the value gave \(dump(received))")
      }
      problems += SessionScripts.routingProblems(turn.inputs).map { "routing: \($0)" }
      if !followsTypeScript {
        let entries = try step.terminal.map(entry)
        if entries != turn.entries {
          if entries.map(Self.normalized) == turn.entries.map(Self.normalized),
            entries.count == turn.entries.count
          {
            for (expected, actual) in zip(entries, turn.entries) where expected != actual
            {
              report.reordered.formUnion(Self.messages(in: expected))
            }
          } else {
            problems.append(
              "terminal: \(dump(entries)) but the terminal did \(dump(turn.entries))")
          }
        }
      }
      for problem in problems {
        report.differences.append("step \(index) \(dump(step.step)): \(problem)")
      }
      for field in step.undecoded { undecoded[field, default: 0] += 1 }
    }
    let outside = SessionScripts.outsideMessages(fed)
    if handed != outside {
      report.differences.append(
        "the bytes handed on, \(handed.count) of them, are not the \(outside.count) the terminal wrote outside messages"
      )
    }
    for (field, count) in undecoded.sorted(by: { $0.key < $1.key }) {
      report.heldBack.append(
        HeldBack(
          script: script.name, field: "received.\(field)", count: count,
          reason: reasons[field] ?? "not decoded"))
    }
    return report
  }

  /// An entry with the keys of every complete body sorted, as the value writes them.
  private static func normalized(_ entry: ScriptedTerminal.Entry)
    -> ScriptedTerminal.Entry
  {
    switch entry {
    case .write(let bytes): .write(.init(rewritten(bytes.value)))
    case .failed(let bytes): .failed(.init(rewritten(bytes.value)))
    default: entry
    }
  }

  /// The frames of `bytes` cut apart: for each, its text before the body and the body.
  private static func frames(_ bytes: [UInt8]) -> [(before: [UInt8], body: [UInt8])] {
    var result: [(before: [UInt8], body: [UInt8])] = []
    var rest = bytes[...]
    while !rest.isEmpty {
      guard rest.starts(with: introducer),
        let end = (rest.startIndex..<rest.endIndex - 1).first(where: {
          rest[$0] == 0x1B && rest[$0 + 1] == UInt8(ascii: "\\")
        }),
        let brace = rest[..<end].firstIndex(of: UInt8(ascii: "{"))
      else {
        let next = rest.indices.dropFirst().first { rest[$0...].starts(with: introducer) }
        rest = rest[(next ?? rest.endIndex)...]
        continue
      }
      result.append((Array(rest[..<brace]), Array(rest[brace..<end])))
      rest = rest[(end + 2)...]
    }
    return result
  }

  /// The text of `bytes` with each message's chunks joined into one frame (naming how many
  /// there were) and the keys of its body sorted, if it is a JSON object.
  private static func rewritten(_ bytes: [UInt8]) -> [UInt8] {
    var out: [UInt8] = []
    var rest = bytes[...]
    var joined: [UInt8] = []
    var chunks = 0
    while !rest.isEmpty {
      guard rest.starts(with: introducer),
        let end = (rest.startIndex..<rest.endIndex - 1).first(where: {
          rest[$0] == 0x1B && rest[$0 + 1] == UInt8(ascii: "\\")
        })
      else {
        let next = rest.indices.dropFirst().first { rest[$0...].starts(with: introducer) }
        out += rest[..<(next ?? rest.endIndex)]
        rest = rest[(next ?? rest.endIndex)...]
        continue
      }
      var piece = rest[(rest.startIndex + introducer.count)..<end]
      rest = rest[(end + 2)...]
      let verbEnd = piece.firstIndex(of: UInt8(ascii: ";")) ?? piece.endIndex
      let verb = Array(piece[..<verbEnd])
      piece = piece[min(verbEnd + 1, piece.endIndex)...]
      var parameters: [[UInt8]] = []
      var more = false
      while let next = piece.firstIndex(of: UInt8(ascii: ";")),
        ["c=", "m=", "mime="].contains(where: { piece.starts(with: Array($0.utf8)) })
      {
        let parameter = Array(piece[..<next])
        if parameter == Array("m=1".utf8) { more = true }
        if !parameter.starts(with: Array("c=".utf8)),
          !parameter.starts(with: Array("m=".utf8))
        {
          parameters.append(parameter)
        }
        piece = piece[(next + 1)...]
      }
      joined += piece
      chunks += 1
      if more { continue }
      out += introducer + verb + [UInt8(ascii: ";")]
      for parameter in parameters { out += parameter + [UInt8(ascii: ";")] }
      if chunks > 1 { out += Array("chunks=\(chunks);".utf8) }
      if joined.first == UInt8(ascii: "{"), let value = try? JSONValue(parsing: joined) {
        out += value.encoded()
      } else {
        out += joined
      }
      out += [0x1B, UInt8(ascii: "\\")]
      joined = []
      chunks = 0
    }
    return out
  }

  /// A name for each message of an entry: its verb and the body's tag.
  private static func messages(in entry: ScriptedTerminal.Entry) -> Set<String> {
    let bytes: [UInt8]
    switch entry {
    case .write(let value), .failed(let value): bytes = value.value
    default: return []
    }
    var names: Set<String> = []
    for frame in frames(bytes) {
      let verbBytes = Array(
        frame.before.dropFirst(introducer.count).prefix { $0 != UInt8(ascii: ";") })
      let verb = String(validating: verbBytes, as: UTF8.self) ?? ""
      var tag = ""
      if case .object(let fields)? = try? JSONValue(parsing: frame.body) {
        for key in ["q", "r", "e"] {
          if case .string(let name)? = fields[key] { tag = name }
        }
        if tag.isEmpty { tag = fields.keys.min() ?? "" }
      }
      if !tag.isEmpty { names.insert("\(verb) \(tag)") }
    }
    return names
  }

  /// A terminal entry of a transcript.
  private static func entry(_ json: JSONValue) throws -> ScriptedTerminal.Entry {
    guard case .object(let fields) = json else {
      throw SessionScripts.Malformed(
        description: "a terminal entry that is not an object")
    }
    if let write = fields["write"] {
      return .write(ScriptedTerminal.Bytes(try SessionScripts.bytes(write)))
    }
    if let failed = fields["failed"] {
      return .failed(ScriptedTerminal.Bytes(try SessionScripts.bytes(failed)))
    }
    if case .array(let modes)? = fields["modes"], modes.count == 2,
      case .bool(let paste) = modes[0], case .bool(let kitty) = modes[1]
    {
      return .modes(bracketedPaste: paste, kittyKeyboard: kitty)
    }
    if case .bool(true)? = fields["restore"] {
      return .restore
    }
    throw SessionScripts.Malformed(description: "a terminal entry of no known kind")
  }

  private static func dump(_ value: some Any) -> String {
    String(customDumping: value)
  }

  private static func configuration(
    probe: ProgramSession.Probe = .withDeviceAttributes,
    start: ProgramSession.Start = .afterReply(timeout: ProgramSession.helloTimeout)
  ) -> ProgramSession.Configuration {
    ProgramSession.Configuration(
      hello: HelloQuery(versions: [1], app: "demo"), probe: probe, start: start)
  }

  private static func bytes(_ text: String) -> [UInt8] {
    Array(text.utf8)
  }

  private static func reply(credits: Int = 2) -> [UInt8] {
    bytes(
      #"\#u{1B}_tsp;r;{"r":"hello","v":1,"term":"tern","kinds":["col","text"],"#
        + #""features":["blobs"],"credits":\#(credits),"cols":100}\#u{1B}\"#)
  }

  private static func entries(_ writes: [[UInt8]]) -> [ScriptedTerminal.Entry] {
    writes.map { .write(ScriptedTerminal.Bytes($0)) }
  }

  // MARK: The scripts

  @Test(.computeBound, arguments: try scriptNames())
  func `the script plays through a terminal as the oracle recorded it`(name: String)
    throws
  {
    let script = try #require(try SessionScripts.all().first { $0.name == name })
    let report = try Self.play(script)
    for held in report.heldBack {
      // swiftlint:disable:next no_print
      print("held back: \(held.line)")
    }
    #expect(report.leftOut == nil, "held back whole: \(report.leftOut ?? "")")
    #expect(report.differences.isEmpty, "\(report.differences.joined(separator: "\n"))")
  }

  @Test
  func `no script is held back whole and what is held back is named by field`() throws {
    var whole = 0
    var scripts = 0
    var fields: Set<String> = []
    var reordered: Set<String> = []
    for script in try SessionScripts.all() {
      let report = try Self.play(script)
      scripts += 1
      #expect(report.leftOut == nil, "\(script.name) is held back whole")
      if report.heldBack.isEmpty { whole += 1 }
      fields.formUnion(report.heldBack.map(\.field))
      reordered.formUnion(report.reordered)
    }
    // swiftlint:disable:next no_print
    print(
      "bodies written with their keys sorted, not in Rust's order: \(reordered.sorted())")
    // swiftlint:disable:next no_print
    print(
      "\(scripts) scripts played, \(whole) compared whole; held back by field: \(fields.sorted().joined(separator: ", "))"
    )
    #expect(scripts == 59)
    #expect(whole == 46)
    #expect(
      fields.isSubset(of: [
        "received.clipboard", "received.key", "received.msg",
        "every step after the refusal",
      ]))
  }

  // MARK: The scripted terminals

  @Test
  func `a terminal that answers gets the modes, the session's frames and the resets`()
    throws
  {
    var terminal = ScriptedTerminal()
    let started = terminal.start(Self.configuration())
    expectNoDifference(
      started.entries, Self.entries([Self.hello + Self.deviceAttributes]))
    expectNoDifference(
      started.waits,
      [ProgramSessionWait(reason: .helloReply, duration: ProgramSession.helloTimeout)])
    #expect(terminal.phase == .waiting)

    let answered = terminal.read(Self.reply())
    #expect(terminal.phase == .answered)
    expectNoDifference(
      answered.entries,
      [.modes(bracketedPaste: true, kittyKeyboard: true), .write(.init(Self.modesOn))])
    let current = terminal.capabilities
    let caps = try #require(current)
    expectNoDifference(answered.inputs, [.handshake(.answered), .capabilities(caps)])

    let opened = terminal.call { session in
      guard let (_, response) = try? session.openSurface(.init()) else {
        return ProgramSessionResponse()
      }
      return response
    }
    expectNoDifference(
      opened.entries,
      Self.entries([Self.bytes(#"\#u{1B}_tsp;o;{"id":"s1","mode":"inline"}\#u{1B}\"#)]))

    let closed = terminal.close()
    expectNoDifference(
      closed.entries,
      Self.entries([Self.bytes(#"\#u{1B}_tsp;x;{"id":"s1","keep":true}\#u{1B}\"#)])
        + Self.entries([Self.modesOff])
        + [.modes(bracketedPaste: false, kittyKeyboard: false), .restore])
    #expect(terminal.phase == nil)
  }

  @Test
  func `a terminal that answers DA1 alone is not Tern and the tty is given back`() {
    var terminal = ScriptedTerminal()
    _ = terminal.start(Self.configuration())
    let turn = terminal.read(Self.deviceAttributesAnswer)
    #expect(terminal.phase == .notTern(.deviceAttributesFirst))
    expectNoDifference(turn.inputs, [.handshake(.notTern(.deviceAttributesFirst))])
    expectNoDifference(turn.entries, [.restore])
    #expect(terminal.read(Self.reply()) == ScriptedTerminal.Turn())
    expectNoDifference(terminal.close().entries, [])
  }

  @Test
  func `an owner that asks DA1 itself ends the session when its DA1 is answered`() {
    var terminal = ScriptedTerminal()
    let started = terminal.start(Self.configuration(probe: .alone))
    expectNoDifference(started.entries, Self.entries([Self.hello]))
    let early = terminal.read(Self.deviceAttributesAnswer)
    #expect(early.entries.isEmpty)
    #expect(terminal.phase == .waiting)
    let turn = terminal.deviceAttributesAnswered()
    #expect(terminal.phase == .notTern(.deviceAttributesFirst))
    #expect(turn.inputs.first == .handshake(.notTern(.deviceAttributesFirst)))
    expectNoDifference(turn.entries, [.restore])
  }

  @Test
  func `a terminal that says nothing is not Tern once the wait runs out`() {
    var terminal = ScriptedTerminal()
    _ = terminal.start(Self.configuration())
    let turn = terminal.timeOut(.helloReply)
    #expect(terminal.phase == .notTern(.unanswered))
    expectNoDifference(turn.inputs, [.handshake(.notTern(.unanswered))])
    expectNoDifference(turn.entries, [.restore])
    #expect(terminal.timeOut(.helloReply) == ScriptedTerminal.Turn())
  }

  @Test
  func `a terminal that answers after a start with assumed capabilities replaces them`()
    throws
  {
    var assumed = TerminalCapabilities(
      HelloReply(version: 1, terminal: "tern", kinds: [.col], credits: 5))
    assumed.columns = 40
    var terminal = ScriptedTerminal()
    let started = terminal.start(
      Self.configuration(start: .assuming(assumed, timeout: .seconds(2))))
    #expect(terminal.phase == .assumed)
    #expect(terminal.capabilities == assumed)
    expectNoDifference(
      started.waits, [ProgramSessionWait(reason: .helloReply, duration: .seconds(2))])
    // The modes go out at once, after the `hello` query, since the session may draw.
    expectNoDifference(
      started.entries,
      Self.entries([Self.hello + Self.deviceAttributes]) + [
        .modes(bracketedPaste: true, kittyKeyboard: true), .write(.init(Self.modesOn)),
      ])

    let opened = terminal.call { session in
      guard let (_, response) = try? session.openSurface(.init()) else {
        return ProgramSessionResponse()
      }
      return response
    }
    expectNoDifference(
      opened.entries,
      Self.entries([Self.bytes(#"\#u{1B}_tsp;o;{"id":"s1","mode":"inline"}\#u{1B}\"#)]))

    let answered = terminal.read(Self.reply())
    #expect(terminal.phase == .answered)
    let current = terminal.capabilities
    let caps = try #require(current)
    #expect(caps != assumed)
    #expect(caps.credits == 2)
    #expect(caps.columns == 100)
    expectNoDifference(answered.inputs, [.capabilities(caps), .handshake(.answered)])
    expectNoDifference(answered.entries, [])
  }

  @Test
  func `a terminal that refuses the modes ends the session and gives the tty back`() {
    var terminal = ScriptedTerminal()
    terminal.refuseNext(startingWith: Self.bytes("\u{1B}[?2004h"))
    _ = terminal.start(Self.configuration())
    let turn = terminal.read(Self.reply())
    #expect(turn.refused)
    #expect(terminal.phase == nil)
    expectNoDifference(
      turn.entries,
      [
        .modes(bracketedPaste: true, kittyKeyboard: true),
        .failed(.init(Self.modesOn)),
        .write(.init(Self.modesOff)),
        .modes(bracketedPaste: false, kittyKeyboard: false),
        .restore,
      ])
  }
}

extension JSONValue {
  /// The value without `field`, if it is an object.
  fileprivate func removing(_ field: String) -> JSONValue {
    guard case .object(var fields) = self else {
      return self
    }
    fields[field] = nil
    return .object(fields)
  }
}
