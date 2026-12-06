#if os(macOS) || os(Linux) || os(Windows)
  import CTernTty
  import CustomDump
  import Foundation
  import Testing

  @testable import TernSDK

  /// The C target's calls that every system with a tty runs the same: the console text's
  /// conversion, which Windows reads with, and the recording file's open, write and close.
  @Suite
  struct TtyCallTests {
    private static func utf8(
      held: UInt16, _ units: some Collection<UInt16>, capacity: Int = 64
    ) -> (bytes: [UInt8], held: UInt16) {
      let units = Array(units)
      var bytes = [UInt8](repeating: 0, count: capacity)
      var span = bytes.mutableSpan
      let result = tern_tty_utf16_to_utf8(held, units.span, &span)
      return (Array(bytes[..<result.count]), result.held)
    }

    /// UTF-16 to UTF-8 as Rust's `console_text_reaches_the_program_as_utf8` asks: a
    /// surrogate pair split across two reads arrives whole, and an unpaired surrogate
    /// becomes U+FFFD.
    @Test
    func `console text reaches the program as UTF-8, a split pair whole`() {
      let text = Array("é😀a".utf16)
      let first = Self.utf8(held: 0, text[..<2])
      expectNoDifference(first.bytes, Array("é".utf8))
      #expect(first.held == text[1])
      let second = Self.utf8(held: first.held, text[2...])
      expectNoDifference(second.bytes, Array("😀a".utf8))
      #expect(second.held == 0)
      let unpaired = Self.utf8(held: 0, [0xDC00, 0x62, 0xD800, 0x63])
      expectNoDifference(unpaired.bytes, Array("\u{FFFD}b\u{FFFD}c".utf8))
    }

    /// What does not fit is dropped a whole character at a time.
    @Test
    func `console text that does not fit is dropped a character at a time`() {
      let result = Self.utf8(held: 0, Array("aé€".utf16), capacity: 4)
      expectNoDifference(result.bytes, Array("aé".utf8))
    }

    /// The recording's file: created when missing, appended to after, and a path the
    /// system cannot take refused with its code.
    @Test
    func
      `open append creates the file, then appends, and refuses what the system cannot take`()
      throws
    {
      let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("tty-tests-\(UUID().uuidString)")
      try FileManager.default.createDirectory(
        at: folder, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: folder) }
      let path = folder.appendingPathComponent("récord.jsonl").path
      for line in ["one\n", "two\n"] {
        let descriptor = tern_tty_open_append(Array(path.utf8).span)
        #expect(descriptor >= 0)
        #expect(tern_tty_write(descriptor, Array(line.utf8).span) == 0)
        #expect(tern_tty_close_descriptor(descriptor) == 0)
      }
      let written = try String(contentsOfFile: path, encoding: .utf8)
      #expect(written == "one\ntwo\n")
      #expect(tern_tty_open_append(Array("a\0b".utf8).span) == -EINVAL)
      let long = [UInt8](repeating: UInt8(ascii: "a"), count: 100_000)
      #expect(tern_tty_open_append(long.span) == -ENAMETOOLONG)
      let missing = folder.appendingPathComponent("no/such/folder").path
      #expect(tern_tty_open_append(Array(missing.utf8).span) == -ENOENT)
      #expect(tern_tty_open_append(Array(folder.path.utf8).span) < 0)
    }

    #if os(Linux)
      /// The kernel's own list of the process's descriptors: the file opened for appending
      /// is closed on `exec`, appends, and is gone once closed. Other tests may take the
      /// number once it is free, so the check is that it no longer names the file.
      @Test
      func `an appended file's descriptor closes on exec, and a close ends it`() throws {
        let path = FileManager.default.temporaryDirectory
          .appendingPathComponent("tty-tests-\(UUID().uuidString).jsonl").path
        defer { try? FileManager.default.removeItem(atPath: path) }
        let descriptor = tern_tty_open_append(Array(path.utf8).span)
        try #require(descriptor >= 0)
        let info = try String(
          contentsOfFile: "/proc/self/fdinfo/\(descriptor)", encoding: .utf8)
        let flags = info.split(separator: "\n").first { $0.hasPrefix("flags:") }
          .flatMap {
            Int(
              $0.dropFirst("flags:".count).trimmingCharacters(in: .whitespaces), radix: 8)
          }
        let wanted = Int(O_CLOEXEC | O_APPEND | O_WRONLY)
        #expect(flags.map { $0 & wanted } == wanted)
        let link = "/proc/self/fd/\(descriptor)"
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link) == path)
        #expect(tern_tty_close_descriptor(descriptor) == 0)
        #expect(
          (try? FileManager.default.destinationOfSymbolicLink(atPath: link)) != path)
      }
    #endif
  }
#endif

#if os(macOS) || os(Linux)
  #if DEBUG
    import CTernTtyTestHooks
  #endif

  /// The tty over a pseudo-terminal: ownership, raw mode and its undoing, the resets, the
  /// reads, the wake, the writes and the size. One tty is open at a time in a process, so
  /// the tests run one after another.
  @Suite(.serialized)
  struct TtyTests {
    /// A pseudo-terminal the test holds: the controller plays the terminal emulator.
    final class Pty {
      let controller: Int32
      let device: Int32
      let number: Int32

      var modes: tern_tty_modes { tern_tty_modes_of(device) }

      init() throws {
        let pty = tern_tty_pty_open()
        try #require(pty.code == 0)
        controller = pty.controller
        device = pty.device
        number = pty.number
      }

      func open() throws(TerminalError) -> Tty {
        try Tty(input: device, output: device)
      }

      /// What the program wrote, waiting up to `milliseconds` for the first of it.
      func written(within milliseconds: Int32 = 1_000) -> [UInt8] {
        var bytes: [UInt8] = []
        var wait = milliseconds
        while true {
          var buffer = [UInt8](repeating: 0, count: 256)
          var span = buffer.mutableSpan
          let count = tern_tty_pty_read(controller, &span, wait)
          guard count > 0 else {
            return bytes
          }
          bytes += buffer[..<Int(count)]
          wait = 50
        }
      }

      func type(_ text: String) {
        #expect(tern_tty_write(controller, Array(text.utf8).span) == 0)
      }

      deinit {
        _ = tern_tty_close_descriptor(device)
        _ = tern_tty_close_descriptor(controller)
      }
    }

    static let bothResets = TerminalModes([.bracketedPaste, .kittyKeyboard]).resets

    /// The signal a Swift trap such as `fatalError` raises.
    #if arch(x86_64)
      static let trap = SIGILL
    #else
      static let trap = SIGTRAP
    #endif

    /// The modes the program sets, without `PENDIN`: the kernel sets that one itself when
    /// a terminal goes back from raw to line mode, to retype what is pending.
    private static func flags(_ modes: tern_tty_modes) -> [UInt64] {
      let local = modes.local & ~UInt64(PENDIN)
      return [modes.input, modes.output, modes.control, local, UInt64(modes.code)]
    }

    /// Rust's `tty_ownership_is_exclusive_and_released_by_drop` and TypeScript's
    /// `second session cannot acquire`: a second open while one holds the terminal is
    /// refused, and a restore frees it.
    @Test
    func `a second open is refused while one holds the terminal, and a restore frees it`()
      throws
    {
      let pty = try Pty()
      var tty = try pty.open()
      #expect(throws: TerminalError.inUse) { _ = try pty.open() }
      try tty.restore()
      var again = try pty.open()
      try again.restore()
    }

    /// A drop frees the terminal as a restore does.
    @Test
    func `a drop frees the terminal as a restore does`() throws {
      let pty = try Pty()
      do { _ = try pty.open() }
      var again = try pty.open()
      try again.restore()
    }

    /// A pipe is not a terminal, and the refusal leaves the terminal free.
    @Test
    func `a pipe is not a terminal, and the refusal leaves the terminal free`() throws {
      let pipe = Pipe()
      let input = pipe.fileHandleForReading.fileDescriptor
      let output = pipe.fileHandleForWriting.fileDescriptor
      #expect(throws: TerminalError.notATerminal) {
        _ = try Tty(input: input, output: output)
      }
      let pty = try Pty()
      var tty = try pty.open()
      try tty.restore()
    }

    /// Raw mode is on while the tty is open and the old modes are back after it.
    @Test
    func `raw mode is on while open and the old modes are back after`() throws {
      let pty = try Pty()
      let before = pty.modes
      var tty = try pty.open()
      let raw = pty.modes
      #expect(raw.local & UInt64(ECHO | ICANON | ISIG | IEXTEN) == 0)
      #expect(raw.input & UInt64(ICRNL | IXON) == 0)
      #expect(raw.output == before.output)
      try tty.restore()
      expectNoDifference(Self.flags(pty.modes), Self.flags(before))
    }

    /// The resets of the modes last noted come before raw mode is undone.
    @Test
    func `a restore writes the resets of the modes last noted`() throws {
      let pty = try Pty()
      var tty = try pty.open()
      tty.noteModes([.bracketedPaste, .kittyKeyboard])
      try tty.restore()
      expectNoDifference(pty.written(), Self.bothResets)
    }

    /// A restore after the modes were turned off writes no reset.
    @Test
    func `a restore after the modes were turned off writes no reset`() throws {
      let pty = try Pty()
      var tty = try pty.open()
      tty.noteModes([.bracketedPaste])
      tty.noteModes([])
      try tty.restore()
      expectNoDifference(pty.written(within: 50), [])
    }

    /// A tty dropped by a thrown `try` writes the resets and undoes raw mode.
    @Test
    func `a tty dropped by a thrown try writes the resets and undoes raw mode`() throws {
      struct Thrown: Error {}
      let pty = try Pty()
      let before = pty.modes
      #expect(throws: Thrown.self) {
        var tty = try pty.open()
        tty.noteModes([.bracketedPaste, .kittyKeyboard])
        throw Thrown()
      }
      expectNoDifference(pty.written(), Self.bothResets)
      expectNoDifference(Self.flags(pty.modes), Self.flags(before))
    }

    /// A second restore does nothing, and the drop after it writes nothing.
    @Test
    func `a second restore does nothing, and the drop after it writes nothing`() throws {
      let pty = try Pty()
      do {
        var tty = try pty.open()
        tty.noteModes([.bracketedPaste])
        try tty.restore()
        try tty.restore()
      }
      expectNoDifference(pty.written(), TerminalModes.bracketedPaste.resets)
      expectNoDifference(pty.written(within: 50), [])
    }

    /// A read gives what was typed; a quiet terminal times out.
    @Test
    func `a read gives what was typed, and a quiet terminal times out`() async throws {
      let pty = try Pty()
      var tty = try pty.open()
      defer { try? tty.restore() }
      #expect(try await tty.read(timeout: .milliseconds(20)) == .timedOut)
      #expect(try await tty.read(timeout: .zero) == .timedOut)
      pty.type("a\r")
      #expect(try await tty.read(timeout: .seconds(5)) == .bytes(Array("a\r".utf8)))
    }

    /// Wakes before a read count once; a wake from another task ends a read with no
    /// limit.
    @Test
    func `wakes before a read count once, and a wake from another task ends a read`()
      async throws
    {
      let pty = try Pty()
      var tty = try pty.open()
      defer { try? tty.restore() }
      let waker = TtyWaker()
      waker.wake()
      waker.wake()
      #expect(try await tty.read(timeout: nil) == .woken)
      #expect(try await tty.read(timeout: .milliseconds(20)) == .timedOut)
      let task = Task {
        try await Task.sleep(for: .milliseconds(50))
        waker.wake()
      }
      #expect(try await tty.read(timeout: nil) == .woken)
      try await task.value
    }

    /// The driver's close drains through wakes until its deadline, which ends only if a
    /// read that returns a wake consumes it: a pending wake gives one `.woken` to reads with
    /// a timeout, and the next read waits out its timeout.
    @Test
    func `a read with a timeout consumes a pending wake, and the next one times out`()
      async throws
    {
      let pty = try Pty()
      var tty = try pty.open()
      defer { try? tty.restore() }
      let waker = TtyWaker()
      waker.wake()
      waker.wake()
      waker.wake()
      #expect(try await tty.read(timeout: .milliseconds(50)) == .woken)
      let start = ContinuousClock.now
      #expect(try await tty.read(timeout: .milliseconds(50)) == .timedOut)
      #expect(ContinuousClock.now - start >= .milliseconds(40))
      #expect(try await tty.read(timeout: .zero) == .timedOut)
    }

    /// A wake left from a session before does not end the next one's first read.
    @Test
    func `an open drops a wake left from before`() async throws {
      let pty = try Pty()
      do {
        var tty = try pty.open()
        tty.waker?.wake()
        try tty.restore()
      }
      var tty = try pty.open()
      defer { try? tty.restore() }
      #expect(try await tty.read(timeout: .milliseconds(20)) == .timedOut)
    }

    /// A write reaches the terminal whole.
    @Test
    func `a write reaches the terminal whole`() async throws {
      let pty = try Pty()
      var tty = try pty.open()
      defer { try? tty.restore() }
      try await tty.write(Array("hello".utf8))
      expectNoDifference(pty.written(), Array("hello".utf8))
    }

    /// The size follows the terminal's.
    @Test
    func `the size follows the terminal's`() throws {
      let pty = try Pty()
      var tty = try pty.open()
      defer { try? tty.restore() }
      #expect(tern_tty_pty_resize(pty.controller, 120, 40) == 0)
      #expect(tty.size == TerminalSize(columns: 120, rows: 40))
      #expect(tern_tty_pty_resize(pty.controller, 80, 24) == 0)
      #expect(tty.size == TerminalSize(columns: 80, rows: 24))
    }

    #if DEBUG
      /// Go's `TestRawSetupFailureRollsBack` and Python's
      /// `test_cleanup_is_armed_before_raw_setup_and_rolls_back`: a refused raw mode throws
      /// its code, leaves the modes as they were, and frees the terminal.
      @Test
      func `a refused raw mode throws its code, keeps the modes and frees the terminal`()
        throws
      {
        let pty = try Pty()
        let before = pty.modes
        tern_tty_fail_raw_mode_for_testing(EIO)
        #expect(throws: TerminalError.system(.rawMode, code: Int(EIO))) {
          _ = try pty.open()
        }
        expectNoDifference(Self.flags(pty.modes), Self.flags(before))
        var tty = try pty.open()
        try tty.restore()
      }
    #endif

    /// A terminal whose other end has gone ends the input.
    @Test
    func `a read finds the input ended when the terminal goes`() async throws {
      let pty = tern_tty_pty_open()
      try #require(pty.code == 0)
      defer { _ = tern_tty_close_descriptor(pty.device) }
      var tty = try Tty(input: pty.device, output: pty.device)
      defer { try? tty.restore() }
      #expect(tern_tty_close_descriptor(pty.controller) == 0)
      #expect(try await tty.read(timeout: .seconds(5)) == .closed)
    }

    /// The core example's check of the signals that end a program: before the signal ends
    /// it, the resets are written and raw mode is undone. The signal goes to the process, as
    /// a terminal's or a shell's does, so whichever thread does not block it takes it. An
    /// alarm ends a child the signal left running, as a time limit does not.
    @Test(arguments: [SIGINT, SIGTERM, SIGHUP, SIGQUIT])
    func `a signal that ends the program restores the terminal first`(signal: Int32)
      async throws
    {
      let pty = try Pty()
      let before = pty.modes
      let exit = ExitTest.Condition.signal(signal)
      await #expect(processExitsWith: exit) { [number = pty.number as Int32, signal] in
        var tty = try Tty(
          input: tern_tty_pty_reopen(number), output: tern_tty_pty_reopen(number))
        tty.noteModes([.bracketedPaste, .kittyKeyboard])
        hold(tty) {
          _ = alarm(10)
          _ = kill(getpid(), signal)
          while true {
            _ = pause()
          }
        }
      }
      expectNoDifference(pty.written(), Self.bothResets)
      expectNoDifference(Self.flags(pty.modes), Self.flags(before))
    }

    /// A program that exits with its tty open restores the terminal as it ends.
    @Test
    func `an exit restores the terminal`() async throws {
      let pty = try Pty()
      let before = pty.modes
      await #expect(processExitsWith: .exitCode(3)) { [number = pty.number as Int32] in
        var tty = try Tty(
          input: tern_tty_pty_reopen(number), output: tern_tty_pty_reopen(number))
        tty.noteModes([.bracketedPaste, .kittyKeyboard])
        hold(tty) { exit(3) }
      }
      expectNoDifference(pty.written(), Self.bothResets)
      expectNoDifference(Self.flags(pty.modes), Self.flags(before))
    }

    /// A program that crashes with its tty open restores the terminal before the trap's
    /// signal ends it. An alarm ends a child whose trap keeps coming back.
    @Test
    func `a crash restores the terminal`() async throws {
      let pty = try Pty()
      let before = pty.modes
      let trap = ExitTest.Condition.signal(Self.trap)
      await #expect(processExitsWith: trap) { [number = pty.number as Int32] in
        var tty = try Tty(
          input: tern_tty_pty_reopen(number), output: tern_tty_pty_reopen(number))
        tty.noteModes([.bracketedPaste, .kittyKeyboard])
        hold(tty) {
          _ = alarm(10)
          fatalError("the test's crash")
        }
      }
      expectNoDifference(pty.written(), Self.bothResets)
      expectNoDifference(Self.flags(pty.modes), Self.flags(before))
    }

    #if DEBUG
      /// A signal while a restore writes the resets and puts the modes back still finds the
      /// terminal to restore: the restore disarms only once it is done. The handler then
      /// writes the resets a second time.
      @Test
      func `a signal during a restore still restores the terminal`() async throws {
        let pty = try Pty()
        let before = pty.modes
        let ending = ExitTest.Condition.signal(SIGTERM)
        await #expect(processExitsWith: ending) { [number = pty.number as Int32] in
          var tty = try Tty(
            input: tern_tty_pty_reopen(number), output: tern_tty_pty_reopen(number))
          tty.noteModes([.bracketedPaste, .kittyKeyboard])
          tern_tty_raise_in_next_close_for_testing(SIGTERM)
          try tty.restore()
          exit(7)
        }
        expectNoDifference(pty.written(), Self.bothResets + Self.bothResets)
        expectNoDifference(Self.flags(pty.modes), Self.flags(before))
      }

      /// A signal that ends the program ends it after the restore even when the program had a
      /// handler of its own that returns, which would leave it running with its terminal
      /// cooked and nothing armed.
      @Test
      func
        `a signal ends the program after the restore even when its old handler returns`()
        async throws
      {
        let pty = try Pty()
        let ending = ExitTest.Condition.signal(SIGTERM)
        await #expect(processExitsWith: ending) { [number = pty.number as Int32] in
          _ = signal(SIGTERM) { _ in }
          var tty = try Tty(
            input: tern_tty_pty_reopen(number), output: tern_tty_pty_reopen(number))
          tern_tty_raise_in_next_close_for_testing(SIGTERM)
          try tty.restore()
          exit(7)
        }
      }
    #endif
  }

  /// Keeps `tty` open until `end` ends the child process: a `~Copyable` value is destroyed
  /// after its last use, so without this its close would run before `end` and the
  /// program's end would find nothing to restore. It returns `Void`, not `Never`, so the
  /// caller's destroy of `tty` stays reachable to the compiler and after this call.
  private func hold(_ tty: borrowing Tty, _ end: () -> Never) {
    end()
  }
#endif
