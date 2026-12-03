import Foundation
import TernWire
import Testing

/// A recording's `.jsonl` list: every protocol message a program sent, and the events the
/// stand-in terminal sent, in order (`Fixtures/README.md`).
struct Recording {
  /// One line of the list.
  struct Message {
    /// The line's 1-based number in the list.
    var number: Int
    /// The message's verb.
    var verb: String
    /// The message's parameters other than the chunking ones.
    var parameters: [Parameter]
    /// The message's body: base64 for a blob, JSON for the others.
    var body: [UInt8]
    /// The body as JSON, for a message with a JSON body.
    var json: JSONValue?
  }

  /// Why a list could not be read.
  struct Unreadable: Error, CustomStringConvertible {
    var description: String
  }

  /// The names of the fixture recordings, each its list's path in `Fixtures/` without the
  /// extension: the elements program's, one for each page of the reference.
  static var fixtureNames: [String] {
    (Bundle.module.url(forResource: "Fixtures", withExtension: nil)
      .flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? [])
      .filter { $0.hasSuffix(".jsonl") }
      .map { String($0.dropLast(".jsonl".count)) }
      .sorted()
  }

  /// The recording's name, its file name without the extension.
  var name: String
  /// The messages, in order.
  var messages: [Message]

  /// Reads the list at `url`.
  init(contentsOf url: URL) throws {
    name = url.deletingPathExtension().lastPathComponent
    let lines = try Data(contentsOf: url).split(separator: UInt8(ascii: "\n"))
    messages = try lines.enumerated().map { offset, line in
      try Self.message(number: offset + 1, line: Array(line))
    }
  }

  /// The file of the fixture recording `name` with the extension `pathExtension`.
  static func fixture(_ name: String, _ pathExtension: String) throws -> URL {
    try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
      .appending(path: "\(name).\(pathExtension)")
  }

  private static func message(number: Int, line: [UInt8]) throws -> Message {
    guard case .object(let fields) = try JSONValue(parsing: line),
      case .string(let verb)? = fields["verb"], let body = fields["body"]
    else {
      throw Unreadable(description: "line \(number) is not a recorded message")
    }
    var parameters: [Parameter] = []
    if case .array(let values)? = fields["params"] {
      for case .string(let parameter) in values {
        let equals = parameter.firstIndex(of: "=") ?? parameter.endIndex
        parameters.append(
          Parameter(
            key: String(parameter[..<equals]),
            value: String(parameter[equals...].dropFirst())))
      }
    }
    // A body that is not JSON, a blob's base64, is listed as its first 200 characters.
    if case .object(let raw) = body, case .string(let text)? = raw["raw"],
      case .integer(let count)? = raw["bytes"]
    {
      guard text.utf8.count == count else {
        throw Unreadable(description: "line \(number) lists its body cut short")
      }
      return Message(
        number: number, verb: verb, parameters: parameters, body: Array(text.utf8),
        json: nil)
    }
    return Message(
      number: number, verb: verb, parameters: parameters, body: body.encoded(), json: body
    )
  }
}

extension Recording.Message {
  /// Whether the stand-in terminal sent this message rather than the program.
  var isTerminals: Bool {
    verb == "e" || verb == "r"
  }

  /// Decodes the message and encodes it back, giving whether the body came back equal:
  /// equal JSON for a JSON body, equal bytes for a blob's. Never shows the body.
  func roundTrips() throws -> Bool {
    let encoded: [UInt8]
    if isTerminals {
      encoded = try TerminalMessage(verb: verb, body: body).encodedBody()
    } else {
      encoded = try ProgramMessage(verb: verb, parameters: parameters, body: body)
        .encodedBody()
    }
    guard let json else {
      return encoded == body
    }
    return try JSONValue(parsing: encoded) == json
  }

  /// Whether this package kept the message unread: an unknown verb, query, reply or
  /// event.
  func isUnknown() throws -> Bool {
    if isTerminals {
      switch try TerminalMessage(verb: verb, body: body) {
      case .event(.other), .other, .reply(.other):
        return true
      default:
        return false
      }
    }
    switch try ProgramMessage(verb: verb, parameters: parameters, body: body) {
    case .other, .query(.other):
      return true
    default:
      return false
    }
  }

  /// How many operations of a frame this package could not read.
  func unreadOperations() throws -> Int {
    guard !isTerminals,
      case .frame(let frame) = try ProgramMessage(
        verb: verb, parameters: parameters, body: body)
    else {
      return 0
    }
    return frame.operations.count { $0.problem != nil }
  }
}

/// What replaying a recording's list found, by message number only, so a private
/// recording's content never shows.
struct ReplayReport {
  /// The messages read.
  var messages = 0
  /// The frame operations read.
  var operations = 0
  /// The messages whose body did not come back equal.
  var unequal: [Int] = []
  /// The messages that could not be read, each with its number and the reason.
  var unreadable: [String] = []
  /// The messages this package kept unread, as an unknown verb, query, reply or event.
  var unknown: [Int] = []
  /// The frame operations this package could not read.
  var unreadOperations = 0

  init(_ recording: Recording) {
    for message in recording.messages {
      messages += 1
      do {
        if try !message.roundTrips() {
          unequal.append(message.number)
        }
        if try message.isUnknown() {
          unknown.append(message.number)
        }
        unreadOperations += try message.unreadOperations()
        if case .array(let ops)? = message.json?.field("ops"), message.verb == "f" {
          operations += ops.count
        }
      } catch {
        unreadable.append("message \(message.number): \(error)")
      }
    }
  }
}

extension JSONValue {
  /// The value of `key` when this is an object.
  func field(_ key: String) -> Self? {
    guard case .object(let fields) = self else {
      return nil
    }
    return fields[key]
  }
}
