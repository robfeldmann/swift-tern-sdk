import TernSDK
import TernWire

extension KindCoverage {
  /// The work page's kinds: each written kind's sample, and the kinds not written yet.
  static var work: PageKinds {
    PageKinds(
      unwritten: [
        "agent", "block", "checklist", "message", "prefs", "questions", "stacktrace",
        "suggestions", "tool", "trace",
      ]
    ) {
    }
  }
}
