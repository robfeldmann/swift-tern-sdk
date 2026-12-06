import TernSDK

/// The sizes the form offers, in the order it draws them, each with its label.
let sizes: [(value: String, label: String)] = [
  (value: "s", label: "Small"),
  (value: "m", label: "Medium"),
  (value: "l", label: "Large"),
]

/// The form's style sheet, as the TypeScript example's `css` template gives it, for the
/// surface's sheet `main`.
let stylesheet = """

     .ask {
        display: flex;
        flex-direction: column;
        gap: 8px;
        max-width: 460px;
        padding: 10px 12px;
        border-radius: 8px;
        background: var(--card);
        box-shadow: inset 0 0 0 1px var(--l2);
     }
     .ask p {
        margin: 0;
     }
     .ask .sizes {
        display: flex;
        gap: 14px;
     }
     .ask :checked + span {
        color: var(--accent);
     }

  """

/// The form: the question, three radios named `size`, and a Create button that submits
/// the form's values. Its ids are the TypeScript example's: `main.ask.sizes.m.r`, and so
/// on. Nothing in it sends an action of its own.
func askPage() -> Page<Never> {
  Page(
    main: Col {
      form {
        p { "Which size?" }.id("q")
        div {
          for size in sizes {
            label {
              input(type: .radio, name: "size", value: size.value).id("r")
              span { size.label }.id("t")
            }
            .id(size.value)
          }
        }
        .id("sizes")
        .class("sizes")
        Button("Create").variant(.primary).gestures(click: "submit").id("go")
      }
      .id("ask")
      .class("ask")
    })
}

/// The line the example prints for the values the form submitted: `Picked Medium (m).`
/// for a size the values name from `sizes`, and `No size picked.` for any other values.
func answerLine(_ values: [String: JSONValue]) -> String {
  guard case .string(let picked)? = values["size"],
    let size = sizes.first(where: { $0.value == picked })
  else {
    return "No size picked."
  }
  return "Picked \(size.label) (\(picked))."
}

#if os(macOS) || os(Linux) || os(Windows)
  /// The values `answerLine` reads from an answer: a submit's values, none when the user
  /// cancelled, and nil when there is no Tern to ask in, where the plain path asks
  /// instead.
  func values(of answer: Answer<Never>) -> [String: JSONValue]? {
    switch answer {
    case .cancelled:
      return [:]
    case .submitted(let event, _):
      return event.values
    case .unsupported:
      return nil
    }
  }
#endif
