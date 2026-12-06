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
    func `a path that is a folder is refused`() throws {
      try Self.inFolder { folder in
        do throws(TerminalError) {
          _ = try SessionRecorder(path: folder)
          Issue.record("a folder opened as a recording")
        } catch {
          guard case .system(.record, let code) = error else {
            Issue.record("another error: \(error)")
            return
          }
          #expect(code != 0)
        }
      }
    }
  }
#endif
