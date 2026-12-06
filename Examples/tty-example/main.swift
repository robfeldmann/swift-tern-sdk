import Foundation
import TernSDK

/// What the counter's buttons send.
enum Action {
  case increment
  case quit
}

/// A text of `TTY_EXAMPLE_BODY_BYTES` bytes when that is a count of bytes, which makes the
/// first frame larger than a terminal's `apc` limit; any other value is ignored.
let body: String? = {
  guard
    let value = ProcessInfo.processInfo.environment["TTY_EXAMPLE_BODY_BYTES"],
    let count = Int(value), count >= 0
  else { return nil }
  let alphabet = String(repeating: "abcdefghijklmnopqrstuvwxyz", count: count / 26 + 1)
  return String(alphabet.prefix(count))
}()

/// The counter showing `count`.
func counter(_ count: Int) -> Page<Action> {
  Page(
    main: Col {
      Text("count: \(count)").id("count")
      Row {
        Button("+1", action: .increment).variant(.primary).id("plus")
        Button("Quit", action: .quit).variant(.quiet).id("quit")
      }
      .id("buttons")
      if let body {
        Text(body).id("body")
      }
    })
}

#if os(macOS) || os(Linux) || os(Windows)
  /// Runs the counter in Tern, or prints it where Tern is not; the session is closed when
  /// it returns or throws, so the terminal is as it was before the caller writes anything.
  func run() async throws {
    guard
      let session = try await Session<Action>.connect(
        .init(hello: .init(versions: [1], app: "tty-example")))
    else {
      // swiftlint:disable:next no_print
      print(plain(counter(0), columns: 80), terminator: "")
      return
    }
    do {
      let surface = try await session.open(.init(title: "Counter"))
      var count = 0
      try await session.render(counter(count), on: surface)
      reading: for try await input in session {
        switch input {
        case .action(.increment, _):
          count += 1
        case .key(let key) where key.typed == "+":
          count += 1
        case .action(.quit, _):
          break reading
        case .key(let key)
        where key.matches("q") || key.matches("ctrl+c") || key.matches("ctrl+d"):
          break reading
        default:
          continue
        }
        try await session.render(counter(count), on: surface)
      }
    } catch {
      try? await session.close()
      throw error
    }
    try await session.close()
  }

  do {
    try await run()
  } catch {
    try? FileHandle.standardError.write(contentsOf: Data("tty-example: \(error)\n".utf8))
    exit(1)
  }
#else
  // swiftlint:disable:next no_print
  print(plain(counter(0), columns: 80), terminator: "")
#endif
