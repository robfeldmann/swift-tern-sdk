import Foundation
import TernSDK

/// The line the chat opens with, in Markdown.
let greeting = "Type a message and press **Enter**. **Escape** quits."

/// Who wrote a message: the program, or the user.
enum Speaker {
  /// The program, whose message is its reply.
  case tern
  /// The user, whose message is the draft they sent.
  case you

  /// The card's head: the speaker's name.
  var head: String {
    switch self {
    case .you: "you"
    case .tern: "tern"
    }
  }

  /// The card's tone: the user's messages are drawn in the user's tone.
  var tone: Tone {
    switch self {
    case .you: .user
    case .tern: .neutral
    }
  }
}

/// A message in the transcript: who wrote it and its Markdown source.
struct Message: Equatable {
  /// Who wrote it.
  let speaker: Speaker
  /// Its Markdown source.
  let text: String
}

/// The chat's state: the transcript and the draft the user types in.
struct Chat {
  /// The transcript, oldest first; it opens with the greeting.
  private(set) var messages = [Message(speaker: .tern, text: greeting)]
  /// The draft the editor shows.
  private(set) var draft = Draft()

  /// Applies one key the user pressed. Escape, Control-C and Control-D quit, which returns
  /// false. A plain Enter sends the draft; any other key edits it.
  mutating func handle(_ key: Key) -> Bool {
    let control = key.modifiers.contains(.control)
    if key.name == "escape" || (control && (key.name == "c" || key.name == "d")) {
      return false
    }
    if key.name == "enter" && !key.modifiers.contains(.shift)
      && !key.modifiers.contains(.option)
    {
      send()
    } else {
      draft.edit(key)
    }
    return true
  }

  /// The page: the transcript in `main`, and the composer with a status strip in `dock`.
  func page() -> Page<Never> {
    Page(
      main: Col {
        for (index, message) in messages.enumerated() {
          Card(message.speaker.head) {
            Md(message.text).id("t")
          }
          .tone(message.speaker.tone)
          .id("m\(index)")
        }
      },
      dock: Col {
        Editor(draft.text)
          .cursor(draft.cursor)
          .placeholder("Message")
          .prompt("> ")
          .id("ed")
        Status {
          Seg("\(messages.count) messages", icon: IconName(rawValue: "message"))
            .id("n")
          Seg("Enter sends, Esc quits", side: .right)
            .id("keys")
        }
        .id("bar")
      })
  }

  /// Sends the draft: a draft that is not blank joins the transcript with the reply to it.
  /// The draft is emptied either way.
  private mutating func send() {
    let text = draft.text
    if !trimmed(text).isEmpty {
      messages.append(Message(speaker: .you, text: text))
      messages.append(Message(speaker: .tern, text: reply(text)))
    }
    draft = Draft()
  }
}

/// The text without its leading and trailing whitespace.
func trimmed(_ text: String) -> String {
  text.trimmingCharacters(in: .whitespacesAndNewlines)
}

/// The program's reply to `text`: the text in italics, and its number of words.
func reply(_ text: String) -> String {
  let said = trimmed(text)
  let words = said.unicodeScalars.split(whereSeparator: \.properties.isWhitespace).count
  return "You said *\(said)* (\(words) word\(words == 1 ? "" : "s"))."
}
