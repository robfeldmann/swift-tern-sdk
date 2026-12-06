import CustomDump
import Foundation
package import TernCore
package import TernWire

/// The oracle's 59 session scripts, played against a ``ProgramSession``.
///
/// A script is `Oracles/session-scripts.json`'s name and `follow`; its steps are read
/// from the transcript of the port `follow` names, where each step holds the bytes the
/// terminal sent and what the port's session did. Playing a script feeds the value
/// each step and compares, step by step, as `docs/guides/oracles.md` says a Swift test
/// does:
///
/// - `sent`: the bytes of the writes the value returns, read as TSP, without the tty
///   layer's mode entries (bracketed paste and the kitty keyboard, on and off), which
///   the value never writes.
/// - `received`: the events the value hands the program, each as JSON; the keys and
///   clipboard packets a port decodes are, for the value, `.bytes`, so a run of either
///   is one entry.
/// - `caps` and the result of every call.
///
/// The surface calls are played by ``playSurfaceCall(_:on:state:)`` and the blob calls
/// by ``playBlobCall(_:on:state:)``, each in a file of its own. A script holding a call
/// no function plays is left out, and ``Outcome/leftOut`` names the call.
package enum SessionScripts {
  /// A file that is not of the shape the guide gives.
  package struct Malformed: Error, CustomStringConvertible {
    package var description: String

    /// A malformation that `description` says.
    package init(description: String) {
      self.description = description
    }
  }

  /// One script: its name, the port it follows and its steps.
  package struct Script {
    package var name: String
    package var follow: String
    package var steps: [Step]
  }

  /// One step of a script and what the port did on it.
  package struct Step {
    /// The step: a call (`call`), an input (`input`), a wait (`wait`) or a refusal
    /// (`fail`).
    package var step: [String: JSONValue]
    package var result: JSONValue
    package var sent: [Sent]
    /// What the step wrote, the tty layer's mode switches included.
    package var sentWithModes: [Sent]
    package var received: [JSONValue]
    /// The terminal's record of the step (`write`, `failed`, `modes`, `restore`; the
    /// TypeScript port's `raw`), as the transcript has it.
    package var terminal: [JSONValue]
    /// The fields of the received entries that are not events and so are not in
    /// `received`: `key`, `clipboard` and `msg`, one name for each entry that has one.
    package var undecoded: [String]
    /// The received entries that are a key or a clipboard packet, in order, as the
    /// transcript has them: what a program's own parser reads from the bytes the
    /// session hands on.
    package var keysAndClipboard: [JSONValue]
  }

  /// One thing the session wrote to the terminal, outside the tty layer's modes.
  package enum Sent: Equatable {
    case message(verb: String, parameters: [[String]], body: JSONValue)
    case raw([UInt8])
  }

  /// What playing a call did.
  package enum CallPlay {
    /// The call is not played by the function that answered; the reason names it.
    case notPlayable(String)
    /// The call returned `result`, and the value answered with `response`.
    case played(result: JSONValue, response: ProgramSessionResponse)
  }

  /// What a script's playing keeps between steps, for the functions that play calls.
  package struct PlayState {
    /// The surfaces opened so far, as a script's `surface` index names them.
    package var surfaces: [ProgramSession.SurfaceID] = []

    /// A play that has opened nothing.
    package init() {}
  }

  /// How a script played.
  package struct Outcome {
    /// The call or write the script holds that no function plays, if one stopped it.
    package var leftOut: String?
    /// Each difference found: the step, what the port did and what the value did.
    package var differences: [String] = []
  }

  // MARK: Reading

  /// The calls the surfaces' file plays.
  package static let surfaceCalls: Set<String> = [
    "open", "render", "closeSurface", "focus", "reveal", "send", "stylesheet", "scroll",
    "settle", "suspend", "resume",
  ]

  /// The calls the blobs' file plays.
  package static let blobCalls: Set<String> = ["blob", "blobs"]

  /// Every script, in the order of `Oracles/session-scripts.json`, with the steps of
  /// the transcript of the port it follows (the Rust one for a script that follows
  /// neither).
  package static func all() throws -> [Script] {
    let root = URL(filePath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    let data = try Data(contentsOf: root.appending(path: "Oracles/session-scripts.json"))
    let file = try JSONValue(parsing: Array(data))
    guard case .object(let fields) = file, case .array(let entries)? = fields["scripts"]
    else {
      throw Malformed(description: "session-scripts.json holds no scripts")
    }
    let rust = try transcripts("session-transcripts-rust.jsonl")
    let typescript = try transcripts("session-transcripts-typescript.jsonl")
    return try entries.map { entry in
      let name = try ReconcilerVectors.string("script", of: entry)
      let follow = try ReconcilerVectors.string("follow", of: entry)
      guard let steps = (follow == "typescript" ? typescript : rust)[name] else {
        throw Malformed(description: "no transcript of \(name)")
      }
      return Script(name: name, follow: follow, steps: steps)
    }
  }

  /// The steps of each script of a transcript file.
  private static func transcripts(_ name: String) throws -> [String: [Step]] {
    var scripts: [String: [Step]] = [:]
    for line in try ReconcilerVectors.lines(name) {
      let script = try ReconcilerVectors.string("script", of: line)
      guard case .array(let steps) = try ReconcilerVectors.field("steps", of: line) else {
        throw Malformed(description: "\(script) holds no steps")
      }
      scripts[script] = try steps.map(step)
    }
    return scripts
  }

  private static func step(_ json: JSONValue) throws -> Step {
    guard case .object(let step) = try ReconcilerVectors.field("step", of: json) else {
      throw Malformed(description: "a step that is not an object")
    }
    guard case .array(let sent) = try ReconcilerVectors.field("sent", of: json),
      case .array(let received) = try ReconcilerVectors.field("received", of: json)
    else {
      throw Malformed(description: "a step without `sent` and `received`")
    }
    var result = try ReconcilerVectors.field("result", of: json)
    if case .string("caps")? = step["call"], case .object(var fields) = result {
      // The value keeps kinds and features as sets; a port keeps the reply's order.
      for key in ["kinds", "features"] {
        if case .array(let items)? = fields[key] {
          fields[key] = .array(
            items.sorted {
              if case .string(let left) = $0, case .string(let right) = $1 {
                left < right
              } else {
                false
              }
            })
        }
      }
      if case .object(let cell)? = fields["cell"] {
        fields["cell"] = .object(cell.mapValues(Self.whole))
      }
      result = .object(fields)
    }
    return Step(
      step: step, result: result,
      sent: try sent.compactMap { try expectedSent($0, keepingModes: false) },
      sentWithModes: try sent.compactMap { try expectedSent($0, keepingModes: true) },
      received: try received.compactMap(expectedReceived),
      terminal: try terminalEntries(of: json),
      undecoded: received.flatMap(undecodedFields),
      keysAndClipboard: received.filter {
        guard case .object(let fields) = $0 else {
          return false
        }
        return fields["key"] != nil || fields["clipboard"] != nil
      })
  }

  /// Bytes as a transcript writes them: a string, `{"base64": …}`, or parts of
  /// `[bytes, repeat]`.
  package static func bytes(_ json: JSONValue) throws -> [UInt8] {
    switch json {
    case .string(let text):
      return Array(text.utf8)
    case .object(let fields):
      guard case .string(let text)? = fields["base64"],
        let data = Data(base64Encoded: text)
      else {
        throw Malformed(description: "bytes that are an object without base64")
      }
      return Array(data)
    case .array(let parts):
      var bytes: [UInt8] = []
      for part in parts {
        guard case .array(let pair) = part, pair.count == 2,
          case .integer(let count) = pair[1]
        else {
          throw Malformed(description: "a part of bytes that is not [bytes, repeat]")
        }
        let unit = try Self.bytes(pair[0])
        for _ in 0..<count { bytes += unit }
      }
      return bytes
    default:
      throw Malformed(description: "bytes that are neither text, base64 nor parts")
    }
  }

  private static func expectedSent(_ json: JSONValue, keepingModes: Bool) throws -> Sent?
  {
    guard case .object(let fields) = json else {
      throw Malformed(description: "a sent entry that is not an object")
    }
    if let raw = fields["raw"] {
      let bytes = try bytes(raw)
      return !keepingModes && isMode(bytes) ? nil : .raw(bytes)
    }
    guard case .string(let verb)? = fields["verb"],
      case .array(let parameters)? = fields["params"],
      let body = fields["body"]
    else {
      throw Malformed(description: "a sent entry that is neither raw nor a message")
    }
    return .message(
      verb: verb,
      parameters: try parameters.map { pair in
        guard case .array(let pair) = pair else {
          throw Malformed(description: "a parameter that is not a pair")
        }
        return try pair.map { value in
          guard case .string(let text) = value else {
            throw Malformed(description: "a parameter that is not text")
          }
          return text
        }
      },
      body: body)
  }

  /// The event of a received entry; a key or a clipboard packet is the program's own
  /// parser's, so it is none.
  private static func expectedReceived(_ json: JSONValue) throws -> JSONValue? {
    guard case .object(let fields) = json else {
      throw Malformed(description: "a received entry that is not an object")
    }
    return fields["event"]
  }

  /// What a received entry holds that is not an event: `key`, `clipboard` or `msg`.
  private static func undecodedFields(_ json: JSONValue) -> [String] {
    guard case .object(let fields) = json else {
      return []
    }
    return ["key", "clipboard", "msg"].filter { fields[$0] != nil }
  }

  private static func terminalEntries(of json: JSONValue) throws -> [JSONValue] {
    guard case .array(let entries) = try ReconcilerVectors.field("terminal", of: json)
    else {
      throw Malformed(description: "a step whose terminal is not a list")
    }
    return entries
  }

  /// Whether `bytes` are only the tty layer's mode switches.
  private static func isMode(_ bytes: [UInt8]) -> Bool {
    var rest = String(validating: bytes, as: UTF8.self) ?? ""
    let modes = ["\u{1B}[?2004h", "\u{1B}[?2004l", "\u{1B}[>1u", "\u{1B}[<u"]
    while let mode = modes.first(where: rest.hasPrefix) {
      rest.removeFirst(mode.count)
    }
    return rest.isEmpty
  }

  // MARK: Projecting what the value did

  /// The writes' bytes as TSP: each message one entry (the chunks of one joined), each
  /// run of other bytes one entry.
  package static func sent(_ writes: [ProgramSessionWrite]) -> [Sent] {
    sent(bytes: writes.map(\.bytes))
  }

  /// The bytes of writes as TSP, as ``sent(_:)`` reads them.
  package static func sent(bytes writes: [[UInt8]]) -> [Sent] {
    var entries: [Sent] = []
    var raw: [UInt8] = []
    var joining: (verb: String, parameters: [[String]], body: [UInt8])?
    func flushRaw() {
      if !raw.isEmpty {
        entries.append(.raw(raw))
        raw = []
      }
    }
    for write in writes {
      var rest = write[...]
      let introducer = Array("\u{1B}_tsp;".utf8)
      let terminator: [UInt8] = [0x1B, UInt8(ascii: "\\")]
      while !rest.isEmpty {
        guard rest.starts(with: introducer),
          let end = (rest.startIndex...rest.endIndex - 2).first(where: {
            rest[$0] == terminator[0] && rest[$0 + 1] == terminator[1]
          })
        else {
          let next = rest.indices.dropFirst().first {
            rest[$0...].starts(with: introducer)
          }
          raw += rest[..<(next ?? rest.endIndex)]
          rest = rest[(next ?? rest.endIndex)...]
          continue
        }
        flushRaw()
        let piece = pieceOf(Array(rest[(rest.startIndex + introducer.count)..<end]))
        rest = rest[(end + 2)...]
        let chunked = piece.parameters.contains { $0[0] == "c" }
        let more = piece.parameters.contains { $0 == ["m", "1"] }
        let kept = piece.parameters.filter { $0[0] != "c" && $0[0] != "m" }
        if var held = joining {
          held.body += piece.body
          joining = held
        } else {
          joining = (piece.verb, kept, piece.body)
        }
        if !chunked || !more, let done = joining {
          entries.append(
            .message(verb: done.verb, parameters: done.parameters, body: json(done.body)))
          joining = nil
        }
      }
    }
    flushRaw()
    return entries
  }

  /// A message's text between `tsp;` and ST: the verb, its parameters and the body.
  private static func pieceOf(_ text: [UInt8]) -> (
    verb: String, parameters: [[String]], body: [UInt8]
  ) {
    var rest = text[...]
    func segment() -> [UInt8] {
      let end = rest.firstIndex(of: UInt8(ascii: ";")) ?? rest.endIndex
      let taken = Array(rest[..<end])
      rest = rest[min(end + 1, rest.endIndex)...]
      return taken
    }
    let verb = String(validating: segment(), as: UTF8.self) ?? ""
    var parameters: [[String]] = []
    while let next = rest.firstIndex(of: UInt8(ascii: ";")) ?? Optional(rest.endIndex),
      let key = ["c=", "m=", "mime="].first(where: {
        rest[..<next].starts(with: Array($0.utf8))
      })
    {
      let text = String(validating: segment(), as: UTF8.self) ?? ""
      parameters.append([String(key.dropLast()), String(text.dropFirst(key.count))])
    }
    return (verb, parameters, Array(rest))
  }

  private static func json(_ body: [UInt8]) -> JSONValue {
    if body.first == UInt8(ascii: "{"), let value = try? JSONValue(parsing: body) {
      return value
    }
    return .string(String(validating: body, as: UTF8.self) ?? "")
  }

  /// What the program is handed: its events as JSON.
  package static func received(_ inputs: [ProgramSessionInput]) -> [JSONValue] {
    inputs.compactMap {
      if case .event(let routed) = $0 { routed.event.json } else { nil }
    }
  }

  /// How each event the program is handed was routed, against the `sf` and `id` the
  /// event carries: the node must be the event's `id` (none when it has none), and the
  /// surface, when there is one, the event's `sf`. A surface that is none is one that
  /// was closed or gone by then, so the name cannot be checked against the script.
  package static func routingProblems(_ inputs: [ProgramSessionInput]) -> [String] {
    inputs.compactMap { input -> String? in
      guard case .event(let routed) = input,
        case .object(let fields) = routed.event.json
      else {
        return nil
      }
      let node: String? = if case .string(let id)? = fields["id"] { id } else { nil }
      let surface: String? = if case .string(let sf)? = fields["sf"] { sf } else { nil }
      // `visible` is about a pane, and the typed event reads no node: the oracle's
      // script carries an `id` the ports ignore.
      if fields["ev"] != .string("visible"), routed.node != node {
        return "routed to node \(dump(routed.node)) but the event names \(dump(node))"
      }
      if let routedSurface = routed.surface?.wireID, routedSurface != surface {
        return
          "routed to surface \(dump(routedSurface)) but the event names \(dump(surface))"
      }
      return nil
    }
  }

  /// What a read of `fed` leaves for the program's own parser: everything outside the
  /// protocol's replies, events and DA1 answers.
  package static func outsideMessages(_ fed: [UInt8]) -> [UInt8] {
    let text = String(validating: fed, as: UTF8.self) ?? ""
    let stripped = text.replacing(
      /\u{1B}_tsp;.*?\u{1B}\\|\u{1B}\]877;.*?(?:\u{07}|\u{1B}\\)|\u{1B}\[\?[0-9;]*c/
        .dotMatchesNewlines(),
      with: "")
    return Array(stripped.utf8)
  }

  /// A number as an integer when it is whole: the Rust SDK writes a cell as `8.0` and
  /// the TypeScript SDK as `8`, which JSON reads as the same number.
  private static func whole(_ value: JSONValue) -> JSONValue {
    guard case .number(let number) = value else {
      return value
    }
    return whole(number)
  }

  private static func whole(_ number: Double) -> JSONValue {
    number == number.rounded() && abs(number) < 1e15
      ? .integer(Int(number)) : .number(number)
  }

  /// The capabilities as the Rust SDK's `caps` call writes them. `typescript` fills
  /// what the reply left unknown with the TypeScript SDK's defaults (every kind
  /// `expectedKinds` names, 80 columns, a cell of 8 by 16, a dark theme), which
  /// `docs/guides/oracles.md` names for `handshake-minimal-hello`.
  package static func capabilities(
    _ caps: TerminalCapabilities, typescript: Bool = false,
    expectedKinds: [JSONValue] = []
  ) -> JSONValue {
    let cell: JSONValue =
      caps.cell.map { ["w": whole($0.width), "h": whole($0.height)] }
      ?? (typescript ? ["w": 8, "h": 16] : .null)
    let kinds: [JSONValue] =
      caps.kinds.map { $0.map(\.rawValue).sorted().map(JSONValue.string) }
      ?? (typescript ? expectedKinds : [])
    return [
      "term": .string(caps.terminal ?? ""),
      "version": .string(caps.terminalVersion ?? ""),
      "kinds": .array(kinds),
      "features": .array(caps.features.map(\.rawValue).sorted().map(JSONValue.string)),
      "apc": .integer(caps.bodyLimit),
      "credits": .integer(caps.credits),
      "cols": .integer(caps.columns ?? (typescript ? 80 : 0)),
      "cell": cell,
      "dark": .bool(caps.dark ?? typescript),
      "reduceMotion": .bool(caps.reduceMotion),
      "hour12": .bool(caps.hour12),
    ]
  }

  // MARK: Playing

  /// Plays `script`, comparing every step.
  package static func play(_ script: Script) throws -> Outcome {
    var outcome = Outcome()
    var session: ProgramSession?
    var state = PlayState()
    var refusing: [UInt8] = []
    var fed: [UInt8] = []
    var handed: [UInt8] = []
    var startPending = false
    for (index, step) in script.steps.enumerated() {
      var response = ProgramSessionResponse()
      var result: JSONValue = .null
      if case .string(let name)? = step.step["call"] {
        switch name {
        case "start":
          var session0 = ProgramSession(try configuration(of: step.step))
          response = session0.start()
          session = consume session0
          startPending = true
        case "caps":
          result =
            session?.capabilities.map {
              capabilities(
                $0, typescript: script.follow == "typescript",
                expectedKinds: expectedKinds(step.result))
            } ?? .null
        case "close":
          response = session.take()?.close() ?? ProgramSessionResponse()
        case _ where surfaceCalls.contains(name) || blobCalls.contains(name):
          guard var live = session.take() else { continue }
          let play =
            surfaceCalls.contains(name)
            ? playSurfaceCall(step.step, on: &live, state: &state)
            : playBlobCall(step.step, on: &live, state: &state)
          session = consume live
          switch play {
          case .notPlayable(let reason):
            outcome.leftOut = "\(name): \(reason)"
            return outcome
          case .played(let played, let answered):
            result = played
            response = answered
          }
        default:
          outcome.leftOut = "\(name): no function plays it"
          return outcome
        }
      } else if let input = step.step["input"] {
        let input = try bytes(input)
        fed += input
        response = session?.read(input) ?? ProgramSessionResponse()
      } else if case .string(let wait)? = step.step["wait"] {
        let reason: ProgramSessionWait.Reason =
          wait == "hello" ? .helloReply : .undecidedInput
        response = session?.timeOut(reason) ?? ProgramSessionResponse()
      } else if let fail = step.step["fail"] {
        refusing = try bytes(fail)
        continue
      } else {
        throw Malformed(description: "a step of no kind in \(script.name)")
      }
      var refused = false
      var writes = response.writes
      if !refusing.isEmpty {
        guard let write = writes.first(where: { $0.bytes.starts(with: refusing) }) else {
          outcome.leftOut = "a refused write that is the tty layer's"
          return outcome
        }
        writes.removeAll { $0 == write }
        let undone = session?.writeRefused(write.id) ?? ProgramSessionResponse()
        writes += undone.writes
        response.inputs += undone.inputs
        response.waits += undone.waits
        refusing = []
        refused = true
      }
      for input in response.inputs {
        if case .bytes(let bytes) = input { handed += bytes }
        if case .blobs(.held(let have, _)) = input {
          result = .array(have.map(JSONValue.string))
        }
        if case .handshake(let phase) = input, startPending {
          result = .bool(phase == .answered)
          startPending = false
        }
      }
      if refused { result = ["error": "Io"] }
      var problems: [String] = []
      if result != step.result {
        problems.append("result: \(dump(step.result)) but the value gave \(dump(result))")
      }
      let sentNow = sent(writes)
      if sentNow != step.sent {
        problems.append("sent: \(dump(step.sent)) but the value wrote \(dump(sentNow))")
      }
      let receivedNow = received(response.inputs)
      if receivedNow != step.received {
        problems.append(
          "received: \(dump(step.received)) but the value gave \(dump(receivedNow))")
      }
      problems += routingProblems(response.inputs).map { "routing: \($0)" }
      for problem in problems {
        outcome.differences.append("step \(index) \(dump(step.step)): \(problem)")
      }
    }
    if handed != outsideMessages(fed) {
      outcome.differences.append(
        "the bytes handed on, \(handed.count) of them, are not the \(outsideMessages(fed).count) the terminal wrote outside messages"
      )
    }
    return outcome
  }

  private static func dump(_ value: some Any) -> String {
    String(customDumping: value)
  }

  /// The kinds a `caps` result names.
  package static func expectedKinds(_ result: JSONValue) -> [JSONValue] {
    guard case .object(let fields) = result, case .array(let kinds)? = fields["kinds"]
    else {
      return []
    }
    return kinds
  }

  /// The session `start` call's arguments make.
  package static func configuration(of step: [String: JSONValue]) throws
    -> ProgramSession.Configuration
  {
    guard case .string(let app)? = step["app"] else {
      throw Malformed(description: "a start without an app")
    }
    var version: String?
    if case .string(let text)? = step["version"] { version = text }
    var features: [ProgramFeature] = []
    if case .array(let names)? = step["features"] {
      for case .string(let name) in names {
        features.append(ProgramFeature(rawValue: name))
      }
    }
    return ProgramSession.Configuration(
      hello: HelloQuery(versions: [1], app: app, appVersion: version, features: features))
  }
}
