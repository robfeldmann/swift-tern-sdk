#if os(macOS) || os(Linux) || os(Windows)
  import Foundation

  extension SessionRecorder {
    /// A recorder that appends its lines to the file at `path`, creating it when it does
    /// not exist, and stamps each with the wall clock.
    ///
    /// The file is opened here, so a path that cannot be opened is known before the
    /// session starts. A line that cannot be written later is dropped, and the session
    /// goes on.
    ///
    /// - Throws: ``TerminalError/system(_:code:)`` with ``TerminalError/Step/record``
    ///   when the path is a folder (`EISDIR`, which Windows would open) or the system
    ///   refuses to open the file: the code is the `errno` it gave, or 0 when it gave
    ///   none.
    init(path: String) throws(TerminalError) {
      let url = URL(fileURLWithPath: path)
      if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
        throw .system(.record, code: Int(EISDIR))
      }
      let handle: FileHandle
      do {
        if !FileManager.default.fileExists(atPath: path) {
          _ = FileManager.default.createFile(atPath: path, contents: nil)
        }
        handle = try FileHandle(forWritingTo: url)
      } catch {
        throw .system(.record, code: Self.systemCode(of: error))
      }
      self.init(
        write: { text in
          // Each line goes to the end of the file as it is now, so another writer's
          // lines stay where they are, as an append would leave them.
          _ = try? handle.seekToEnd()
          try? handle.write(contentsOf: Data((text + "\n").utf8))
        },
        milliseconds: { Int(Date().timeIntervalSince1970 * 1_000) })
    }

    /// The `errno` inside a Foundation error, or 0 when it holds none.
    private static func systemCode(of error: any Error) -> Int {
      var current: NSError? = error as NSError
      while let error = current {
        if error.domain == NSPOSIXErrorDomain {
          return error.code
        }
        current = error.userInfo[NSUnderlyingErrorKey] as? NSError
      }
      return 0
    }
  }
#endif
