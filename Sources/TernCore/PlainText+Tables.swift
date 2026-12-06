import TernWire

extension PlainText {
  /// Where the last scan of each kind of string sequence stopped without ending its
  /// sequence. A scan that starts before that stop meets the same stop, and fails the same
  /// way, so it is not made again: an unended introducer would otherwise rescan the rest
  /// of the string, and a string of them cost its length squared.
  private struct FailedScans {
    /// The stop of the last OSC scan that failed; -1 before one.
    var osc = -1
    /// The stop of the last DCS, SOS, PM or APC scan that failed; -1 before one.
    var string = -1
  }

  /// The eighths blocks a sparkline is drawn with, low to high.
  private static let sparks: [Character] = ["▁", "▂", "▃", "▄", "▅", "▆", "▇", "█"]

  /// Values as a block sparkline, scaled to `min`...`max` (default: their own range).
  static func sparkline(_ values: [Double], min: Double?, max: Double?) -> String {
    var low = Double.infinity
    var high = -Double.infinity
    for value in values {
      low = value < low ? value : low
      high = value > high ? value : high
    }
    let lo = min ?? low
    let hi = max ?? high
    let span = hi - lo
    let top = Double(sparks.count - 1)
    var out = ""
    for value in values {
      let at = span > 0 ? ((value - lo) / span * top).rounded() : 0
      out.append(sparks[count(saturating: clamp(at, 0, top))])
    }
    return out
  }

  /// Rows of cells aligned in columns separated by two spaces; `right` marks columns
  /// aligned to the end.
  static func align(_ cells: [[String]], _ right: [Bool], _ out: inout [String]) {
    let rows = cells.map { $0.map(strip) }
    var widths = [Int](repeating: 0, count: rows.map { $0.count }.max() ?? 0)
    for row in rows {
      for (index, cell) in row.enumerated() {
        widths[index] = Swift.max(widths[index], cell.scalarCount)
      }
    }
    for row in rows {
      var line = ""
      for (index, cell) in row.enumerated() {
        if index > 0 {
          line += "  "
        }
        let padding = String(repeating: " ", count: widths[index] - cell.scalarCount)
        if index < right.count && right[index] {
          line += padding + cell
        } else {
          line += cell + padding
        }
      }
      out.append(line)
    }
  }

  /// The numbers of chart series entries (bare or `{value}`), gaps dropped.
  private static func chartValues(_ entries: [JSONValue]) -> [Double] {
    entries.compactMap { ($0.member("value") ?? $0).numberValue }
  }

  /// A chart's lines: its `summary`, else a `line` or `area` chart as a sparkline per
  /// series and a `donut` as its segments.
  static func chart(_ node: Node) -> [String] {
    if let summary = node.props.textProp("summary") {
      return [summary]
    }
    let series = node.props.listProp("series")
    switch node.props.stringProp("kind").map(ScalarString.init(value:)) {
    case "line", "area":
      let several = series.filter { $0.member("values")?.arrayValue != nil }
      if several.isEmpty {
        return [sparkline(chartValues(series), min: nil, max: nil)]
      }
      return several.map { entry in
        let spark = sparkline(
          chartValues(entry.member("values")?.arrayValue ?? []), min: nil, max: nil)
        if let label = nonEmpty(entry.member("label")?.shown) {
          return "\(label) \(spark)"
        }
        return spark
      }
    case "donut":
      let unit = node.props.stringProp("unit") ?? ""
      let attached =
        unit.unicodeScalars.first.map { ["%", "×", "°"].contains($0) } ?? false
      var segments: [String] = []
      for entry in series {
        guard let value = (entry.member("value") ?? entry).numberValue else {
          continue
        }
        let shown: String
        if currencies.containsScalars(of: unit) {
          // A currency symbol leads the number, after any minus sign.
          shown = (value < 0 ? "−" : "") + unit + DecimalText.display(value.magnitude)
        } else {
          shown = withUnit(DecimalText.display(value), unit, attached: attached)
        }
        if let label = nonEmpty(entry.member("label")?.shown) {
          segments.append("\(label) \(shown)")
        } else {
          segments.append(shown)
        }
      }
      return [segments.joined(separator: "  ")]
    default:
      return []
    }
  }

  /// A `table` as aligned columns.
  static func table(_ node: Node, _ out: inout [String]) {
    let cols = node.props.listProp("cols").filter {
      if case .object = $0 { true } else { false }
    }
    let right = cols.map {
      $0.member("align")?.stringValue.hasSameScalars(as: "end") ?? false
    }
    var rows: [[String]] = []
    if cols.contains(where: { !($0.member("head")?.shown ?? "").isEmpty }) {
      rows.append(cols.map { $0.member("head")?.shown ?? "" })
    }
    let bodyRows = node.props.listProp("rows")
    for row in bodyRows {
      let cells = row.member("cells")
      rows.append(
        cols.map { col in
          let id = col.member("id")?.stringValue ?? ""
          return cells?.member(id).map(cellText) ?? ""
        })
    }
    align(rows, right, &out)
    if bodyRows.isEmpty, let empty = node.props.textProp("empty") {
      out.append(empty)
    }
  }

  /// A table cell as text: meters as bars, sparklines as blocks, badges and buttons
  /// bracketed.
  private static func cellText(_ cell: JSONValue) -> String {
    guard case .object = cell else {
      return cell.shown
    }
    if let meter = cell.member("meter") {
      return meter.member("value")?.numberValue.map(bar) ?? ""
    }
    if let spark = cell.member("spark") {
      let values = (spark.member("values")?.arrayValue ?? []).compactMap {
        $0.numberValue
      }
      return sparkline(
        values, min: spark.member("min")?.numberValue,
        max: spark.member("max")?.numberValue)
    }
    if let chip = cell.member("badge") ?? cell.member("button") {
      return chip.member("text").map { "[\($0.shown)]" } ?? ""
    }
    return cell.member("text")?.shown ?? ""
  }

  /// `tree` items as nested bullets.
  static func tree(_ items: [JSONValue], _ depth: Int, _ out: inout [String]) {
    for item in items {
      let label = item.member("label")?.shown ?? ""
      out.append(String(repeating: "  ", count: depth) + "- " + label)
      if let children = item.member("children")?.arrayValue {
        tree(children, depth + 1, &out)
      }
    }
  }

  /// A `prefs` page: its title, then each section's rows as `label: value`.
  static func prefs(_ node: Node, _ out: inout [String]) {
    out.append(node.props.stringProp("title") ?? "Settings")
    for section in node.props.listProp("sections") {
      if let title = section.member("title")?.stringValue {
        out.append("  " + title)
      }
      for row in section.member("rows")?.arrayValue ?? [] {
        let id = row.member("id")?.stringValue ?? ""
        let label = row.member("label")?.stringValue ?? id
        var value = ""
        if let control = row.member("control") {
          let shown = ["on", "value", "values", "label"].lazy.compactMap {
            control.member($0)
          }
          .first
          switch shown {
          case .array(let values)?:
            value = values.map { $0.shown }.joined(separator: ", ")
          case .bool(let flag)?: value = flag ? "on" : "off"
          case let other?: value = other.shown
          case nil: break
          }
        }
        out.append("    \(label): \(value)")
      }
    }
  }

  /// Whether `text` holds a scalar `strip` removes or starts a sequence with: a control
  /// character but `\n` and `\t`, DEL, or a C1 character (U+0080 to U+009F, `C2 80` to
  /// `C2 9F` in UTF-8). Every escape sequence starts with one of them.
  static func needsStrip(_ text: String) -> Bool {
    var previous: UInt8 = 0
    for byte in text.utf8 {
      if byte < 0x20 && byte != 0x0A && byte != 0x09 || byte == 0x7F
        || previous == 0xC2 && (0x80...0x9F).contains(byte)
      {
        return true
      }
      previous = byte
    }
    return false
  }

  /// `text` without its escape sequences (CSI, OSC, DCS, SOS, PM and APC, in their 7-bit
  /// and 8-bit forms, and two-character ones such as `ESC c`) and without any control
  /// character but `\n` and `\t` (C0, DEL and C1), which is how the Go SDK writes a
  /// string. A sequence that is not ended is not removed whole: its introducer goes, and
  /// its payload stays as text. A string with nothing to remove is returned as it is.
  static func strip(_ text: String) -> String {
    guard needsStrip(text) else {
      return text
    }
    let scalars = Array(text.unicodeScalars)
    var out = String.UnicodeScalarView()
    var failed = FailedScans()
    var index = 0
    while index < scalars.count {
      if let end = sequenceEnd(scalars, from: index, failed: &failed) {
        index = end
        continue
      }
      let value = scalars[index].value
      if !(value < 0x20 && value != 0x0A && value != 0x09
        || (0x7F...0x9F).contains(value))
      {
        out.append(scalars[index])
      }
      index += 1
    }
    return String(out)
  }

  /// The index after the escape sequence that starts at `start`, or nil when none does.
  private static func sequenceEnd(
    _ scalars: [Unicode.Scalar], from start: Int, failed: inout FailedScans
  ) -> Int? {
    let first = scalars[start].value
    guard first == 0x1B || (0x90...0x9F).contains(first) else {
      return nil
    }
    let second = start + 1 < scalars.count ? scalars[start + 1].value : nil
    let esc: UInt32 = 0x1B
    let st: UInt32 = 0x9C
    // CSI: parameters, intermediates, a final byte.
    if first == 0x9B || (first == esc && second == 0x5B) {
      var at = start + (first == esc ? 2 : 1)
      while at < scalars.count, (0x30...0x3F).contains(scalars[at].value) { at += 1 }
      while at < scalars.count, (0x20...0x2F).contains(scalars[at].value) { at += 1 }
      if at < scalars.count, (0x40...0x7E).contains(scalars[at].value) {
        return at + 1
      }
    }
    // OSC: a payload without BEL, ESC or ST, ended by BEL, ESC \ or ST.
    if first == 0x9D || (first == esc && second == 0x5D) {
      var at = start + (first == esc ? 2 : 1)
      if at > failed.osc {
        while at < scalars.count, ![0x07, esc, st].contains(scalars[at].value) { at += 1 }
        if at < scalars.count {
          if scalars[at].value != esc {
            return at + 1
          }
          if at + 1 < scalars.count, scalars[at + 1] == "\\" {
            return at + 2
          }
        }
        failed.osc = at
      }
    }
    // DCS, SOS, PM and APC: a payload without ESC or ST, ended by ESC \ or ST.
    let introduces =
      [0x90, 0x98, 0x9E, 0x9F].contains(first)
      || (first == esc && [0x50, 0x58, 0x5E, 0x5F].contains(second ?? 0))
    if introduces {
      var at = start + (first == esc ? 2 : 1)
      if at > failed.string {
        while at < scalars.count, ![esc, st].contains(scalars[at].value) { at += 1 }
        if at < scalars.count {
          if scalars[at].value == st {
            return at + 1
          }
          if at + 1 < scalars.count, scalars[at + 1] == "\\" {
            return at + 2
          }
        }
        failed.string = at
      }
    }
    // Two characters: ESC, intermediates, a final byte.
    if first == esc {
      var at = start + 1
      while at < scalars.count, (0x20...0x2F).contains(scalars[at].value) { at += 1 }
      if at < scalars.count, (0x40...0x7E).contains(scalars[at].value) {
        return at + 1
      }
    }
    return nil
  }

  /// A JSON value as `serde_json`'s pretty printer writes it, a line each, the keys of an
  /// object in UTF-8 order.
  static func prettyLines(_ value: JSONValue) -> [String] {
    var text = ""
    pretty(value, 0, &text)
    return text.splitAtNewlines()
  }

  /// Writes `value` at `depth` levels of indent.
  private static func pretty(_ value: JSONValue, _ depth: Int, _ out: inout String) {
    switch value {
    case .null:
      out += "null"
    case .bool(let flag):
      out += flag ? "true" : "false"
    case .integer(let integer):
      out += String(integer)
    case .number(let number):
      out += DecimalText.scientific(number)
    case .string(let string):
      quote(string, &out)
    case .array(let elements):
      guard !elements.isEmpty else {
        out += "[]"
        return
      }
      out += "[\n"
      for (index, element) in elements.enumerated() {
        out += String(repeating: "  ", count: depth + 1)
        pretty(element, depth + 1, &out)
        out += index + 1 < elements.count ? ",\n" : "\n"
      }
      out += String(repeating: "  ", count: depth) + "]"
    case .object(let fields):
      guard !fields.isEmpty else {
        out += "{}"
        return
      }
      let names = fields.keys.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
      out += "{\n"
      for (index, name) in names.enumerated() {
        out += String(repeating: "  ", count: depth + 1)
        quote(name, &out)
        out += ": "
        pretty(fields[name] ?? .null, depth + 1, &out)
        out += index + 1 < names.count ? ",\n" : "\n"
      }
      out += String(repeating: "  ", count: depth) + "}"
    }
  }

  /// Writes `string` quoted and escaped as `serde_json` writes it.
  private static func quote(_ string: String, _ out: inout String) {
    out += "\""
    for scalar in string.unicodeScalars {
      switch scalar {
      case "\"": out += "\\\""
      case "\\": out += "\\\\"
      case "\u{08}": out += "\\b"
      case "\u{09}": out += "\\t"
      case "\u{0A}": out += "\\n"
      case "\u{0C}": out += "\\f"
      case "\u{0D}": out += "\\r"
      default:
        if scalar.value < 0x20 {
          let hex = String(scalar.value, radix: 16)
          out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
        } else {
          out.unicodeScalars.append(scalar)
        }
      }
    }
    out += "\""
  }
}
