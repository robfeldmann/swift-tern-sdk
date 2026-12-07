import TernSDK
import TernWire
import Testing

/// How named values reach the wire: a name the SDK does not list goes out as
/// `init(rawValue:)` writes it, and a literal for the three types that take one goes out
/// as the name it spells.
struct NamedValueTests {
  /// The props of the main node of a page of `element`.
  static func props(_ element: some Element<Never>) -> [String: JSONValue] {
    Page<Never>(main: element).render().regions.main?.props ?? [:]
  }

  /// Whether `type` conforms to `ExpressibleByStringLiteral`, checked at run time.
  static func takesStringLiteral(_ type: Any.Type) -> Bool {
    type is any ExpressibleByStringLiteral.Type
  }

  @Test func `a name the SDK does not list reaches the wire as written`() {
    let act = Act(rawValue: "brand-new")
    let token = SpanToken(rawValue: "brand-new")

    #expect(Self.props(Icon(IconName(rawValue: "brand-new")))["name"] == "brand-new")
    #expect(
      Self.props(Card(TextSpan("Deploy", token)) {})["head"]
        == [["t": "Deploy", "s": "brand-new"]])
    #expect(
      Self.props(Menu<Never>(items: [MenuItem(act, label: "New")]))["items"]
        == [["id": "brand-new", "label": "New"]])
  }

  @Test func `a literal for an act, icon or span token reaches the wire as its name`() {
    let act: Act = "open-file"
    let icon: IconName = "folder"
    let token: SpanToken = "toolDiffAdded"

    #expect(act.rawValue == "open-file")
    #expect(icon.rawValue == "folder")
    #expect(token.rawValue == "toolDiffAdded")
    #expect(Self.props(Icon(icon))["name"] == "folder")
    #expect(
      Self.props(Card(TextSpan("Deploy", token)) {})["head"]
        == [["t": "Deploy", "s": "toolDiffAdded"]])
    #expect(
      Self.props(Menu<Never>(items: [MenuItem(act, label: "Open")]))["items"]
        == [["id": "open-file", "label": "Open"]])
  }

  @Test func `a listed name takes no string literal; an act, icon or span token does`() {
    #expect(!Self.takesStringLiteral(ButtonVariant.self))
    #expect(!Self.takesStringLiteral(Tone.self))
    #expect(!Self.takesStringLiteral(Mark.self))
    #expect(!Self.takesStringLiteral(Alignment.self))
    #expect(!Self.takesStringLiteral(Justification.self))
    #expect(!Self.takesStringLiteral(WorkStatus.self))
    #expect(Self.takesStringLiteral(Act.self))
    #expect(Self.takesStringLiteral(IconName.self))
    #expect(Self.takesStringLiteral(SpanToken.self))
  }
}
