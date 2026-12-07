import TernWire

/// One run of styled text (a span): its text, the style tokens it is drawn with, an
/// effect, a link and the sources it cites. A `text` takes spans, and so does every prop
/// whose type is ``Spans``.
///
/// `TextSpan("2 min", .muted)` is a span the wire carries as
/// `{"t": "2 min", "s": "muted"}`; a span with no token, effect, link or citation is a
/// plain run the wire carries, in a list of spans, as the string itself, however it is
/// written: `" ago"`, `" of \(total)"` or `TextSpan(word)`.
public struct TextSpan: ExpressibleByStringInterpolation, Hashable, PropValue, Sendable {
  /// The text (`t`).
  let text: String
  /// The style tokens (`s`), written space-separated.
  let style: [SpanToken]
  /// The effect (`fx`).
  let effect: SpanEffect?
  /// The link (`href`).
  let link: String?
  /// The sources the run cites (`cite`).
  let citations: [Citation]

  var json: JSONValue {
    if style.isEmpty, effect == nil, link == nil, citations.isEmpty {
      return .string(text)
    }
    var fields: [String: JSONValue] = ["t": .string(text)]
    if !style.isEmpty {
      fields["s"] = .string(style.lazy.map(\.rawValue).joined(separator: " "))
    }
    fields["fx"] = effect?.json
    fields["href"] = link.map(JSONValue.string)
    switch citations.count {
    case 0: break
    case 1: fields["cite"] = citations[0].json
    default: fields["cite"] = citations.json
    }
    return .object(fields)
  }

  /// The text `text` drawn with the tokens `style`, in order
  /// (`TextSpan("+12", .ins, .num)` is `"ins num"`).
  public init(_ text: String, _ style: SpanToken...) {
    self.init(text: text, style: style, effect: nil, link: nil, citations: [])
  }

  /// A plain run of `value`.
  public init(stringLiteral value: String) {
    self.init(value)
  }

  /// A plain run of the text the interpolation writes.
  public init(stringInterpolation: DefaultStringInterpolation) {
    self.init(stringInterpolation.description)
  }

  private init(
    text: String, style: [SpanToken], effect: SpanEffect?, link: String?,
    citations: [Citation]
  ) {
    self.text = text
    self.style = style
    self.effect = effect
    self.link = link
    self.citations = citations
  }

  /// This span drawn with `effect` (`fx`).
  public func effect(_ effect: SpanEffect) -> Self {
    Self(text: text, style: style, effect: effect, link: link, citations: citations)
  }

  /// This span as a link to `link` (`href`).
  public func link(_ link: String) -> Self {
    Self(text: text, style: style, effect: effect, link: link, citations: citations)
  }

  /// This span citing `sources`, after the ones it cites already (`cite`).
  public func cite(_ sources: Citation...) -> Self {
    Self(
      text: text, style: style, effect: effect, link: link, citations: citations + sources
    )
  }
}

/// A style token of a span (`s`): one the reference lists with a static member. A theme
/// names its own tokens (`"toolDiffAdded"`), and a program names its own, so a token is
/// also written with a string literal. A token the terminal does not know draws no class.
public struct SpanToken: ExpressibleByStringLiteral, NamedValue, PropValue {
  /// The accent color.
  public static let accent = Self(rawValue: "accent")
  /// An inline code chip.
  public static let code = Self(rawValue: "code")
  /// Deleted text, struck through.
  public static let del = Self(rawValue: "del")
  /// Quieter text than ``muted``.
  public static let dim = Self(rawValue: "dim")
  /// Italic.
  public static let em = Self(rawValue: "em")
  /// The error color.
  public static let error = Self(rawValue: "error")
  /// Not drawn, still in the text.
  public static let hide = Self(rawValue: "hide")
  /// A Nerd Font glyph at icon metrics.
  public static let icon = Self(rawValue: "icon")
  /// The info color.
  public static let info = Self(rawValue: "info")
  /// Inserted text.
  public static let ins = Self(rawValue: "ins")
  /// A keycap; a key id such as `ctrl+r` draws as the platform's keys.
  public static let key = Self(rawValue: "key")
  /// The link color, without a link: give the span a ``TextSpan/link(_:)`` for one.
  public static let link = Self(rawValue: "link")
  /// A highlight, such as a search match.
  public static let mark = Self(rawValue: "mark")
  /// Tabular figures, in the mono face in a sans region.
  public static let mono = Self(rawValue: "mono")
  /// Quiet text.
  public static let muted = Self(rawValue: "muted")
  /// A number in code.
  public static let num = Self(rawValue: "num")
  /// A file path, its directory muted.
  public static let path = Self(rawValue: "path")
  /// The pending tone's color, for a word that waits on someone.
  public static let pending = Self(rawValue: "pending")
  /// Weight 600 in the primary text color.
  public static let strong = Self(rawValue: "strong")
  /// The success color.
  public static let success = Self(rawValue: "success")
  /// A page's title in its head row.
  public static let title = Self(rawValue: "title")
  /// A misspelled word, underlined in dots.
  public static let typo = Self(rawValue: "typo")
  /// The warning color.
  public static let warning = Self(rawValue: "warning")

  /// The name.
  public let rawValue: String

  /// The token named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }

  /// The token named `value`.
  public init(stringLiteral value: String) {
    self.init(rawValue: value)
  }
}

/// A span's effect (`fx`).
public struct SpanEffect: NamedValue, PropValue {
  /// No effect, where one would be given (an agent's intent shimmers unless it says so).
  public static let none = Self(rawValue: "none")
  /// The span fading in and out.
  public static let pulse = Self(rawValue: "pulse")
  /// A highlight sweeping across the characters.
  public static let shimmer = Self(rawValue: "shimmer")

  /// The name.
  public let rawValue: String

  /// The effect named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A source a span cites (`cite`): a marker follows the run, opening `href` on click.
public struct Citation: Hashable, PropValue, Sendable {
  /// Where the source is (`href`).
  let href: String
  /// Its title (`title`).
  let title: String?
  /// The number shown (`n`).
  let number: Int?
  /// The name a pill shows (`site`).
  let site: String?
  /// A quote shown in the hover card (`snippet`).
  let snippet: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["href": .string(href)]
    fields["title"] = title.map(JSONValue.string)
    fields["n"] = number.map(JSONValue.integer)
    fields["site"] = site.map(JSONValue.string)
    fields["snippet"] = snippet.map(JSONValue.string)
    return .object(fields)
  }

  /// The source at `href` titled `title`, numbered `number` (by default the next free
  /// number in order of first appearance), named `site` in a pill (by default its host)
  /// and quoted by `snippet` in its hover card.
  public init(
    _ href: String, title: String? = nil, number: Int? = nil, site: String? = nil,
    snippet: String? = nil
  ) {
    self.href = href
    self.title = title
    self.number = number
    self.site = site
    self.snippet = snippet
  }
}

/// Text a prop takes as a string or as spans: `"Deploy"`, `"\(count) files"`, or
/// `["Deploy ", TextSpan("prod", .strong)]`. It goes out in the form it was written:
/// plain text as the string, and anything made of spans as a list of strings and span
/// objects, even one plain run (`TextSpan("Files")` goes out as `["Files"]`). A kind
/// takes it as `some SpansConvertible`, so a `String` or a `[TextSpan]` goes in as
/// itself.
public struct Spans: ExpressibleByArrayLiteral, ExpressibleByStringInterpolation,
  Hashable, PropValue, Sendable, SpansConvertible
{
  /// The text, when it is one plain string.
  let plain: String?
  /// The runs, when it is not.
  let runs: [TextSpan]

  var json: JSONValue {
    plain.map(JSONValue.string) ?? runs.json
  }

  /// These spans.
  public var spans: Self {
    self
  }

  /// The plain text `text`.
  public init(_ text: some StringProtocol) {
    plain = String(text)
    runs = []
  }

  /// The spans `spans`, in order.
  public init(_ spans: TextSpan...) {
    self.init(spans)
  }

  /// The spans `spans`, in order.
  public init(_ spans: [TextSpan]) {
    plain = nil
    runs = spans
  }

  /// The spans `elements`, in order.
  public init(arrayLiteral elements: TextSpan...) {
    self.init(elements)
  }

  /// The plain text `value`.
  public init(stringLiteral value: String) {
    self.init(value)
  }

  /// The plain text the interpolation writes.
  public init(stringInterpolation: DefaultStringInterpolation) {
    self.init(stringInterpolation.description)
  }
}

/// A value a prop of text takes as itself: a `String` or a `Substring` as plain text, a
/// `TextSpan` or a `[TextSpan]` as spans, and ``Spans``. A kind declares each such prop
/// once, `_ title: some SpansConvertible`, so `Card(item.title)` and
/// `Card([TextSpan("Notes", .strong), " draft"])` both read as written.
public protocol SpansConvertible {
  /// The value as spans.
  var spans: Spans { get }
}

extension String: SpansConvertible {
  /// The string as plain text.
  public var spans: Spans {
    Spans(self)
  }
}

extension Substring: SpansConvertible {
  /// The substring as plain text.
  public var spans: Spans {
    Spans(self)
  }
}

extension TextSpan: SpansConvertible {
  /// The span alone.
  public var spans: Spans {
    Spans([self])
  }
}

extension Array: SpansConvertible where Element == TextSpan {
  /// The spans, in order.
  public var spans: Spans {
    Spans(self)
  }
}
