import TernSDK

/// The chat's editor: its text and its caret, as `chat-draft.ts` keeps them. The caret is a
/// UTF-16 offset into the text, and it moves and deletes by code point, so it never splits
/// a surrogate pair.
struct Draft: Equatable {
  /// The text the editor shows.
  var text = ""
  /// The caret: a UTF-16 offset into `text` at a code point's boundary.
  var cursor = 0

  /// The caret one code point before `cursor`, or 0 at the start.
  private var previousCaret: Int {
    guard cursor > 0 else {
      return 0
    }
    let scalar = text.unicodeScalars.index(before: index(cursor))
    return cursor - UTF16.width(text.unicodeScalars[scalar])
  }

  /// The caret one code point after `cursor`, or the end of the text.
  private var nextCaret: Int {
    let at = index(cursor)
    guard at < text.endIndex else {
      return cursor
    }
    return cursor + UTF16.width(text.unicodeScalars[at])
  }

  /// Applies an editing key, as `editDraft` does. Arrows, Delete and Backspace move and
  /// delete by code point; Home and End (or Control-A and Control-E) jump to the ends; a
  /// key that types text, a paste included, inserts it, and Enter inserts a newline. The
  /// chat handles a plain Enter, which sends, before it gets here.
  mutating func edit(_ key: Key) {
    let control = key.modifiers.contains(.control)
    if key.name == "backspace" && cursor > 0 {
      let before = previousCaret
      let lower = index(before)
      let upper = index(cursor)
      text.removeSubrange(lower..<upper)
      cursor = before
    } else if key.name == "delete" {
      let lower = index(cursor)
      let upper = index(nextCaret)
      text.removeSubrange(lower..<upper)
    } else if key.name == "left" {
      cursor = previousCaret
    } else if key.name == "right" {
      cursor = nextCaret
    } else if key.name == "home" || (control && key.name == "a") {
      cursor = 0
    } else if key.name == "end" || (control && key.name == "e") {
      cursor = text.utf16.count
    } else {
      let inserted = key.name == "enter" ? "\n" : key.text
      if let inserted {
        let at = index(cursor)
        text.insert(contentsOf: inserted, at: at)
        cursor += inserted.utf16.count
      }
    }
  }

  /// The text's index `units` UTF-16 units from its start.
  private func index(_ units: Int) -> String.Index {
    text.utf16.index(text.utf16.startIndex, offsetBy: units)
  }
}
