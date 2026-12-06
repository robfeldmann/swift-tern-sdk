import TernWire

extension PlainText {
  /// The readable fallback of the host's canonical shell presentation.
  static func shellLines(_ node: Node) -> [String] {
    guard let presentation = node.props.value(named: "presentation") else {
      return []
    }
    let view = presentation.field("preferences").field("view").stringValue ?? "pseudo"
    var out = (presentation.member("rows")?.arrayValue ?? []).map {
      shellRow($0, raw: view.hasSameScalars(as: "raw"))
    }
    if let output = nonEmpty(presentation.field("output").stringValue) {
      out += output.splitAtNewlines()
    }
    if let message = nonEmpty(presentation.field("message").stringValue) {
      out.append(message)
    }
    return out
  }

  /// A command row: its segments, a mark where one failed, its watches, and unless `raw`
  /// its depth and its meta.
  private static func shellRow(_ row: JSONValue, raw: Bool) -> String {
    var failed: [String] = []
    var command = ""
    let own = row.field("node").stringValue
    var gutter = false
    var marked = false
    let rowFailed = row.field("state").isString("fail")
    for segment in row.member("segments")?.arrayValue ?? [] {
      let node =
        segment.field("executionNode").stringValue ?? segment.field("node").stringValue
        ?? own
      if segment.field("state").isString("fail")
        && !(node.map { node in failed.contains { $0.hasSameScalars(as: node) } } ?? false)
      {
        marked = true
        if command.isEmpty && rowFailed {
          gutter = true
        } else {
          command += "× "
        }
        if let node {
          failed.append(node)
        }
      }
      command += segment.field("text").stringValue ?? ""
    }
    var scalars = command.unicodeScalars
    if scalars.last == "\n" {
      scalars.removeLast()
      if scalars.last == "\r" {
        scalars.removeLast()
      }
    }
    command = String(scalars)
    let glyph = gutter || (rowFailed && !marked) ? "× " : ""
    for watch in row.member("annotations")?.arrayValue ?? [] {
      let name = watch.field("name").stringValue ?? ""
      let value = watch.field("value").stringValue ?? ""
      command += "  ‹\(name) = \(value)›"
    }
    if raw {
      return glyph + command
    }
    var depth = 0
    if case .integer(let integer) = row.field("depth"), integer >= 0 {
      depth = integer
    }
    let meta = nonEmpty(row.field("meta").stringValue).map { "  " + $0 } ?? ""
    return glyph + String(repeating: "  ", count: depth) + command + meta
  }
}
