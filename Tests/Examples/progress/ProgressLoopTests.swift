#if os(macOS) || os(Linux) || os(Windows)
  import CustomDump
  import ExampleSupport
  import Foundation
  import TernCore
  import TernSDKTesting
  import TernWire
  import Testing

  @testable import TernSDK
  @testable import progress

  /// The loop over a scripted terminal and a clock whose sleeps return at once: the frames it
  /// writes against the TypeScript example's recording, and what Control-C does.
  @MainActor
  @Suite(.timeLimit(.minutes(1)))
  struct ProgressLoopTests {
    /// What a run wrote, what it returned, and the sleeps it asked the clock for.
    struct Outcome {
      var verbs: [String]
      var opened: String
      var frames: [JSONValue]
      var line: String
      var sleeps: [Duration]
    }

    /// What a run's sleeps were.
    final class Sleeps {
      var durations: [Duration] = []
    }

    /// The frames of the TypeScript recording, as its `f` messages carried them.
    static let recorded = [
      #"{"sf":"s1","s":1,"ops":[["add","main","s1",null,{"id":"main","k":"col","c":[{"id":"main.build","k":"card","p":{"head":"Building tern-sdk","status":"running","tone":"accent","key":"build"},"c":[{"id":"main.build.now","k":"row","p":{"gap":"md","key":"now"},"c":[{"id":"main.build.now.spin","k":"spinner","p":{"style":"dots","label":"Resolving","key":"spin"}},{"id":"main.build.now.time","k":"elapsed","p":{"age":0,"key":"time"}}]},{"id":"main.build.log","k":"ansi","p":{"text":"","key":"log"}},{"id":"main.build.bar","k":"progress","p":{"value":0,"label":"0/6","key":"bar"}}]}]}]]}"#,
      #"{"sf":"s1","s":2,"ops":[["text","main.build.log","replace","\u001b[2m12:00:00\u001b[0m Resolving..."]]}"#,
      #"{"sf":"s1","s":3,"ops":[["set","main.build.bar",{"value":0.16666666666666666,"label":"1/6"}],["text","main.build.log","append"," \u001b[32mok\u001b[0m\r\n"],["set","main.build.now.spin",{"label":"Fetching"}]]}"#,
      #"{"sf":"s1","s":4,"ops":[["text","main.build.log","append","\u001b[2m12:00:00\u001b[0m Fetching..."]]}"#,
      #"{"sf":"s1","s":5,"ops":[["set","main.build.bar",{"value":0.3333333333333333,"label":"2/6"}],["text","main.build.log","append"," \u001b[32mok\u001b[0m\r\n"],["set","main.build.now.spin",{"label":"Compiling"}]]}"#,
      #"{"sf":"s1","s":6,"ops":[["text","main.build.log","append","\u001b[2m12:00:00\u001b[0m Compiling..."]]}"#,
      #"{"sf":"s1","s":7,"ops":[["set","main.build.bar",{"value":0.5,"label":"3/6"}],["text","main.build.log","append"," \u001b[32mok\u001b[0m\r\n"],["set","main.build.now.spin",{"label":"Linking"}]]}"#,
      #"{"sf":"s1","s":8,"ops":[["text","main.build.log","append","\u001b[2m12:00:01\u001b[0m Linking..."]]}"#,
      #"{"sf":"s1","s":9,"ops":[["set","main.build.bar",{"value":0.6666666666666666,"label":"4/6"}],["text","main.build.log","append"," \u001b[32mok\u001b[0m\r\n"],["set","main.build.now.spin",{"label":"Testing"}]]}"#,
      #"{"sf":"s1","s":10,"ops":[["text","main.build.log","append","\u001b[2m12:00:01\u001b[0m Testing..."]]}"#,
      #"{"sf":"s1","s":11,"ops":[["set","main.build.bar",{"value":0.8333333333333334,"label":"5/6"}],["text","main.build.log","append"," \u001b[32mok\u001b[0m\r\n"],["set","main.build.now.spin",{"label":"Packaging"}]]}"#,
      #"{"sf":"s1","s":12,"ops":[["text","main.build.log","append","\u001b[2m12:00:02\u001b[0m Packaging..."]]}"#,
      #"{"sf":"s1","s":13,"ops":[["set","main.build.bar",{"value":1,"label":"6/6"}],["text","main.build.log","append"," \u001b[32mok\u001b[0m\r\n"],["set","main.build.now.spin",{"label":"Finishing"}]]}"#,
      #"{"sf":"s1","s":14,"ops":[["set","main.build",{"status":"done","tone":"success"}],["set","main.build.now.time",{"stopped":2700,"age":null}],["del","main.build.now.spin"],["add","main.build.now.spin","main.build.now","main.build.now.time",{"id":"main.build.now.spin","k":"text","p":{"key":"spin","text":"Finished"}}]]}"#,
    ]

    /// The reply that makes the terminal Tern, with credits enough that no frame waits.
    static let hello = Array(
      ("\u{1B}_tsp;r;"
        + #"{"r":"hello","v":1,"term":"tern","ver":"0.4.3","#
        + #""kinds":["ansi","card","col","elapsed","progress","row","spinner","text"],"#
        + #""features":["flow","styles"],"apc":65536,"credits":1000,"cols":100,"#
        + #""dark":false,"reduceMotion":false}"# + "\u{1B}\\").utf8)

    /// `value` with every integer a number, since JavaScript cannot tell a `0` from a `0.0`
    /// and the recording's frames say `"value":0` where this SDK writes `"value":0.0`.
    static func numbers(_ value: JSONValue) -> JSONValue {
      switch value {
      case .integer(let integer): .number(Double(integer))
      case .array(let elements): .array(elements.map(numbers))
      case .object(let fields): .object(fields.mapValues(numbers))
      default: value
      }
    }

    /// The recording's frames, read as JSON.
    static func recordedFrames() throws -> [JSONValue] {
      try recorded.map { numbers(try JSONValue(parsing: Array($0.utf8))) }
    }

    /// A run of the build under the pinned clock. After the frame whose number is
    /// `keyAfterFrame`, the terminal sends `key`, and the sleep that follows waits until the
    /// session's loop has taken it: the scripted terminal's steps are all taken, and a scripted
    /// read returns without suspending, so the loop has set its flag before the sleep ends.
    static func play(sending key: [UInt8] = [], afterFrame keyAfterFrame: Int = 2)
      async throws -> Outcome
    {
      var frames = 0
      let terminal = ScriptedTerminal(steps: [.bytes(hello)], wakes: true) { bytes in
        guard bytes.starts(with: Array("\u{1B}_tsp;f;".utf8)) else {
          return []
        }
        frames += 1
        guard !key.isEmpty, frames == keyAfterFrame else {
          return []
        }
        return [.bytes(key)]
      }
      let log = terminal.log
      let pending = terminal.pending
      let terminalClock = terminal.clock
      var held: ScriptedTerminal? = terminal
      let session = try #require(
        try await Session<Never>.connect(
          .init(hello: .init(versions: [1], app: "progress")), environment: [:],
          isTerminal: { true }, tmux: { _ in nil },
          terminal: { () throws(TerminalError) -> ScriptedTerminal in
            guard let taken = held.take() else {
              throw .notATerminal
            }
            return taken
          }, clock: terminalClock, modes: []))
      let sleeps = Sleeps()
      let clock = ExampleClock(
        environment: ["TERN_EXAMPLE_NOW": "2026-08-29T12:00:00Z"]) { duration in
          sleeps.durations.append(duration)
          if !key.isEmpty, sleeps.durations.count == 1 {
            while !pending.steps.isEmpty {
              await Task.yield()
            }
          }
        }
      let line = try await run(session, clock: clock, started: clock.now)
      return try Outcome(
        verbs: messages(of: log).map(\.verb),
        opened: messages(of: log).first { $0.verb == "o" }?.body ?? "",
        frames: messages(of: log).filter { $0.verb == "f" }.map {
          numbers(try JSONValue(parsing: Array($0.body.utf8)))
        },
        line: line, sleeps: sleeps.durations)
    }

    /// The protocol messages `log` holds after the `hello` query, as verb and body.
    static func messages(of log: ScriptedTerminal.Log) -> [(verb: String, body: String)] {
      let bytes = log.entries.flatMap { entry -> [UInt8] in
        guard case .wrote(let bytes) = entry else {
          return []
        }
        return bytes
      }
      let text = String(bytes: bytes, encoding: .utf8) ?? ""
      var found: [(verb: String, body: String)] = []
      for piece in text.split(separator: "\u{1B}_tsp;") {
        guard let end = piece.firstRange(of: "\u{1B}\\") else {
          continue
        }
        let message = piece[..<end.lowerBound]
        guard let separator = message.firstIndex(of: ";") else {
          continue
        }
        found.append(
          (
            String(message[..<separator]),
            String(message[message.index(after: separator)...])
          ))
      }
      return found
    }

    /// A run to the end writes the recording's 14 frames, between the surface it opens and
    /// the one it closes, sleeps six times for 450 ms, and returns the line printed after.
    @Test func `a run to the end writes the recording's 14 frames and closes`()
      async throws
    {
      let outcome = try await Self.play()

      expectNoDifference(
        outcome.verbs, ["q", "o"] + Array(repeating: "f", count: 14) + ["x"])
      expectNoDifference(outcome.opened, #"{"id":"s1","mode":"flow"}"#)
      expectNoDifference(outcome.frames, try Self.recordedFrames())
      expectNoDifference(outcome.sleeps, Array(repeating: .milliseconds(450), count: 6))
      expectNoDifference(outcome.line, "Done in 2.7s")
    }

    /// Control-C read while the first step sleeps lets that step end, draws the finished card
    /// at once with 450 ms on its clock, closes, and returns `Stopped.`. TypeScript stops on
    /// any key named `c` with Control held, so Shift, Option and Command with it stop too, in
    /// the kitty encoding and as the legacy Escape-prefixed byte.
    @Test(arguments: [
      [0x03], [0x1B, 0x03], Array("\u{1B}[99;5u".utf8), Array("\u{1B}[99;6u".utf8),
      Array("\u{1B}[99;7u".utf8), Array("\u{1B}[99;13u".utf8),
    ])
    func `Control-C between two steps stops the build after that step`(key: [UInt8])
      async throws
    {
      let outcome = try await Self.play(sending: key)

      expectNoDifference(outcome.verbs, ["q", "o", "f", "f", "f", "f", "x"])
      expectNoDifference(
        Array(outcome.frames.prefix(3)),
        Array(try Self.recordedFrames().prefix(3)))
      let last = try #require(outcome.frames.last)
      guard case .object(let fields) = last, case .array(let ops)? = fields["ops"] else {
        Issue.record("the last frame has no ops: \(last)")
        return
      }
      for op: JSONValue in [
        ["set", "main.build", ["status": "done", "tone": "success"]],
        ["set", "main.build.now.time", ["stopped": 450, "age": nil]],
        ["set", "main.build.bar", ["value": 1.0, "label": "6/6"]],
        [
          "add", "main.build.now.spin", "main.build.now", "main.build.now.time",
          [
            "id": "main.build.now.spin", "k": "text",
            "p": ["key": "spin", "text": "Finished"],
          ],
        ],
      ] {
        #expect(
          ops.map(Self.numbers).contains(Self.numbers(op)), "the last frame lacks \(op)")
      }
      expectNoDifference(outcome.sleeps, [.milliseconds(450)])
      expectNoDifference(outcome.line, "Stopped.")
    }

    /// A key that is not Control-C, `c` alone or with Shift or Option, and Control-D, changes
    /// nothing.
    @Test(arguments: [
      [UInt8(ascii: "c")], [0x04], Array("\u{1B}[99;2u".utf8), Array("\u{1B}[99;3u".utf8),
    ])
    func `a key that is not Control-C leaves the run alone`(key: [UInt8]) async throws {
      let outcome = try await Self.play(sending: key)

      expectNoDifference(outcome.frames, try Self.recordedFrames())
      expectNoDifference(outcome.line, "Done in 2.7s")
    }

    /// A write that fails during the run ends it with that error, after the session is
    /// closed, the input modes reset and the terminal restored, and with the session's
    /// input ended, so nothing still reads it.
    @Test func `a failed write closes the session and restores the terminal`()
      async throws
    {
      let terminal = ScriptedTerminal(
        steps: [.bytes(Self.hello)], refusing: [Array("\u{1B}_tsp;f;".utf8)], wakes: true)
      let log = terminal.log
      let terminalClock = terminal.clock
      var held: ScriptedTerminal? = terminal
      let session = try #require(
        try await Session<Never>.connect(
          .init(hello: .init(versions: [1], app: "progress")), environment: [:],
          isTerminal: { true }, tmux: { _ in nil },
          terminal: { () throws(TerminalError) -> ScriptedTerminal in
            guard let taken = held.take() else {
              throw .notATerminal
            }
            return taken
          }, clock: terminalClock, modes: [.bracketedPaste, .kittyKeyboard]))
      let clock = ExampleClock(
        environment: ["TERN_EXAMPLE_NOW": "2026-08-29T12:00:00Z"]) { _ in }

      await #expect(throws: SessionError.self) {
        try await run(session, clock: clock, started: clock.now)
      }

      #expect(
        log.entries.contains(
          .wrote(TerminalModes([.bracketedPaste, .kittyKeyboard]).resets)))
      #expect(log.entries.last == .restored)
      #expect(
        log.entries.contains {
          if case .refused = $0 {
            return true
          }
          return false
        })
      #expect(Self.messages(of: log).map(\.verb).last == "x")
      var inputs = 0
      for try await _ in session {
        inputs += 1
      }
      #expect(inputs == 0)
    }

    /// A write the read loop makes, here a frame that an `ack` releases and the terminal
    /// refuses, fails the watcher, and the run ends with that error: it awaits the watcher
    /// rather than leaving it, so the error is not lost and `Done in 2.7s` not returned.
    @Test func `a write the read loop makes fails and the run ends with that error`()
      async throws
    {
      let hello = Array(
        (String(bytes: Self.hello, encoding: .utf8) ?? "")
          .replacingOccurrences(of: "\"credits\":1000", with: "\"credits\":1").utf8)
      let terminal = ScriptedTerminal(steps: [.bytes(hello)], wakes: true)
      let log = terminal.log
      let pending = terminal.pending
      let terminalClock = terminal.clock
      var held: ScriptedTerminal? = terminal
      let session = try #require(
        try await Session<Never>.connect(
          .init(hello: .init(versions: [1], app: "progress")), environment: [:],
          isTerminal: { true }, tmux: { _ in nil },
          terminal: { () throws(TerminalError) -> ScriptedTerminal in
            guard let taken = held.take() else {
              throw .notATerminal
            }
            return taken
          }, clock: terminalClock, modes: []))
      let sleeps = Sleeps()
      let clock = ExampleClock(
        environment: ["TERN_EXAMPLE_NOW": "2026-08-29T12:00:00Z"]) { duration in
          sleeps.durations.append(duration)
          guard sleeps.durations.count == 1 else {
            return
          }
          pending.refusals = [Array("\u{1B}_tsp;f;".utf8)]
          pending.steps.append(
            .bytes(
              Array("\u{1B}_tsp;e;{\"ev\":\"ack\",\"sf\":\"s1\",\"s\":1}\u{1B}\\".utf8)))
          _ = try? await session.takeStaleSurfaces()
          while !pending.steps.isEmpty {
            await Task.yield()
          }
        }

      await #expect(throws: (any Error).self) {
        try await run(session, clock: clock, started: clock.now)
      }

      #expect(
        log.entries.contains {
          if case .refused = $0 {
            return true
          }
          return false
        })
    }
  }
#endif
