import TernWire

/// Text in one or more styles (`text`): a plain string, or spans.
///
/// `Text("Saved")` and `Text(file.name)` are plain text; `Text(TextSpan("2 min", .muted), " ago")`
/// and `Text(["Deploy ", TextSpan("prod", .strong)])` are spans.
public struct Text<Action>: Element {
  /// This text, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The spans `spans`, in order (`spans`).
  public init(_ spans: TextSpan...) {
    self.init(spans)
  }

  /// The text `text`: plain text as `text`, spans as `spans`.
  public init(_ text: some SpansConvertible) {
    anyElement = AnyElement(kind: .text)
    let text = text.spans
    if let plain = text.plain {
      anyElement.set("text", plain)
    } else {
      anyElement.set("spans", text.runs)
    }
  }
}
