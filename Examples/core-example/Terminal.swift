#if os(macOS) || os(Linux)
  import Foundation

  /// A terminal in raw mode: the program reads each key as it comes and the terminal
  /// echoes nothing, which a program that owns its terminal sets before it draws.
  /// `tcgetattr` and `tcsetattr` take pointers, which strict memory safety refuses
  /// without an `unsafe` expression, so this runs `stty` on the inherited standard input.
  /// `Process` starts the child in a process group of its own, and a background group
  /// that changes the controlling terminal's modes is stopped by SIGTTOU; so `stty` runs
  /// under `sh`, which ignores that signal and passes the ignoring on through `exec`.
  struct RawMode {
    private let saved: String

    /// Puts the terminal in raw mode; nil when standard input is not a terminal.
    static func enter() -> Self? {
      guard let saved = stty(["-g"]) else {
        return nil
      }
      let mode = Self(saved: saved)
      guard stty(["raw", "-echo"]) != nil else {
        mode.restore()
        return nil
      }
      return mode
    }

    /// What `stty` printed, or nil when it failed or could not run.
    private static func stty(_ arguments: [String]) -> String? {
      let process = Process()
      process.executableURL = URL(fileURLWithPath: "/bin/sh")
      process.arguments = ["-c", "trap '' TTOU; exec stty \"$@\"", "sh"] + arguments
      let output = Pipe()
      process.standardOutput = output
      process.standardError = FileHandle.nullDevice
      do {
        try process.run()
      } catch {
        return nil
      }
      let printed = output.fileHandleForReading.readDataToEndOfFile()
      process.waitUntilExit()
      guard process.terminationStatus == 0 else {
        return nil
      }
      return String(bytes: printed, encoding: .utf8)?
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Puts the terminal back as `enter()` found it.
    func restore() {
      _ = Self.stty([saved])
    }
  }

  /// What the terminal writes to standard input, in order, as it comes: `DispatchIO`
  /// hands over each read of at least one byte, and a read error, which Linux gives where
  /// macOS gives the end of the file once a terminal has gone, ends the stream as the end
  /// of input does. `FileHandle.availableData` traps on that error on Linux.
  func standardInputStream() -> AsyncStream<[UInt8]> {
    let (stream, continuation) = AsyncStream.makeStream(of: [UInt8].self)
    let queue = DispatchQueue(label: "core-example.standard-input")
    let channel = DispatchIO(
      type: .stream, fileDescriptor: STDIN_FILENO, queue: queue
    ) { _ in }
    channel.setLimit(lowWater: 1)
    channel.read(offset: 0, length: Int.max, queue: queue) { done, data, error in
      if let data, !data.isEmpty, case .terminated = continuation.yield([UInt8](data)) {
        channel.close(flags: .stop)
        return
      }
      if done || error != 0 {
        continuation.finish()
      }
    }
    return stream
  }

  /// Prints one plain line, the way a program that is not drawing does.
  func printPlainLine(_ line: String) {
    _ = writeToStandardOutput(Array((line + "\n").utf8))
  }

  /// What the terminal is sent: whether it took all the bytes.
  func writeToStandardOutput(_ bytes: [UInt8]) -> Bool {
    do {
      try FileHandle.standardOutput.write(contentsOf: Data(bytes))
      return true
    } catch {
      return false
    }
  }
#endif
