#if os(macOS) || os(Linux) || os(Windows)
  import CTernTty
  import Foundation

  extension SessionRecorder {
    /// A recorder that appends its lines to the file at `path`, creating it when it does
    /// not exist, and stamps each with the wall clock.
    ///
    /// The file is opened here, once, for appending, so a path that cannot be opened is
    /// known before the session starts, a recording that exists keeps its lines, and each
    /// line is one write that lands after whatever any other writer put there. A line
    /// that cannot be written later is dropped, and the session goes on. The recorder
    /// closes the file when it goes.
    ///
    /// - Throws: ``TerminalError/system(_:code:)`` with ``TerminalError/Step/record``
    ///   when the system refuses to open the file: the code is the `errno` it gave.
    init(path: String) throws(TerminalError) {
      let descriptor = tern_tty_open_append(Array(path.utf8).span)
      if descriptor < 0 {
        throw .system(.record, code: Int(-descriptor))
      }
      self.init(
        write: { text in
          _ = tern_tty_write(descriptor, Array((text + "\n").utf8).span)
        },
        milliseconds: { Int(Date().timeIntervalSince1970 * 1_000) },
        release: { _ = tern_tty_close_descriptor(descriptor) })
    }
  }
#endif
