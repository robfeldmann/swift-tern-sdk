import TernWire

extension PlainText {
  /// The `t` of spans joined, a string span counting as itself.
  static func spansText(_ spans: [JSONValue]) -> String {
    var text = ""
    for span in spans {
      switch span {
      case .string(let string): text += string
      case .object: text += span.member("t")?.stringValue ?? ""
      default: break
      }
    }
    return text
  }

  /// The cites of a span that have an `href`, as the `href` and the cite's `n`.
  private static func cites(of span: JSONValue) -> [(href: String, number: Double?)] {
    let all: [JSONValue]
    switch span.member("cite") {
    case .array(let list)?: all = list
    case let one?: all = [one]
    case nil: all = []
    }
    return all.compactMap { cite in
      guard case .object = cite, let href = cite.member("href")?.stringValue else {
        return nil
      }
      return (href, cite.member("n")?.numberValue)
    }
  }

  /// Spans joined, each cited run followed by its sources' numbers (`[1][2]`): a cite's
  /// own `n`, else the next free number by first appearance.
  static func citedText(_ spans: [JSONValue]) -> String {
    var numbers: [(href: String, number: UInt64)] = []
    func number(of href: String) -> UInt64? {
      numbers.first { $0.href.hasSameScalars(as: href) }?.number
    }
    for span in spans {
      for cite in cites(of: span) {
        if let own = cite.number, own >= 1, number(of: cite.href) == nil {
          numbers.append((cite.href, saturating(own.rounded(.down))))
        }
      }
    }
    var taken = numbers.map { $0.number }
    var next: UInt64 = 1
    var out = ""
    for span in spans {
      out += spansText([span])
      var marks: [UInt64] = []
      for cite in cites(of: span) {
        let mark: UInt64
        if let known = number(of: cite.href) {
          mark = known
        } else {
          while taken.contains(next) {
            next += 1
          }
          taken.append(next)
          numbers.append((cite.href, next))
          mark = next
        }
        if !marks.contains(mark) {
          marks.append(mark)
        }
      }
      for mark in marks {
        out += "[\(mark)]"
      }
    }
    return out
  }

  /// A node's primary text: its `spans` with their cite marks when they are a list, else
  /// its `text`.
  static func primary(_ node: Node) -> String? {
    if case .array(let spans)? = node.props.value(named: "spans") {
      return citedText(spans)
    }
    return node.props.textProp("text")
  }

  /// `text` as lines, a final newline ending the last.
  static func pushText(_ text: String, _ out: inout [String]) {
    var text = text
    if text.utf8.last == UInt8(ascii: "\n") {
      text = String(Substring(text.utf8.dropLast()))
    }
    out += text.splitAtNewlines()
  }

  /// `inner` indented by two spaces, appended to `out`.
  static func indent(_ inner: [String], _ out: inout [String]) {
    for line in inner {
      out.append(line.isEmpty ? line : "  " + line)
    }
  }

  /// `head` over `body` indented, or `body` alone without a head.
  static func headed(_ head: String, _ body: [String], _ out: inout [String]) {
    if head.isEmpty {
      out += body
    } else {
      out.append(head)
      indent(body, &out)
    }
  }

  /// `text` unless it is nil or empty.
  static func nonEmpty(_ text: String?) -> String? {
    guard let text, !text.isEmpty else {
      return nil
    }
    return text
  }

  /// `value` as a `u64`, as Rust's `as` makes one: a negative number or NaN is 0, and a
  /// number too large for it the largest.
  static func saturating(_ value: Double) -> UInt64 {
    if value.isNaN || value <= 0 {
      0
    } else if value >= Double(UInt64.max) {
      .max
    } else {
      UInt64(value)
    }
  }

  /// `value` as a `usize`, as Rust's `as` makes one, where a count of this platform holds
  /// it.
  static func count(saturating value: Double) -> Int {
    Int(clamping: saturating(value))
  }

  /// `value` held to `lo`...`hi` as Rust's `f64::clamp` holds it, a negative zero staying.
  static func clamp(_ value: Double, _ lo: Double, _ hi: Double) -> Double {
    value < lo ? lo : (value > hi ? hi : value)
  }

  /// `value` then `unit`: against it when `attached`, else after a space.
  static func withUnit(_ value: String, _ unit: String, attached: Bool) -> String {
    if unit.isEmpty {
      value
    } else if attached {
      value + unit
    } else {
      value + " " + unit
    }
  }

  /// `label: shown`, or `shown` without a label.
  static func labeled(_ label: String?, _ shown: String) -> String {
    label.map { "\($0): \(shown)" } ?? shown
  }

  /// A calendar's or date's value: a day, or a range as `from – to` (an open range as its
  /// start).
  static func dateText(_ value: JSONValue) -> String {
    switch value {
    case .string(let day):
      return day
    case .array(let ends):
      let from = ends.first?.stringValue ?? ""
      if ends.count > 1, let to = ends[1].stringValue {
        return "\(from) – \(to)"
      }
      return from
    default:
      return ""
    }
  }

  /// Whether two optional strings are both absent or have the same scalars.
  static func areSame(_ left: String?, _ right: String?) -> Bool {
    switch (left, right) {
    case (nil, nil): true
    case (let left?, let right?): left.hasSameScalars(as: right)
    default: false
    }
  }

  /// The slot of `node` that `child` fills: the child's key when it is the name of one of
  /// the node's props, and that prop names the child by its id.
  static func slot(of child: Node, in node: Node) -> String? {
    guard let key = child.props.value(named: "key")?.stringValue,
      slotNames.contains(where: { $0.hasSameScalars(as: key) }),
      node.props.value(named: key)?.isString(child.id) ?? false
    else {
      return nil
    }
    return key
  }

  /// The child of `node` that fills the slot `name`.
  static func slot(_ name: String, of node: Node) -> Node? {
    node.children.first { slot(of: $0, in: node)?.hasSameScalars(as: name) ?? false }
  }

  /// A panel's head line: the head (text or slotted node), its `meta` and its `end` node.
  static func panelHead(_ node: Node) -> String {
    let head =
      slot("head", of: node).map(inline) ?? node.props.textProp("head") ?? ""
    let end = slot("end", of: node).map(inline) ?? ""
    return [head, node.props.textProp("meta") ?? "", end].filter { !$0.isEmpty }
      .joined(separator: "  ")
  }

  /// `[####------] 40%` for `value`, held to 0...1.
  static func bar(_ value: Double) -> String {
    let held = clamp(value, 0, 1)
    let filled = count(saturating: (held * Double(barWidth)).rounded())
    let percent = (held * 100).rounded(.toNearestOrEven)
    let shown: String
    if percent.isNaN {
      shown = "NaN"
    } else if percent == 0 && percent.sign == .minus {
      shown = "-0"
    } else {
      shown = String(Int(percent))
    }
    return "[" + String(repeating: "#", count: filled)
      + String(repeating: "-", count: barWidth - filled) + "] \(shown)%"
  }

  /// A duration in milliseconds as `1h 2m`, `3m 4s` or `5s`.
  static func duration(_ milliseconds: Double) -> String {
    let whole = (milliseconds.magnitude / 1_000).rounded(.down)
    let total: UInt64 =
      saturating(whole)
    let hours = total / 3_600
    let minutes = total / 60 % 60
    let seconds = total % 60
    if hours > 0 {
      return "\(hours)h \(minutes)m"
    }
    return minutes > 0 ? "\(minutes)m \(seconds)s" : "\(seconds)s"
  }

  /// A node as one line of text.
  static func inline(_ node: Node) -> String {
    inline(node, unknownChildren: true)
  }

  /// A node as one line of text, a node of a kind `plain` does not know holding its
  /// children's lines only when `unknownChildren`: a block writes them itself.
  static func inline(_ node: Node, unknownChildren: Bool) -> String {
    let props = node.props
    if props.isTrue("hidden") {
      return ""
    }
    func joined(_ separator: String) -> String {
      node.children.map(inline).filter { !$0.isEmpty }.joined(separator: separator)
    }
    let parts: [String]
    switch ScalarString(value: node.kind.rawValue) {
    case "card", "section", "overlay":
      let body = node.children.filter { slot(of: $0, in: node) == nil }.map(inline)
        .filter { !$0.isEmpty }.joined(separator: " ")
      return [panelHead(node), body].filter { !$0.isEmpty }.joined(separator: " ")
    case "row", "col":
      return [props.textProp("head") ?? "", joined(" ")].filter { !$0.isEmpty }
        .joined(separator: " ")
    case "status":
      return joined("  ")
    case "badge", "button":
      parts = [props.textProp("text").map { "[\($0)]" } ?? ""]
    case "stats":
      return props.listProp("items").map { item in
        let label = item.member("label")?.shown ?? ""
        let value = item.member("value")?.shown ?? ""
        if let sub = nonEmpty(item.member("sub")?.shown) {
          return "\(label): \(value) (\(sub))"
        }
        return "\(label): \(value)"
      }.joined(separator: "  ·  ")
    case "kbd":
      parts = [props.listProp("keys").map { $0.shown }.joined(separator: "+")]
    case "icon":
      parts = [props.stringProp("aria") ?? ""]
    case "image":
      parts = ["[image: \(props.stringProp("alt") ?? "image")]"]
    case "media":
      let path = props.stringProp("path") ?? "media"
      if let rev = props.stringProp("rev") {
        parts = ["[media: \(path) @ \(rev)]"]
      } else {
        parts = ["[media: \(path)]"]
      }
    case "spinner":
      parts = [props.textProp("label") ?? "..."]
    case "elapsed":
      parts = [duration(props.numberProp("stopped") ?? props.numberProp("age") ?? 0)]
    case "rate":
      parts = [
        DecimalText.display(props.numberProp("value") ?? 0),
        props.stringProp("unit") ?? "",
      ]
    case "progress", "meter":
      var value = props.numberProp("value")
      let segments = props.listProp("parts")
      if value == nil && !segments.isEmpty {
        // Rust's `sum` of `f64` starts at negative zero.
        var sum = -0.0
        for segment in segments {
          if let part = segment.member("value")?.numberValue {
            sum += part
          }
        }
        value = sum
      }
      parts = [
        value.map(bar) ?? "[..........]", props.textProp("label") ?? "",
        props.textProp("total") ?? "",
      ]
    case "chart", "select", "switch", "slider", "field", "otp", "buttons", "avatar",
      "avatars", "breadcrumb", "pager", "empty", "skeleton", "calendar", "date", "menu",
      "menubar", "nav", "split", "scroll", "carousel", "message", "attachment", "trace",
      "stacktrace", "shell", "suggestions", "questions":
      var lines: [String] = []
      block(node, 80, &lines)
      return lines.map { $0.trimmed() }.filter { !$0.isEmpty }.joined(separator: " ")
    case "effort":
      parts = [props.stringProp("level") ?? ""]
    case "item":
      parts = [
        props.textProp("label") ?? "", props.textProp("detail") ?? "",
        props.textProp("value") ?? "",
      ]
    case "tabs":
      let active = props.stringProp("active")
      parts = [
        props.listProp("items").map { tab in
          let label = tab.member("label")?.shown ?? ""
          return areSame(tab.member("id")?.stringValue, active) ? "[\(label)]" : label
        }.joined(separator: "  ")
      ]
    case "seg":
      parts = [primary(node) ?? "", unknownChildren ? joined(" ") : ""]
    case "toast":
      parts = [props.textProp("text") ?? "", props.textProp("sub") ?? ""]
    case "tool":
      var all = [
        props.textProp("title") ?? props.textProp("name") ?? "",
        props.textProp("target") ?? "",
      ]
      all += props.listProp("meta").map { $0.shown }
      all.append(props.stringProp("status").map { "(\($0))" } ?? "")
      parts = all
    case "agent":
      parts = [
        props.textProp("name") ?? "", props.textProp("task") ?? "",
        props.stringProp("status").map { "(\($0))" } ?? "",
      ]
    case "el":
      return elInline(node)
    default:
      parts = [primary(node) ?? "", unknownChildren ? joined(" ") : ""]
    }
    return parts.filter { !$0.isEmpty }.joined(separator: " ")
  }

  /// The tag of an `el`, `div` when it has none.
  private static func tag(_ node: Node) -> String {
    node.props.stringProp("tag") ?? "div"
  }

  /// Whether a child of an `el` starts a line of its own.
  private static func isBlock(_ node: Node) -> Bool {
    !node.kind.rawValue.hasSameScalars(as: "el")
      || blockTags.containsScalars(of: tag(node))
  }

  /// An `el` and its children as one line.
  private static func elInline(_ node: Node) -> String {
    switch ScalarString(value: tag(node)) {
    case "input":
      let on = node.props.isTrue("checked")
      if node.props.stringProp("type").hasSameScalars(as: "radio") {
        return on ? "(*)" : "( )"
      }
      return on ? "[x]" : "[ ]"
    case "hr":
      return "---"
    default:
      break
    }
    var parts: [String] = []
    if let text = node.props.textProp("text") {
      parts.append(text)
    }
    parts += node.children.map(inline).filter { !$0.isEmpty }
    let body = parts.joined(separator: " ")
    return tag(node).hasSameScalars(as: "button") ? "[ \(body) ]" : body
  }

  /// An `el` as lines: inline content joins, block children start lines.
  static func elBlock(_ node: Node, _ columns: Int, _ out: inout [String]) {
    if node.props.isTrue("hidden") {
      return
    }
    switch ScalarString(value: tag(node)) {
    case "table", "thead", "tbody":
      var rows: [[String]] = []
      collectRows(node, &rows)
      align(rows, [], &out)
      return
    case "tr":
      out.append(node.children.map(inline).joined(separator: "  "))
      return
    case "hr":
      out.append(String(repeating: "-", count: min(max(columns, 4), 80)))
      return
    case "label", "button":
      out.append(elInline(node))
      return
    default:
      break
    }
    let prefix = tag(node).hasSameScalars(as: "li") ? "- " : ""
    var inner: [String] = []
    var line = node.props.textProp("text") ?? ""
    for child in node.children {
      if isBlock(child) {
        if !line.isEmpty {
          inner.append(line)
          line = ""
        }
        if child.kind.rawValue.hasSameScalars(as: "el") {
          elBlock(child, columns, &inner)
        } else {
          block(child, columns, &inner)
        }
      } else {
        let part = inline(child)
        if !part.isEmpty {
          if !line.isEmpty && line.unicodeScalars.last != " " {
            line += " "
          }
          line += part
        }
      }
    }
    if !line.isEmpty {
      inner.append(line)
    }
    switch ScalarString(value: tag(node)) {
    case "ul", "ol", "blockquote", "dd":
      indent(inner, &out)
    default:
      for (index, text) in inner.enumerated() {
        out.append(index == 0 ? prefix + text : text)
      }
    }
  }

  /// The rows (`tr`) of an `el` table as cells.
  private static func collectRows(_ node: Node, _ rows: inout [[String]]) {
    for child in node.children where child.kind.rawValue.hasSameScalars(as: "el") {
      switch ScalarString(value: tag(child)) {
      case "tr": rows.append(child.children.map(inline))
      case "thead", "tbody": collectRows(child, &rows)
      default: break
      }
    }
  }
}
