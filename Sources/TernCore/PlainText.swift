public import TernWire

/// A view as readable text without escapes, for output where there is no Tern: the lines
/// of `regions`' `main`, then `dock`, then `layer`, each ending with a newline.
///
/// Text kinds are their text, rows join on one line, cards and sections are a head line
/// over an indented body, tables and `kv` are aligned columns, lists are bullets,
/// progress and meters are `[####------] 40%`, motion kinds are their label, and `el` is
/// its text with block tags on lines of their own. The controls, menus, navigation, chat
/// and work kinds read as a line or a few (`[x] Wrap`, `Page 2 of 7`,
/// `- Searched tsp (done)`). It is not a copy of Tern's layout.
///
/// No escape sequence and no control character but `\n` and `\t` is written, from any
/// string, as the Go SDK strips them: a string is stripped before its width is measured,
/// and the whole text once more, so a column or a rule never counts what is not printed.
/// A string with nothing to strip is not copied.
///
/// A rule spans `columns`, from 4 to 80; text is neither wrapped nor cut, and a column is
/// padded by its count of Unicode scalars, not by display width, as the Rust SDK pads it.
/// A node that fills a slot of its parent (`head` of a card) is the child keyed by the
/// slot's name that the parent's prop of that name names by id.
///
/// A `json` node is its value as indented JSON, its keys written in the order the wire
/// sends them, sorted by their UTF-8, where the Rust SDK keeps the order they were built
/// in. A node of a kind `plain` does not know is its `text` (its `spans`, when it has them)
/// and then each of its children once, where the Rust SDK writes the children twice.
public func plain(_ regions: SurfaceRegions, columns: Int) -> String {
  var lines: [String] = []
  for root in [regions.main, regions.dock, regions.layer] {
    if let root {
      PlainText.block(root, columns, &lines)
    }
  }
  var text = ""
  for line in lines {
    text += line.trimmingEnd()
    text += "\n"
  }
  return PlainText.strip(text)
}

/// `node` as plain text, as the `main` region of a view (see ``plain(_:columns:)-(SurfaceRegions,_)``).
public func plain(_ node: Node, columns: Int) -> String {
  plain(SurfaceRegions(main: node), columns: columns)
}

/// How a view is written as plain text.
enum PlainText {
  /// The width of a progress bar, in cells.
  static let barWidth = 10
  /// Units a slider writes against its number (`72%`); others follow a space.
  static let sliderUnits = ["%", "‰", "°", "×", "x", "′", "″", "'", "\""]
  /// Currency symbols a donut writes before its numbers (`$51.4`).
  static let currencies = ["$", "€", "£", "¥"]
  /// The props that name a child that fills a slot of the node.
  static let slotNames = ["head", "end", "foot", "avatar"]
  /// The tags of an `el` that start a line of their own.
  static let blockTags = [
    "div", "p", "section", "header", "footer", "nav", "aside", "main", "article",
    "figure",
    "blockquote", "ul", "ol", "li", "dl", "dt", "dd", "h1", "h2", "h3", "h4", "pre", "hr",
    "table", "thead", "tbody", "tr", "form", "label", "button",
  ]

  /// Appends the lines of `node` to `out`.
  static func block(_ node: Node, _ columns: Int, _ out: inout [String]) {
    let props = node.props
    if props.isTrue("hidden") {
      return
    }
    switch ScalarString(value: node.kind.rawValue) {
    case "col", "split", "scroll":
      for child in node.children {
        block(child, columns, &out)
      }
    case "status":
      out.append(inline(node))
    case "row":
      let line = inline(node)
      if !line.isEmpty {
        out.append(line)
      }
    case "card", "section", "overlay":
      panel(node, columns, &out)
    case "rule":
      rule(node, columns, &out)
    case "spacer":
      out.append("")
    case "ansi":
      pushText(strip(props.textProp("text") ?? ""), &out)
    case "rows":
      for line in props.listProp("lines") {
        if let text = line.stringValue {
          out.append(strip(text))
        }
      }
    case "diff":
      diff(node, &out)
    case "editor", "input":
      let prompt = props.textProp("prompt") ?? ""
      let body: String
      if let text = props.textProp("text") {
        body =
          props.isTrue("secret") ? String(repeating: "•", count: text.utf16.count) : text
      } else {
        body = props.textProp("placeholder") ?? ""
      }
      pushText(prompt + body, &out)
    case "chart":
      out += chart(node)
    case "kv":
      keyValues(node, &out)
    case "table":
      table(node, &out)
    case "tree":
      tree(props.listProp("nodes"), 0, &out)
    case "json":
      out += prettyLines(props.value(named: "value") ?? .null)
    case "list":
      for child in node.children {
        out.append("- " + inline(child))
      }
      if node.children.isEmpty, let empty = props.textProp("empty") {
        out.append(empty)
      }
    case "item":
      out.append("- " + inline(node))
    case "picker":
      if let title = props.textProp("title") {
        out.append(title)
      }
      for item in props.listProp("items") {
        out.append("- " + (item.member("label")?.shown ?? ""))
      }
    case "checklist":
      checklist(node, &out)
    case "prefs":
      prefs(node, &out)
    case "tool", "agent":
      out.append(inline(node))
      var inner: [String] = []
      for child in node.children {
        block(child, columns, &inner)
      }
      indent(inner, &out)
    case "el":
      elBlock(node, columns, &out)
    case "shell":
      out += shellLines(node)
    default:
      controlBlock(node, columns, &out)
    }
  }

  /// A card, section or overlay: its head over its indented body and foot.
  private static func panel(_ node: Node, _ columns: Int, _ out: inout [String]) {
    var head = panelHead(node)
    if let status = node.props.stringProp("status") {
      head = head.isEmpty ? "(\(status))" : "\(head) (\(status))"
    }
    var inner: [String] = []
    for child in node.children where slot(of: child, in: node) == nil {
      block(child, columns, &inner)
    }
    if let foot = slot("foot", of: node) {
      block(foot, columns, &inner)
    }
    if head.isEmpty {
      out += inner
    } else {
      out.append(head)
      indent(inner, &out)
    }
  }

  /// A rule, with its label and time centred in it.
  private static func rule(_ node: Node, _ columns: Int, _ out: inout [String]) {
    let width = min(max(columns, 4), 80)
    let label = strip(
      [node.props.textProp("label"), node.props.textProp("time")]
        .compactMap { $0 }.joined(separator: " · "))
    if label.isEmpty {
      out.append(String(repeating: "-", count: width))
    } else {
      let side = max(width - (label.scalarCount + 2), 0) / 2
      let dashes = String(repeating: "-", count: side)
      out.append("\(dashes) \(label) \(dashes)")
    }
  }

  /// A diff's hunks' lines, else its text.
  private static func diff(_ node: Node, _ out: inout [String]) {
    guard case .array(let hunks)? = node.props.value(named: "hunks") else {
      pushText(node.props.textProp("text") ?? "", &out)
      return
    }
    for hunk in hunks {
      for line in hunk.member("lines")?.arrayValue ?? [] {
        out.append(line.stringValue ?? "")
      }
    }
  }

  /// A `kv` as aligned columns, or as one line when its layout is `inline`.
  private static func keyValues(_ node: Node, _ out: inout [String]) {
    let rows = node.props.listProp("items").map { item in
      [item.member("k")?.shown ?? "", item.member("v")?.shown ?? ""]
    }
    guard node.props.stringProp("layout").hasSameScalars(as: "inline") else {
      align(rows, [], &out)
      return
    }
    if !rows.isEmpty {
      out.append(rows.map { $0.joined(separator: " ") }.joined(separator: " · "))
    }
  }

  /// A checklist's phases, each item as `[x]`, `[>]`, `[-]`, `[!]` or `[ ]`.
  private static func checklist(_ node: Node, _ out: inout [String]) {
    for phase in node.props.listProp("phases") {
      if let title = phase.member("title") {
        out.append(title.shown)
      }
      for item in phase.member("items")?.arrayValue ?? [] {
        let mark =
          switch item.member("status")?.stringValue.map(ScalarString.init(value:)) {
          case "done": "[x]"
          case "active": "[>]"
          case "dropped": "[-]"
          case "blocked": "[!]"
          default: "[ ]"
          }
        out.append("  \(mark) \(item.member("text")?.shown ?? "")")
      }
    }
  }

  /// The kinds that read as a line or a few, and any other kind: its line, then its
  /// children.
  private static func controlBlock(_ node: Node, _ columns: Int, _ out: inout [String]) {
    let props = node.props
    switch ScalarString(value: node.kind.rawValue) {
    case "select":
      select(node, &out)
    case "switch":
      out.append("[\(props.isTrue("on") ? "x" : " ")] \(props.textProp("label") ?? "")")
    case "slider":
      slider(node, &out)
    case "field":
      field(node, columns, &out)
    case "otp":
      otp(node, &out)
    case "buttons":
      out.append(
        node.children.map(inline).filter { !$0.isEmpty }.joined(separator: " "))
    case "avatar":
      out.append(props.textProp("text") ?? "")
    case "avatars":
      let names = props.listProp("items").compactMap { $0.member("text")?.shown }
        .filter { !$0.isEmpty }.joined(separator: ", ")
      out.append(
        [names, props.textProp("label") ?? ""].filter { !$0.isEmpty }.joined(
          separator: " "))
    case "breadcrumb":
      let separator =
        props.stringProp("variant").hasSameScalars(as: "path") ? " / " : " › "
      out.append(
        props.listProp("items").compactMap { crumb in
          guard let id = crumb.member("id"), id.isStringOrNumber else {
            return nil
          }
          return nonEmpty(crumb.member("label")?.shown) ?? id.shown
        }.joined(separator: separator))
    case "pager":
      pager(node, &out)
    case "empty":
      var lines = [props.textProp("title"), props.textProp("text")].compactMap { $0 }
      for child in node.children {
        block(child, columns, &lines)
      }
      out += lines.filter { !$0.isEmpty }
    case "skeleton":
      break
    case "calendar", "date":
      if let value = props.value(named: "value") {
        out.append(dateText(value))
      } else if node.kind.rawValue.hasSameScalars(as: "date"),
        let placeholder = props.textProp("placeholder")
      {
        out.append(placeholder)
      }
    case "menu":
      out.append("[\(props.textProp("text") ?? props.textProp("title") ?? "")]")
    case "menubar":
      out.append(
        props.listProp("menus").compactMap { menu in
          guard let id = menu.member("id")?.stringValue else {
            return nil
          }
          return nonEmpty(menu.member("label")?.shown) ?? id
        }.joined(separator: "  "))
    case "nav":
      nav(node, &out)
    case "carousel":
      if !node.children.isEmpty {
        let last = Double(node.children.count - 1)
        let index = clamp(props.numberProp("index") ?? 0, 0, last)
        block(node.children[count(saturating: index)], columns, &out)
      }
    case "message":
      message(node, columns, &out)
    case "attachment":
      out.append("[attachment: \(props.stringProp("name") ?? "")]")
    case "trace":
      trace(node, columns, &out)
    case "stacktrace":
      stacktrace(node, &out)
    case "suggestions":
      for item in props.listProp("items") {
        let text = item.member("text")?.shown ?? ""
        if !text.isEmpty {
          out.append("- " + text)
        }
      }
    case "questions":
      questions(node, &out)
    default:
      // A kind `plain` does not know has its own text here and each child once, as a block.
      // Rust writes such a child twice, in the line and as a block, and this is the one
      // place `plain` follows neither port; a kind it knows keeps Rust's line.
      let line = inline(node, unknownChildren: false)
      if !line.isEmpty {
        pushText(line, &out)
      }
      for child in node.children {
        block(child, columns, &out)
      }
    }
  }

  /// A select: its label and the label of the option its value names, else the value.
  private static func select(_ node: Node, _ out: inout [String]) {
    let props = node.props
    let shown: String
    if let value = props.value(named: "value") {
      let option = props.listProp("options").first {
        JSONValue.areIdentical($0.member("value"), value)
      }
      shown = nonEmpty(option?.member("label")?.shown) ?? value.shown
    } else {
      shown = props.textProp("placeholder") ?? ""
    }
    out.append(labeled(props.textProp("label"), shown))
  }

  /// A slider: its label and its value or range with its unit.
  private static func slider(_ node: Node, _ out: inout [String]) {
    let props = node.props
    let label = props.textProp("label")
    let shown: String?
    switch props.value(named: "value") {
    case nil:
      shown = nil
    case .array(let range)?:
      shown = range.compactMap { $0.numberValue }.map(DecimalText.display).joined(
        separator: "–")
    case let value?:
      shown = value.shownAsNumber
    }
    guard let shown else {
      out.append(label ?? "")
      return
    }
    let unit = props.stringProp("unit") ?? ""
    out.append(
      labeled(
        label, withUnit(shown, unit, attached: sliderUnits.containsScalars(of: unit))))
  }

  /// A field: its label, its control, and its error, warning or hint under it.
  private static func field(_ node: Node, _ columns: Int, _ out: inout [String]) {
    let props = node.props
    var head = props.textProp("label") ?? ""
    if !head.isEmpty && props.isTrue("required") {
      head += " *"
    }
    let flagged = ["error", "warning"].lazy.compactMap { name -> JSONValue? in
      switch props.value(named: name) {
      case nil, .null?, .bool(false)?, .string("")?: nil
      case let value?: value
      }
    }.first
    let note: String
    switch flagged {
    case nil: note = props.textProp("hint") ?? ""
    case .bool(true)?: note = ""
    case let flag?: note = flag.shown
    }
    if !head.isEmpty {
      out.append(head)
    }
    for child in node.children {
      block(child, columns, &out)
    }
    if !note.isEmpty {
      out.append(note)
    }
  }

  /// A one-time code: what was typed, masked, then `_` for each digit left.
  private static func otp(_ node: Node, _ out: inout [String]) {
    let props = node.props
    let length = count(saturating: clamp(props.numberProp("length") ?? 6, 1, 12))
    let typed = (props.stringProp("text") ?? "").unicodeScalars.prefix(length)
    let dot: Unicode.Scalar?
    switch props.value(named: "mask") {
    case .bool(true)?: dot = "•"
    case .string(let mask)?: dot = mask.unicodeScalars.first
    default: dot = nil
    }
    var code = String.UnicodeScalarView()
    for scalar in typed {
      code.append(dot ?? scalar)
    }
    out.append(String(code) + String(repeating: "_", count: length - typed.count))
  }

  /// A pager: `Page 2 of 7`, or `Page 2` where it has no count.
  private static func pager(_ node: Node, _ out: inout [String]) {
    let props = node.props
    var pages = props.numberProp("pages").flatMap { $0 != 0 ? $0 : nil }
    if pages == nil, let total = props.numberProp("total"),
      let size = props.numberProp("size"), size != 0
    {
      pages = max((total / size).rounded(.up), 1)
    }
    let page = max(min(props.numberProp("page") ?? 1, pages ?? .infinity), 1)
    if let pages {
      out.append("Page \(DecimalText.display(page)) of \(DecimalText.display(pages))")
    } else {
      out.append("Page \(DecimalText.display(page))")
    }
  }

  /// A nav's items, the active one, or the one whose sub-item is active, in brackets.
  private static func nav(_ node: Node, _ out: inout [String]) {
    let active = node.props.value(named: "active")
    out.append(
      node.props.listProp("items").compactMap { item in
        guard let id = item.member("id"), id.stringValue != nil else {
          return nil
        }
        let label = nonEmpty(item.member("label")?.shown) ?? id.shown
        let current =
          JSONValue.areIdentical(active, id)
          || (item.member("items")?.arrayValue ?? []).contains {
            JSONValue.areIdentical($0.member("id"), active)
          }
        return current ? "[\(label)]" : label
      }.joined(separator: "  "))
  }

  /// A chat message: its author and time over its indented body, reactions and status.
  private static func message(_ node: Node, _ columns: Int, _ out: inout [String]) {
    let props = node.props
    let head = [props.textProp("author"), props.textProp("time")]
      .compactMap { $0 }.joined(separator: " ")
    var rest: [String] = []
    for child in node.children where slot(of: child, in: node) == nil {
      block(child, columns, &rest)
    }
    let reactions = props.listProp("reactions").compactMap { reaction -> String? in
      guard let text = nonEmpty(reaction.member("text")?.shown) else {
        return nil
      }
      guard let count = reaction.member("count")?.numberValue, count > 0 else {
        return text
      }
      return "\(text) \(DecimalText.display(count))"
    }.joined(separator: "  ")
    if !reactions.isEmpty {
      rest.append(reactions)
    }
    if let status = props.textProp("status") {
      rest.append(status)
    }
    if !head.isEmpty {
      out.append(head)
    }
    indent(rest, &out)
  }

  /// A trace: its title and status, each line, and under a line the child keyed by its id.
  private static func trace(_ node: Node, _ columns: Int, _ out: inout [String]) {
    let props = node.props
    let status = props.stringProp("status").map { "(\($0))" } ?? ""
    let title = props.textProp("title") ?? props.textProp("summary") ?? ""
    let head = [title, status].filter { !$0.isEmpty }.joined(separator: " ")
    if !head.isEmpty {
      out.append(head)
    }
    func key(_ child: Node) -> String? {
      child.props.value(named: "key")?.shown
    }
    var ids: [String] = []
    for (index, line) in props.listProp("lines").enumerated() {
      let id = nonEmpty(line.member("id")?.shown) ?? String(index)
      let words = [line.member("title"), line.member("target")].compactMap { $0?.shown }
        .filter { !$0.isEmpty }.joined(separator: " ")
      if let state = line.member("status")?.stringValue {
        out.append("- \(words) (\(state))")
      } else {
        out.append("- \(words)")
      }
      if let content = node.children.first(where: {
        key($0)?.hasSameScalars(as: id) ?? false
      }) {
        var under: [String] = []
        block(content, columns, &under)
        out += under.map { $0.isEmpty ? $0 : "    " + $0 }
      }
      ids.append(id)
    }
    for child in node.children {
      let keyed =
        key(child).map { key in ids.contains { $0.hasSameScalars(as: key) } } ?? false
      if !keyed {
        block(child, columns, &out)
      }
    }
  }

  /// A stack trace: its error, then each frame as `  at fn (file:line:col)`.
  private static func stacktrace(_ node: Node, _ out: inout [String]) {
    let error = node.props.value(named: "error")
    let head = ["type", "message"].compactMap { error?.member($0)?.shown }
      .filter { !$0.isEmpty }.joined(separator: ": ")
    if !head.isEmpty {
      out.append(head)
    }
    for frame in node.props.listProp("frames") {
      let function = nonEmpty(frame.member("fn")?.shown) ?? "<anonymous>"
      let file = frame.member("file")?.shown ?? ""
      if file.isEmpty {
        out.append("  at \(function)")
      } else {
        let place = [
          file, frame.member("line")?.shownAsNumber, frame.member("col")?.shownAsNumber,
        ]
        .compactMap { $0 }.joined(separator: ":")
        out.append("  at \(function) (\(place))")
      }
    }
  }

  /// Each question's prompt over its choices.
  private static func questions(_ node: Node, _ out: inout [String]) {
    for item in node.props.listProp("items") {
      guard item.member("id")?.stringValue != nil else {
        continue
      }
      let choices = (item.member("choices")?.arrayValue ?? []).map { choice in
        let label =
          nonEmpty(choice.member("label")?.shown)
          ?? choice.member("value")?.shown ?? choice.shown
        return "- " + label
      }
      headed(item.member("prompt")?.shown ?? "", choices, &out)
    }
  }
}
