import TernCore
import TernWire

/// A session's recording: every protocol message in both directions, one JSON line each,
/// in the form Tern's `surface-play` scenario command replays and the Stencil SDKs write
/// for `TERN_TSP_RECORD`:
///
/// ```json
/// {"t":1764500000000,"dir":"out","verb":"f","params":{},"body":{"s":1,"ops":[]}}
/// ```
///
/// `t` is the wall clock in milliseconds since 1970, as the owner's `milliseconds` says;
/// `dir` is `out` for a message the program sent and `in` for one the terminal did;
/// `params` holds a blob's `mime`; `body` is the message's JSON, or, for a blob, its
/// base64 as a JSON string. A message the terminal sent is a reply (`r`) or an event
/// (`e`), with every field it carried, those this package does not read included.
///
/// What the program writes reaches the recorder as the writes a session returns, and what
/// the terminal sends as the bytes its input gave, in pieces of any size: the recorder
/// reads them with its own ``/TernWire/TerminalStreamDecoder``, so a message that arrives
/// in pieces is one line, and the bytes that are not the protocol's (keys, pastes,
/// clipboard packets, DA1 answers), a message of a verb that is not `r` or `e`, and one
/// whose body cannot be read are not recorded, as the Rust SDK does not record them.
///
/// The recorder holds a decoder, so it has one owner. When it goes, it runs the `release`
/// it was made with, which a recorder that holds a file uses to close it.
struct SessionRecorder: ~Copyable {
  /// The parameters of a message that has none.
  private static let noParameters = JSONValue.object([:]).encoded()

  /// The `"` that opens and closes a JSON string.
  private static let quote = UInt8(ascii: "\"")

  /// Takes one line of the recording, without its line terminator.
  private let line: (String) -> Void
  /// The wall clock, in milliseconds since 1970.
  private let milliseconds: () -> Int
  /// Reads the terminal's bytes.
  private var decoder = TerminalStreamDecoder()
  /// What to do when the recorder goes.
  private let release: (() -> Void)?

  /// A recorder that gives each line to `line` and stamps it with `milliseconds()`, and
  /// runs `release`, if any, when it goes.
  init(
    write line: @escaping (String) -> Void, milliseconds: @escaping () -> Int,
    release: (() -> Void)? = nil
  ) {
    self.line = line
    self.milliseconds = milliseconds
    self.release = release
  }

  /// The body of a message the program sent: its JSON, or a blob's base64 as a string.
  private static func body(of message: ProgramMessage) -> [UInt8] {
    switch message {
    case .blob:
      // Base64 holds no character that JSON escapes.
      return [Self.quote] + message.encodedBody() + [Self.quote]
    case .other(let unknown):
      // A message this package does not know keeps its body unread. JSON goes through the
      // encoder, which writes it on one line, and anything else goes as text, as the Go
      // SDK writes it.
      if let value = try? JSONValue(parsing: unknown.body) {
        return value.encoded()
      }
      // swiftlint:disable:next optional_data_string_conversion
      return JSONValue.string(String(decoding: unknown.body, as: UTF8.self)).encoded()
    case .close, .frame, .open, .query, .stylesheet:
      return message.encodedBody()
    }
  }

  /// Records the message of `write`, the program's.
  mutating func sent(_ write: ProgramSessionWrite) {
    let message = write.message
    var parameters: [String: JSONValue] = [:]
    for parameter in message.parameters {
      parameters[parameter.key] = .string(parameter.value)
    }
    record(
      direction: "out", verb: message.verb,
      parameters: JSONValue.object(parameters).encoded(), body: Self.body(of: message))
  }

  /// Records the replies and events in `bytes`, the next piece of what the terminal sent.
  mutating func received(_ bytes: Span<UInt8>) {
    for item in decoder.feed(bytes) {
      guard case .message(let message) = item else {
        continue
      }
      switch message {
      case .event, .reply:
        record(
          direction: "in", verb: message.verb, parameters: Self.noParameters,
          body: message.encodedBody())
      case .other:
        break
      }
    }
  }

  /// Records the replies and events in `bytes`; see ``received(_:)-(Span<UInt8>)``.
  mutating func received(_ bytes: [UInt8]) {
    received(bytes.span)
  }

  /// Gives `line` the message as one line: the keys in the order the SDKs write them, the
  /// parameters and the body as JSON already.
  private func record(
    direction: String, verb: String, parameters: [UInt8], body: [UInt8]
  ) {
    var text = Array("{\"t\":\(milliseconds()),\"dir\":\"\(direction)\",\"verb\":".utf8)
    text += JSONValue.string(verb).encoded()
    text += Array(",\"params\":".utf8) + parameters
    text += Array(",\"body\":".utf8) + body
    text.append(UInt8(ascii: "}"))
    // Every part is JSON this recorder or `TernWire` wrote, so the bytes are UTF-8.
    // swiftlint:disable:next optional_data_string_conversion
    line(String(decoding: text, as: UTF8.self))
  }

  deinit {
    release?()
  }
}
