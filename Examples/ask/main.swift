import Foundation
import TernSDK

/// The plain path, where Tern is not: writes the question, flushes it before the read,
/// and reads the first line of standard input. The values hold that line as the size,
/// and none at the end of input.
func askOnStandardInput() -> [String: JSONValue] {
  // swiftlint:disable:next no_print
  print("Which size? (s/m/l) ", terminator: "")
  fflush(nil)
  guard let line = readLine() else {
    return [:]
  }
  return ["size": .string(line.trimmingCharacters(in: .whitespacesAndNewlines))]
}

#if os(macOS) || os(Linux) || os(Windows)
  /// The values the user submitted in Tern, none when the user cancelled, or the plain
  /// path's values where Tern is not there.
  func pickedValues() async throws(SessionError) -> [String: JSONValue] {
    switch try await ask(askPage(), stylesheet: stylesheet) {
    case .cancelled:
      return [:]
    case .submitted(let event, _):
      return event.values
    case .unsupported:
      return askOnStandardInput()
    }
  }

  do {
    // swiftlint:disable:next no_print
    print(answerLine(try await pickedValues()))
  } catch {
    try? FileHandle.standardError.write(contentsOf: Data("ask: \(error)\n".utf8))
    exit(1)
  }
#else
  // swiftlint:disable:next no_print
  print(answerLine(askOnStandardInput()))
#endif
