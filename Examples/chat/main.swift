import Foundation
import TernSDK

/// Writes `text` to standard output at once, so a prompt shows before the program reads.
func say(_ text: String) throws {
  try FileHandle.standardOutput.write(contentsOf: Data(text.utf8))
}

/// Chats line by line on standard input, with a `> ` prompt, where Tern is not. Nothing
/// reads a key there, so the greeting names the line that quits, `/quit`, and not Escape;
/// a line of Escape alone (what a terminal in line mode sends for the key and then Enter)
/// quits as well, as the end of the input does. An Escape inside a line, as an arrow key
/// leaves one, is part of the message.
func plain() throws {
  try say("Type a message and press Enter. /quit quits.\n")
  try say("> ")
  while let line = readLine() {
    let message = trimmed(line)
    let escapes = !message.isEmpty && message.unicodeScalars.allSatisfy { $0 == "\u{1B}" }
    if message == "/quit" || escapes {
      break
    }
    if !trimmed(line).isEmpty {
      try say("tern: \(reply(line).replacing("*", with: ""))\n")
    }
    try say("> ")
  }
}

#if os(macOS) || os(Linux) || os(Windows)
  /// Runs the chat in Tern, on an inline surface, until the user quits; where Tern is not,
  /// chats as plain text instead. The session is closed when this returns or throws, so
  /// the terminal is as it was before the caller writes anything.
  func run() async throws {
    guard
      let session = try await Session<Never>.connect(
        .init(hello: .init(versions: [1], app: "chat")))
    else {
      try plain()
      return
    }
    do {
      let surface = try await session.open(.init(mode: .inline, title: "Chat"))
      var chat = Chat()
      try await session.render(chat.page(), on: surface)
      try await session.focus("dock.ed", on: surface)
      for try await input in session {
        if case .key(let key) = input {
          guard chat.handle(key) else { break }
        }
        try await session.render(chat.page(), on: surface)
      }
    } catch {
      try? await session.close()
      throw error
    }
    try await session.close()
  }
#endif

do {
  #if os(macOS) || os(Linux) || os(Windows)
    try await run()
  #else
    try plain()
  #endif
} catch {
  try? FileHandle.standardError.write(contentsOf: Data("chat: \(error)\n".utf8))
  exit(1)
}
