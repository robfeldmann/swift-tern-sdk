import TernWire

/// How a `text` wraps (`wrap`). Any other name reads as ``word``.
public struct TextWrap: NamedValue, PropValue {
  /// Breaks anywhere.
  public static let char = Self(rawValue: "char")
  /// Keeps each `\n`-separated line on one line.
  public static let none = Self(rawValue: "none")
  /// Breaks between words, and by character a word longer than the line: the default.
  public static let word = Self(rawValue: "word")

  /// The name.
  public let rawValue: String

  /// The wrap named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// How long a `text`'s lines may grow (`measure`). Any other name is no cap.
public struct TextMeasure: NamedValue, PropValue {
  /// Caps the line length at 80 cells, for readable paragraphs.
  public static let prose = Self(rawValue: "prose")

  /// The name.
  public let rawValue: String

  /// The measure named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// How the spans of a `text` that cite a source look (`cite`). Any other name reads as
/// ``chip``.
public struct TextCite: NamedValue, PropValue {
  /// A small numbered accent chip after the run, one per source: the default.
  public static let chip = Self(rawValue: "chip")
  /// The run underlined in dots, with superscript numbers after it.
  public static let note = Self(rawValue: "note")
  /// The first source's domain in a pill, `+N` for more.
  public static let pill = Self(rawValue: "pill")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// How a `diff` is laid out (`mode`). Any other name reads as ``auto``.
public struct DiffMode: NamedValue, PropValue {
  /// The user's "Edits" setting decides: split when the block is wider than 112 cells,
  /// unified otherwise.
  public static let auto = Self(rawValue: "auto")
  /// Old on the left, new on the right.
  public static let split = Self(rawValue: "split")
  /// One column, numbered once per line.
  public static let unified = Self(rawValue: "unified")

  /// The name.
  public let rawValue: String

  /// The mode named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A hunk of a `diff` given directly (`hunks`).
public struct DiffHunk: Hashable, PropValue, Sendable {
  /// The first old line's number.
  let oldStart: Int?
  /// The first new line's number.
  let newStart: Int?
  /// The hunk's lines.
  let lines: [String]

  var json: JSONValue {
    var fields: [String: JSONValue] = ["lines": .array(lines.map(JSONValue.string))]
    fields["oldStart"] = oldStart.map(JSONValue.integer)
    fields["newStart"] = newStart.map(JSONValue.integer)
    return .object(fields)
  }

  /// A hunk of `lines`, each a string starting with `+`, `-` or a space (any other line,
  /// and an empty one, reads as context), numbered from `oldStart` and `newStart`, which
  /// are `1` when nil. A line starting with `\` is skipped.
  public init(oldStart: Int? = nil, newStart: Int? = nil, lines: [String]) {
    self.oldStart = oldStart
    self.newStart = newStart
    self.lines = lines
  }
}

/// A marked line of a `code` (`marks`).
public struct CodeMark: Hashable, PropValue, Sendable {
  /// The line, as the gutter numbers it.
  let line: Int
  /// Its tone.
  let tone: Tone?
  /// Its score.
  let heat: Double?
  /// Its wash.
  let wash: [Double]
  /// The byte ranges it marks.
  let ranges: [Range<Int>]

  var json: JSONValue {
    var fields: [String: JSONValue] = ["line": .integer(line)]
    fields["tone"] = tone?.json
    fields["heat"] = heat.map(JSONValue.number)
    if !wash.isEmpty {
      fields["wash"] = .array(wash.map(JSONValue.number))
    }
    if !ranges.isEmpty {
      fields["ranges"] = .array(
        ranges.map { .array([.integer($0.lowerBound), .integer($0.upperBound)]) })
    }
    return .object(fields)
  }

  /// The line `line`, counted in the gutter's numbering (from `start`, or `nums`), given a
  /// bar and number in `tone` (`accent` when nil and neither `heat` nor `wash` is given; any tone but `accent` also tints the
  /// row, and `accent` marks stay muted whatever the theme's accent, as search matches).
  /// `heat` is a score from 0 to 1 that washes the row on a ramp from untinted to a strong
  /// amber-to-red in ten steps. `wash` is a list of such scores, each clamped to 0 to 1,
  /// that washes the row as a gradient from left to right in place of the tone's tint (one
  /// value washes it flat; none, the default, sends no wash); it replaces `heat`'s flat wash.
  /// A mark with `heat` or `wash` and no `tone` draws no bar. `ranges` are byte offsets
  /// into the line's UTF-8, each from its first byte up to, not including, its last.
  public init(
    line: Int, tone: Tone? = nil, heat: Double? = nil, wash: [Double] = [],
    ranges: [Range<Int>] = []
  ) {
    self.line = line
    self.tone = tone
    self.heat = heat
    self.wash = wash
    self.ranges = ranges
  }
}

/// A run of lines of a `code` drawn as one row (`folds`).
public struct CodeFold: Hashable, PropValue, Sendable {
  /// The first line, as the gutter numbers it.
  let from: Int
  /// The last line.
  let to: Int
  /// The label.
  let label: String?
  /// The note.
  let note: Spans?
  /// The tone.
  let tone: Tone?
  /// Whether it starts open, when given.
  var opening: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  /// The card shown while the pointer rests on the row.
  let hovercard: JSONValue?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["from": .integer(from), "to": .integer(to)]
    fields["label"] = label.map(JSONValue.string)
    fields["note"] = note?.json
    fields["tone"] = tone?.json
    fields["open"] = opening.map(JSONValue.bool)
    fields["hovercard"] = hovercard
    return .object(fields)
  }

  /// The lines `from` to `to`, in the gutter's numbering, folded to one row. The row
  /// reads `label` (`... [lines {from}-{to}]` by default), with a sparkline of the lines'
  /// marks and then `note`, tinted by `tone`. A fold that overlaps an earlier one or
  /// falls outside the text is dropped.
  public init(
    from: Int, to: Int, label: String? = nil, note: (any SpansConvertible)? = nil,
    tone: Tone? = nil
  ) {
    self.init(
      from: from, to: to, label: label, note: note?.spans, tone: tone, open: nil,
      hovercard: nil)
  }

  /// The lines `from` to `to` folded as above, with `hovercard` shown as a card while the
  /// pointer rests on the row (`hovercard`).
  public init(
    from: Int, to: Int, label: String? = nil, note: (any SpansConvertible)? = nil,
    tone: Tone? = nil, hovercard: some Element<Never>
  ) {
    self.init(
      from: from, to: to, label: label, note: note?.spans, tone: tone, open: nil,
      hovercard: hovercard.anyElement.tree)
  }

  private init(
    from: Int, to: Int, label: String?, note: Spans?, tone: Tone?,
    open: Bool?,  // swiftlint:disable:this discouraged_optional_boolean

    hovercard: JSONValue?
  ) {
    self.from = from
    self.to = to
    self.label = label
    self.note = note
    self.tone = tone
    self.opening = open
    self.hovercard = hovercard
  }

  /// Whether the folds are equal in every field, their cards included.
  public static func == (left: Self, right: Self) -> Bool {
    left.from == right.from && left.to == right.to && left.label == right.label
      && left.note == right.note && left.tone == right.tone
      && left.opening == right.opening
      && left.hovercard == right.hovercard
  }

  /// Hashes every field but `hovercard`, which is a node's JSON and not hashable;
  /// equal folds still hash equally.
  public func hash(into hasher: inout Hasher) {
    hasher.combine(from)
    hasher.combine(to)
    hasher.combine(label)
    hasher.combine(note)
    hasher.combine(tone)
    hasher.combine(opening)
  }

  /// This fold open or folded as it starts (`open`). `true` only opens a fold that was not
  /// drawn before; the open state is then Tern's.
  public func open(_ open: Bool = true) -> Self {
    var copy = self
    copy.opening = open
    return copy
  }
}
