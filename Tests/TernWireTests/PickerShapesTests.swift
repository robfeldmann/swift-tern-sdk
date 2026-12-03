import CustomDump
import TernWire
import Testing

/// The `picker` shapes omp's `tsp.ts` (19.4.1) added: an item's avatar `mark` with its
/// `blob`, the `completion` and `flow` of a `bar` search, the `strip` and its `focus`,
/// and the `aside` preview, each read into the value that models it and written back to
/// equal JSON.
@Suite(.timeLimit(.minutes(1)))
struct PickerShapesTests {
  /// A palette that reads up from its bar, with a completion, a strip and what else a
  /// picker sends.
  private static let body = """
    {"id":"files","k":"picker","p":{"title":"Files","search":"bar","flow":"up",
      "completion":"es/","preview":"aside","focus":"strip","query":"crat",
      "strip":{"label":"Role","items":[{"id":"default","label":"Default","on":true,
        "dot":"success"},{"id":"slow","label":"Slow"}],"selected":"slow"},
      "items":[{"id":"crates","label":"crates/"}]}}
    """

  @Test
  func `a picker's new props read as typed cases and write back`() throws {
    let json = try JSONValue(parsing: Array(Self.body.utf8))
    let node = try Node(json: json)

    #expect(node.json == json)
    expectNoDifference(
      node.pickerProps,
      PickerProps(
        search: .bar, flow: .up, completion: "es/", preview: .aside, focus: .strip,
        strip: PickerStripProps(
          label: "Role",
          items: [
            PickerStripItemProps(
              id: "default", label: "Default", on: true, dot: "success"),
            PickerStripItemProps(id: "slow", label: "Slow"),
          ], selected: "slow"),
        otherFields: [
          "title": "Files", "query": "crat",
          "items": [["id": "crates", "label": "crates/"]],
        ]))
    #expect(node.pickerProps?.json == .object(node.props))
    #expect(
      try node.pickerProps.map { try PickerProps(json: $0.json) } == node.pickerProps)
  }

  @Test
  func `every preview, focus and search that omp's tsp.ts names has a case`() throws {
    for (preview, expected) in [
      ("side", PickerPreviewPlacement.side), ("below", .below), ("none", .none),
      ("aside", .aside),
    ] {
      let props = try PickerProps(json: ["preview": .string(preview)])
      #expect(props.preview == expected)
      #expect(props.json == ["preview": .string(preview)])
    }
    for focus in ["list", "scopes", "tabs", "strip", "preview"] {
      #expect(try PickerProps(json: ["focus": .string(focus)]).focus?.rawValue == focus)
    }
    for search in ["head", "list", "none", "bar"] {
      #expect(
        try PickerProps(json: ["search": .string(search)]).search?.rawValue == search)
    }
    #expect(try PickerProps(json: ["flow": "down"]).flow == .down)
  }

  @Test
  func
    `a value of another type or a case omp's tsp.ts does not name is kept, never fatal`()
    throws
  {
    let json: JSONValue = [
      "search": "ribbon", "flow": "sideways", "completion": 7, "preview": ["x": 1],
      "focus": "everywhere", "strip": "chips",
    ]
    let props = try PickerProps(json: json)

    #expect(props.search == nil)
    #expect(props.flow == nil)
    #expect(props.completion == nil)
    #expect(props.preview == nil)
    #expect(props.focus == nil)
    #expect(props.strip == nil)
    #expect(props.json == json)
  }

  @Test
  func `a strip keeps its chips that have an id and the fields it does not read`() throws
  {
    let json: JSONValue = [
      "label": ["spans": []], "extra": true,
      "items": [
        ["id": "a", "label": ["spans": []], "extra": 1], ["label": "no id"], "x",
      ],
    ]
    let strip = try PickerStripProps(json: json)

    #expect(strip.label == nil)
    #expect(strip.items.map(\.id) == ["a"])
    #expect(strip.items.first?.label == nil)
    #expect(strip.items.first?.otherFields["extra"] == 1)
    #expect(strip.otherFields["extra"] == true)
    #expect(strip.otherFields["label"] == ["spans": []])
    #expect(strip.selected == nil)
  }

  @Test
  func `an item's avatar is its mark with a blob, a provider icon or a seed`() throws {
    let json: JSONValue = [
      "id": "anthropic", "label": "Anthropic", "icon": "key",
      "mark": [
        "text": "An", "seed": "anthropic", "icon": "provider:anthropic",
        "blob": "ab12", "tone": "x",
      ],
    ]
    let item = try PickerItemProps(json: json)

    expectNoDifference(
      item,
      PickerItemProps(
        id: "anthropic", icon: "key",
        mark: PickerMarkProps(
          text: "An", seed: "anthropic", icon: "provider:anthropic", blob: "ab12",
          otherFields: ["tone": "x"]),
        otherFields: ["label": "Anthropic"]))
    #expect(item.json == json)
    #expect(try PickerItemProps(json: ["id": "a"]).mark == nil)
  }

  @Test
  func `a mark with no text is not a mark, and an item with no id is not an item`() throws
  {
    let item = try PickerItemProps(json: ["id": "a", "mark": ["seed": "s"]])
    #expect(item.mark == nil)
    #expect(item.otherFields["mark"] == ["seed": "s"])
    #expect(throws: WireError.self) { try PickerMarkProps(json: ["seed": "s"]) }
    #expect(throws: WireError.self) { try PickerItemProps(json: ["label": "x"]) }
  }

  @Test
  func `a node of another kind has no picker props`() {
    #expect(Node(id: "a", kind: .col, props: ["flow": "up"]).pickerProps == nil)
  }
}
