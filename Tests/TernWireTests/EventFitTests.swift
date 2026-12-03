import CustomDump
import TernWire
import Testing

/// An event whose `ev` this package knows but whose fields do not fit it is kept whole as
/// an event it does not read (`.other`), for every known `ev`.
@Suite(.timeLimit(.minutes(1)))
struct EventFitTests {
  /// A known event: an object that reads as that event, the fields that do not read when
  /// they hold an array of a number, and the fields that must be present.
  struct Case: CustomTestStringConvertible, Sendable {
    let valid: String
    let wrongType: [String]
    let required: [String]

    var testDescription: String {
      valid
    }
  }

  static let cases = [
    Case(
      valid: #"{"ev":"ack","sf":"s1","s":3}"#, wrongType: ["sf", "s"],
      required: ["sf", "s"]),
    Case(
      valid: #"{"ev":"resize","sf":"s1","cols":80,"cell":{"w":8,"h":17},"visible":true}"#,
      wrongType: ["sf", "cols", "cell", "visible"], required: ["sf", "cols"]),
    Case(valid: #"{"ev":"theme","dark":true}"#, wrongType: ["dark"], required: ["dark"]),
    Case(
      valid: #"{"ev":"motion","reduce":true}"#, wrongType: ["reduce"],
      required: ["reduce"]),
    Case(
      valid: #"{"ev":"visible","sf":"s1","visible":false}"#,
      wrongType: ["sf", "visible"],
      required: ["sf", "visible"]),
    Case(
      valid:
        #"{"ev":"toggle","sf":"s1","id":"d","collapsed":true,"open":false,"key":"k","item":"i"}"#,
      wrongType: ["sf", "id", "collapsed", "open", "key", "item"], required: ["sf", "id"]),
    Case(
      valid: #"{"ev":"select","sf":"s1","id":"l","item":"a"}"#, wrongType: ["sf", "id"],
      required: ["sf", "id", "item"]),
    Case(
      valid: #"{"ev":"activate","sf":"s1","id":"l","item":"a"}"#,
      wrongType: ["sf", "id"],
      required: ["sf", "id", "item"]),
    Case(
      valid:
        #"{"ev":"action","sf":"s1","id":"b","act":"go","item":"r","mods":["shift"],"checked":true}"#,
      wrongType: ["sf", "id", "act", "item", "mods", "checked"],
      required: ["sf", "id", "act"]),
    Case(
      valid:
        #"{"ev":"change","sf":"s1","id":"c","value":1,"checked":true,"name":"n","item":"i","on":true,"text":"t"}"#,
      wrongType: ["sf", "id", "checked", "name", "item", "on", "text"],
      required: ["sf", "id"]),
    Case(
      valid: #"{"ev":"checkout","sf":"s1","shown":true}"#, wrongType: ["sf", "shown"],
      required: ["shown"]),
    Case(
      valid: #"{"ev":"focus","sf":"s1","id":"f"}"#, wrongType: ["sf", "id"],
      required: ["sf", "id"]),
    Case(
      valid: #"{"ev":"undo","sf":"s1","id":"f"}"#, wrongType: ["sf", "id"],
      required: ["sf", "id"]),
    Case(
      valid:
        #"{"ev":"edit","sf":"s1","id":"f","from":1,"to":3,"text":"x","cursor":2,"len":9}"#,
      wrongType: ["sf", "id", "from", "to", "text", "cursor", "len"],
      required: ["sf", "id", "from", "to", "text", "cursor", "len"]),
    Case(
      valid: #"{"ev":"send","sf":"s1","id":"c","text":"hi"}"#,
      wrongType: ["sf", "id", "text"], required: ["sf", "id", "text"]),
    Case(
      valid: #"{"ev":"error","sf":"s1","s":4,"op":0,"sheet":"x","id":"e","msg":"bad"}"#,
      wrongType: ["sf", "s", "op", "sheet", "id", "msg"], required: ["msg"]),
    Case(
      valid: #"{"ev":"gone","sf":"s1","ids":["a"]}"#, wrongType: ["sf", "ids"],
      required: ["ids"]),
    Case(
      valid: #"{"ev":"comment","sf":"s1","id":"d","quote":"A","at":2,"note":"why?"}"#,
      wrongType: ["sf", "id", "quote", "at", "note"],
      required: ["sf", "id", "quote", "at", "note"]),
    Case(
      valid: #"{"ev":"uncomment","sf":"s1","id":"d","comment":"c1"}"#,
      wrongType: ["sf", "id", "comment"], required: ["sf", "id", "comment"]),
    Case(
      valid: #"{"ev":"editing","sf":"s1","id":"d","on":true}"#,
      wrongType: ["sf", "id", "on"], required: ["sf", "id", "on"]),
    Case(
      valid: #"{"ev":"features","features":["tray"]}"#, wrongType: ["features"],
      required: ["features"]),
  ]

  private static func fields(_ text: String) throws -> [String: JSONValue] {
    guard case .object(let fields) = try JSONValue(parsing: Array(text.utf8)) else {
      Issue.record("an event is an object: \(text)")
      return [:]
    }
    return fields
  }

  /// The event `fields` make, read through `TerminalMessage` as an `e` message, with the
  /// bytes it writes back.
  private static func event(_ fields: [String: JSONValue]) throws -> Event {
    let body = JSONValue.object(fields).encoded()
    guard case .event(let event) = try TerminalMessage(verb: "e", body: body) else {
      Issue.record("an `e` message is an event")
      return .other([:])
    }
    #expect(try JSONValue(parsing: event.json.encoded()) == .object(fields))
    return event
  }

  @Test(arguments: cases)
  func
    `an event with a field of the wrong type or a required field missing is kept whole`(
      _ known: Case
    ) throws
  {
    let valid = try Self.fields(known.valid)

    // As it is, the object reads as its event, never the unknown one.
    let typed = try Self.event(valid)
    if case .other = typed {
      Issue.record("a fitting event is typed: \(known.valid)")
    }

    for key in known.wrongType {
      var fields = valid
      fields[key] = [7]
      expectNoDifference(
        try Self.event(fields), .other(fields), "\(key) of \(known.valid)")
      fields[key] = valid[key]
      expectNoDifference(try Self.event(fields), typed, "\(key) put right")
    }
    for key in known.required {
      var fields = valid
      fields[key] = nil
      expectNoDifference(try Self.event(fields), .other(fields), "no \(key)")
      fields[key] = valid[key]
      expectNoDifference(try Self.event(fields), typed, "\(key) put right")
    }
  }
}
