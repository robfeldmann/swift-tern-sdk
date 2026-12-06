#if os(macOS) || os(Linux) || os(Windows)
  import CustomDump
  import Foundation
  import TernCore
  import TernWire
  import Testing

  @testable import TernSDK

  /// The recorder that appends to a file.
  @Suite
  struct SessionRecorderFileTests {
    /// A folder of the test's own, removed when the test ends.
    private static func inFolder(_ body: (String) throws -> Void) throws {
      let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("session-recorder-\(UUID().uuidString)")
      try FileManager.default.createDirectory(
        at: folder, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: folder) }
      try body(folder.path)
    }

    /// The lines of the file at `path`.
    private static func lines(at path: String) throws -> [String] {
      try String(contentsOfFile: path, encoding: .utf8)
        .split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(
          String.init)
    }

    @Test
    func `a recorder creates the file, and a second one appends after the first's lines`()
      throws
    {
      try Self.inFolder { folder in
        let path = folder + "/session.jsonl"
        let writes = try SessionRecorderTests.writes()
        var first = try SessionRecorder(path: path)
        first.sent(writes[0])
        first.received(SessionRecorderTests.bytes(SessionRecorderTests.helloReply))
        var second = try SessionRecorder(path: path)
        second.sent(writes[1])
        let lines = try SessionRecorderTests.read(Self.lines(at: path))
        expectNoDifference(
          lines.map { [$0.direction, $0.verb] },
          [["out", "q"], ["in", "r"], ["out", "o"]])
      }
    }

    @Test
    func `a recorder stamps its lines with the wall clock in milliseconds`() throws {
      try Self.inFolder { folder in
        let path = folder + "/session.jsonl"
        let before = Int(Date().timeIntervalSince1970 * 1_000)
        let write = try SessionRecorderTests.writes()[0]
        var recorder = try SessionRecorder(path: path)
        recorder.sent(write)
        let after = Int(Date().timeIntervalSince1970 * 1_000)
        let line = try #require(
          try SessionRecorderTests.read(Self.lines(at: path)).first)
        #expect((before...after).contains(line.time))
      }
    }

    @Test
    func `a path in a folder that is not there is refused with the system's code`() throws
    {
      try Self.inFolder { folder in
        #expect(throws: TerminalError.system(.record, code: Int(ENOENT))) {
          _ = try SessionRecorder(path: folder + "/missing/session.jsonl")
        }
      }
    }

    @Test
    func `a recording that exists keeps its lines and gains the new ones`() throws {
      try Self.inFolder { folder in
        let path = folder + "/session.jsonl"
        try "old line\n".write(toFile: path, atomically: true, encoding: .utf8)
        var recorder = try SessionRecorder(path: path)
        recorder.sent(try SessionRecorderTests.writes()[0])
        let lines = try Self.lines(at: path)
        #expect(lines.count == 2)
        #expect(lines.first == "old line")
        #expect(lines.last?.contains("\"verb\":\"q\"") == true)
      }
    }

    @Test
    func `two recorders on one path lose no line when they write in turn`() throws {
      try Self.inFolder { folder in
        let path = folder + "/session.jsonl"
        let writes = try SessionRecorderTests.writes()
        var first = try SessionRecorder(path: path)
        var second = try SessionRecorder(path: path)
        first.sent(writes[0])
        second.sent(writes[1])
        first.sent(writes[2])
        second.sent(writes[3])
        first.sent(writes[0])
        let lines = try SessionRecorderTests.read(Self.lines(at: path))
        expectNoDifference(
          lines.map(\.verb), ["q", "o", "b", "f", "q"])
      }
    }

    #if !os(Windows)
      @Test(.enabled(if: getuid() != 0, "root writes where others cannot"))
      func `a folder that cannot be written is refused with access denied`() throws {
        try Self.inFolder { folder in
          let attributes = FileManager.default
          try attributes.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
          defer {
            try? attributes.setAttributes(
              [.posixPermissions: 0o755], ofItemAtPath: folder)
          }
          #expect(throws: TerminalError.system(.record, code: Int(EACCES))) {
            _ = try SessionRecorder(path: folder + "/session.jsonl")
          }
        }
      }

      @Test
      func `a path that is a folder is refused as a folder`() throws {
        try Self.inFolder { folder in
          #expect(throws: TerminalError.system(.record, code: Int(EISDIR))) {
            _ = try SessionRecorder(path: folder)
          }
        }
      }
    #endif
  }
#endif
