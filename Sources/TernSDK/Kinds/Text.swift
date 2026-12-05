import TernWire

/// Text in one or more styles (`text`): a plain string, or spans.
///
/// `Text("Saved")` is plain text; `Text(Span("2 min", .muted), " ago")` and
/// `Text(["Deploy ", Span("prod", .strong)])` are spans.
public struct Text<Action>: Element {
  /// This text, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The plain text `text` (`text`).
  public init(_ text: String) {
    anyElement = AnyElement(kind: .text)
    anyElement.set("text", text)
  }

  /// The spans `spans`, in order (`spans`).
  public init(_ spans: Span...) {
    self.init(Spans(spans))
  }

  /// The text `text`: plain text as `text`, spans as `spans`.
  public init(_ text: Spans) {
    anyElement = AnyElement(kind: .text)
    if let plain = text.plain {
      anyElement.set("text", plain)
    } else {
      anyElement.set("spans", text.spans)
    }
  }
}
