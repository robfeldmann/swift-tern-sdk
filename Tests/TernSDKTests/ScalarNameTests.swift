import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// What a page does with two names that differ only as a precomposed letter does from the
/// letter and its combining mark (`"ide\u{E9}"` and `"idee\u{301}"`), which `String`'s
/// `==` takes as one name and the wire, which compares bytes, as two.
struct ScalarNameTests {
  enum AppAction: Equatable {
    case log(String)
  }

  /// `"ide"` and the letter `é` precomposed.
  static let precomposed = "ide\u{E9}"
  /// `"ide"` and the letter `e` with the combining acute accent.
  static let decomposed = "idee\u{301}"

  /// `name`'s scalars, which tell the two spellings apart where `==` does not.
  private static func scalars(_ name: String) -> [UInt32] {
    name.unicodeScalars.map(\.value)
  }

  private static func connected() -> PageSession<AppAction> {
    var session = PageSession<AppAction>(
      SessionConfiguration(hello: HelloQuery(versions: [1], app: "test")))
    _ = session.start()
    _ = session.read(
      Array(
        (#"{"r":"hello","v":1,"term":"tern","ver":"0.4.3","kinds":["col","text"],"#
          + #""features":["flow","styles"],"apc":65536,"credits":8,"cols":100,"#
          + #""dark":false,"reduceMotion":false}"#).utf8
      ).wrapped(as: "r"))
    return session
  }

  private static func frames(_ response: PageSessionResponse<AppAction>) -> [Frame] {
    var decoder = ProgramStreamDecoder()
    return decoder.feed(response.bytes).compactMap { item in
      if case .message(.frame(let frame)) = item { frame } else { nil }
    }
  }

  /// An `action` event of `act` on `node`, whose name is written as JSON escapes, so that
  /// the bytes say which spelling the terminal sent.
  private static func act(_ act: String, on node: String) -> [UInt8] {
    func escaped(_ name: String) -> String {
      name.unicodeScalars.map { scalar in
        scalar.value < 0x80 ? String(scalar) : "\\u" + hex4(scalar.value)
      }.joined()
    }
    func hex4(_ value: UInt32) -> String {
      let digits = String(value, radix: 16)
      return String(repeating: "0", count: 4 - digits.count) + digits
    }
    return Array(
      (#"{"ev":"action","sf":"s1","id":""# + escaped(node) + #"","act":""# + escaped(act)
        + #""}"#).utf8
    ).wrapped(as: "e")
  }

  /// The actions of `response`, nil for each event no handler took.
  private static func actions(_ response: PageSessionResponse<AppAction>) -> [AppAction?]
  {
    response.inputs.compactMap { input -> AppAction?? in
      switch input {
      case .action(let action, _): action
      case .closure, .input(.event): .some(nil)
      case .input: nil
      }
    }
  }

  /// The names and values of the operations of `frames` that set props.
  private static func sets(_ frames: [Frame]) -> [[[UInt32]: JSONValue]] {
    frames.flatMap(\.operations).compactMap { operation in
      guard case .set(_, let props) = operation else {
        return nil
      }
      return Dictionary(uniqueKeysWithValues: props.map { (scalars($0.key), $0.value) })
    }
  }

  // MARK: Props

  @Test
  func `two spellings of a prop's name given by hand are one prop, the later's whole`() {
    let page = Page<AppAction>(
      main: Text("x").prop(Self.precomposed, 1).prop(Self.decomposed, 2))

    let props = page.render().regions.main?.props ?? [:]

    expectNoDifference(
      Dictionary(uniqueKeysWithValues: props.map { (Self.scalars($0.key), $0.value) }),
      [Self.scalars("text"): "x", Self.scalars(Self.decomposed): 2])
  }

  @Test
  func `a page rendered with one spelling and then the other moves the prop by scalars`()
    throws
  {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()

    _ = try session.render(Page(main: Text("x").prop(Self.precomposed, 1)), on: surface)
    let second = Self.frames(
      try session.render(Page(main: Text("x").prop(Self.decomposed, 1)), on: surface))

    expectNoDifference(
      Self.sets(second),
      [[Self.scalars(Self.decomposed): 1], [Self.scalars(Self.precomposed): .null]])
  }

  // MARK: Acts

  @Test
  func `two acts spelled alike by canonical equivalence each reach their own handler`()
    throws
  {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    let page = Page<AppAction>(
      main: Text("x")
        .onAction(Act(rawValue: Self.precomposed), action: .log("pre"))
        .onAction(Act(rawValue: Self.decomposed), action: .log("dec"))
        .onMenu(Act(rawValue: "m" + Self.precomposed), action: .log("mpre"))
        .onMenu(Act(rawValue: "m" + Self.decomposed), action: .log("mdec")))

    let sent = Self.frames(try session.render(page, on: surface))
    let response = session.read(
      Self.act(Self.precomposed, on: "main") + Self.act(Self.decomposed, on: "main")
        + Self.act("m" + Self.precomposed, on: "main")
        + Self.act("m" + Self.decomposed, on: "main"))

    let menu = sent.flatMap(\.operations).flatMap { operation -> [JSONValue] in
      guard case .add(_, _, _, let node) = operation,
        case .object(let actions) = node.props["actions"],
        case .array(let rows) = actions["menu"]
      else {
        return []
      }
      return rows
    }
    #expect(
      menu.compactMap { row in
        if case .string(let name) = row { Self.scalars(name) } else { nil }
      } == [Self.scalars("m" + Self.precomposed), Self.scalars("m" + Self.decomposed)])
    #expect(
      Self.actions(response) == [.log("pre"), .log("dec"), .log("mpre"), .log("mdec")])
  }

  // MARK: Ids

  @Test
  func
    `two siblings keyed alike by canonical equivalence are two nodes with two handlers`()
    throws
  {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    let page = Page<AppAction>(
      main: Col {
        Text("a").id(Self.precomposed).onClick(.log("pre"))
        Text("b").id(Self.decomposed).onClick(.log("dec"))
      })

    let sent = Self.frames(try session.render(page, on: surface))
    let response = session.read(
      Self.act("click", on: "main." + Self.precomposed)
        + Self.act("click", on: "main." + Self.decomposed))

    let ids = sent.flatMap(\.operations).flatMap { operation -> [[UInt32]] in
      if case .add(_, _, _, let node) = operation {
        node.children.map { Self.scalars($0.id) }
      } else {
        []
      }
    }
    expectNoDifference(
      ids,
      [Self.scalars("main." + Self.precomposed), Self.scalars("main." + Self.decomposed)])
    #expect(Self.actions(response) == [.log("pre"), .log("dec")])
  }
}

extension Array where Element == UInt8 {
  /// The body as an APC message of `verb` (`r`, `e`).
  fileprivate func wrapped(as verb: String) -> [UInt8] {
    Array("\u{1B}_tsp;\(verb);".utf8) + self + Array("\u{1B}\\".utf8)
  }
}
