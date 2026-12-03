import TernWire
import Testing

/// What the Rust SDK's tests of its wire module pin about the events a terminal sends, held
/// to the same JSON here.
@Suite
struct EventDecodingPortTests {
  private struct NotAnEvent: Error {}

  /// The event in `body`, an object with `sf` where the event is about a surface.
  private static func event(_ body: String) throws -> Event {
    guard
      case .event(let event) = try TerminalMessage(verb: "e", body: Array(body.utf8))
    else {
      throw NotAnEvent()
    }
    return event
  }

  @Test
  func `a toggle carries open and item, and no collapsed when it has none`() throws {
    guard
      case .toggle(let menu) = try Self.event(
        #"{"ev":"toggle","sf":"s1","id":"main.mb","item":"file","open":true}"#),
      case .toggle(let date) = try Self.event(
        #"{"ev":"toggle","sf":"s1","id":"main.date","collapsed":true}"#)
    else {
      throw NotAnEvent()
    }

    #expect(menu.open == true)
    #expect(menu.item == "file")
    #expect(menu.collapsed == nil)
    #expect(date.open == nil)
    #expect(date.collapsed == true)
  }

  @Test
  func `action values keep their JSON shape`() throws {
    for value in [
      #"{"col":"age","dir":"asc"}"#, #"["billing","web"]"#, "2", #""session""#,
      #"{"db":"postgres","tags":["a"]}"#,
    ] {
      let body =
        #"{"ev":"action","sf":"s1","id":"main.t","act":"sort","value":"# + value + "}"
      guard case .action(let action) = try Self.event(body) else {
        throw NotAnEvent()
      }

      #expect(action.value == (try JSONValue(parsing: Array(value.utf8))))
    }
    guard
      case .action(let follow) = try Self.event(
        #"{"ev":"action","sf":"s1","id":"main.m","act":"follow","checked":true}"#)
    else {
      throw NotAnEvent()
    }

    #expect(follow.act == "follow")
    #expect(follow.checked == true)
    #expect(follow.value == nil)
  }

  @Test
  func `change values keep their JSON shape, with item and on`() throws {
    for value in ["true", "0.6", "[0.3,0.7]", #""haiku""#, #"["a","b"]"#] {
      let body = #"{"ev":"change","sf":"s1","id":"main.c","value":"# + value + "}"
      guard case .change(let change) = try Self.event(body) else {
        throw NotAnEvent()
      }

      #expect(change.value == (try JSONValue(parsing: Array(value.utf8))))
    }
    guard
      case .change(let pick) = try Self.event(
        #"{"ev":"change","sf":"s1","id":"main.q","item":"db","value":["pg"],"on":false}"#)
    else {
      throw NotAnEvent()
    }

    #expect(pick.item == "db")
    #expect(pick.on == false)
    #expect(pick.value == ["pg"])
  }

  @Test
  func `the events of a doc decode`() throws {
    guard
      case .change(let change) = try Self.event(
        ##"{"ev":"change","sf":"s1","id":"main.d","text":"# Hi"}"##),
      case .comment(let quote) = try Self.event(
        #"{"ev":"comment","sf":"s1","id":"main.d","quote":"Hi","at":2,"note":"why?"}"#),
      case .comment(let existing) = try Self.event(
        #"{"ev":"comment","sf":"s1","id":"main.d","comment":"c1","note":"ok"}"#),
      case .uncomment(let uncomment) = try Self.event(
        #"{"ev":"uncomment","sf":"s1","id":"main.d","comment":"c1"}"#),
      case .editing(let editing) = try Self.event(
        #"{"ev":"editing","sf":"s1","id":"main.d","on":true}"#)
    else {
      throw NotAnEvent()
    }

    #expect(change.text == "# Hi")
    #expect(quote.target == .quote("Hi", at: 2))
    #expect(quote.note == "why?")
    #expect(existing.target == .existing("c1"))
    #expect(existing.note == "ok")
    #expect(uncomment.comment == "c1")
    #expect(editing.on)
  }

  @Test
  func `a select takes an integer item`() throws {
    guard
      case .select(let select) = try Self.event(
        #"{"ev":"select","sf":"s1","id":"main.st","item":3}"#),
      case .activate(let activate) = try Self.event(
        #"{"ev":"activate","sf":"s1","id":"main.st","item":"frame"}"#)
    else {
      throw NotAnEvent()
    }

    #expect(select.item == 3)
    #expect(activate.item == "frame")
  }
}
