import TernWire

/// A rich Markdown document the user reads, selects, edits in place and comments on
/// (`doc`): omp's dialect of Markdown, drawn with a margin for comments.
///
/// The kind is omp's and the wire's, outside the reference's pages (Tern's `hello` does
/// not list it), and it is a text kind. The source is the node's `text`, which the
/// program owns: an edit the user makes arrives as a `change` event with the whole new
/// source (``onChange(_:)``), and a program that wants the edit kept sends it back as the
/// `text`, which a document ignores when it equals its own current source. A document
/// has no children, and no event of its own beyond the four it answers: `change`,
/// `comment`, `uncomment` and `editing`. A terminal that does not draw documents draws
/// the node as the plain text of its source.
public struct Doc<Action>: Element {
  /// This document, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A document of the Markdown source `text` (`text`); one with no source is empty.
  public init(_ text: String? = nil) {
    anyElement = AnyElement(kind: .doc)
    anyElement.set("text", text)
  }

  /// This document, or not, entered into for editing in place by a double click (`edit`);
  /// Esc or a press outside leaves it.
  public func edit(_ on: Bool = true) -> Self {
    setting("edit", on)
  }

  /// This document, or not, offering a Comment bubble when the user holds a still,
  /// non-empty selection (`comment`).
  public func comment(_ on: Bool = true) -> Self {
    setting("comment", on)
  }

  /// This document with `comments` drawn in its margin (`comments`).
  public func comments(_ comments: [DocMarginComment]) -> Self {
    setting("comments", comments)
  }

  /// This document scrolled so the heading `jump` names sits at its top (`jump`); each new
  /// `n` scrolls again.
  public func jump(_ jump: DocHeadingJump) -> Self {
    setting("jump", jump)
  }

  /// This document sending what `action` makes of its whole new Markdown source when the
  /// user edits it in place (the `change` event's `text`), about 300 ms after typing
  /// pauses and when editing ends. The later of two handlers for one event wins.
  public func onChange(_ action: @escaping (String) -> Action) -> Self {
    answering(.change) { event in
      guard case .change(let change) = event, let text = change.text else {
        return nil
      }
      return action(text)
    }
  }

  /// This document sending what `action` makes of a comment the user made or edited (the
  /// `comment` event). The later of two handlers for one event wins.
  public func onComment(_ action: @escaping (DocCommentRequest) -> Action) -> Self {
    answering(.comment) { event in
      guard case .comment(let comment) = event else {
        return nil
      }
      switch comment.target {
      case .quote(let quote, let at):
        return action(.new(quote: quote, at: at, note: comment.note))
      case .existing(let id):
        return action(.note(id: id, note: comment.note))
      }
    }
  }

  /// This document sending what `action` makes of the id of a comment the user deleted
  /// (the `uncomment` event's `comment`). The later of two handlers for one event wins.
  public func onUncomment(_ action: @escaping (String) -> Action) -> Self {
    answering(.uncomment) { event in
      guard case .uncomment(let uncomment) = event else {
        return nil
      }
      return action(uncomment.comment)
    }
  }

  /// This document sending what `action` makes of whether in-place editing started or
  /// ended (the `editing` event's `on`). The later of two handlers for one event wins.
  public func onEditing(_ action: @escaping (Bool) -> Action) -> Self {
    answering(.editing) { event in
      guard case .editing(let editing) = event else {
        return nil
      }
      return action(editing.on)
    }
  }
}

/// A comment drawn in a `doc`'s margin, anchored to a quote of its source (`comments`).
public struct DocMarginComment: Hashable, PropValue, Sendable {
  /// The program's name for the comment (`id`), which the `comment` and `uncomment`
  /// events give back.
  let id: String
  /// The commented source text (`quote`).
  let quote: String
  /// The UTF-16 offset of the quote's first character in the source (`at`), or nil.
  let at: Int?
  /// The comment's note (`note`).
  let note: String

  var json: JSONValue {
    var fields: [String: JSONValue] = [
      "id": .string(id), "quote": .string(quote), "note": .string(note),
    ]
    if let at {
      fields["at"] = .integer(at)
    }
    return .object(fields)
  }

  /// The comment `id` with `note` on `quote`. `at` is the UTF-16 offset of the quote's
  /// first character in the source; where it is nil or the quote is not there, the
  /// comment is on the quote's first occurrence.
  public init(id: String, quote: String, at: Int? = nil, note: String) {
    self.id = id
    self.quote = quote
    self.at = at
    self.note = note
  }
}

/// A heading a `doc` scrolls to the top (`jump`).
public struct DocHeadingJump: Hashable, PropValue, Sendable {
  /// The heading's number (`heading`): 0-based, in document order, every level counted.
  let heading: Int
  /// The request's counter (`n`): each new one scrolls again.
  let n: Int

  var json: JSONValue {
    .object(["heading": .integer(heading), "n": .integer(n)])
  }

  /// A jump to heading `heading`, asked for as request `n`.
  public init(heading: Int, n: Int) {
    self.heading = heading
    self.n = n
  }
}

/// What the user did to a comment of a `doc` (the `comment` event).
public enum DocCommentRequest: Hashable, Sendable {
  /// A new comment with `note` on `quote`, whose first character is at UTF-16 offset `at`
  /// of the source the user saw.
  case new(quote: String, at: Int, note: String)
  /// The note of the existing comment `id`, edited to `note`.
  case note(id: String, note: String)
}
