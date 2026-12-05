import TernSDK
import TernWire

extension KindCoverage {
  /// The input page's kinds: each written kind's sample, and the kinds not written yet.
  static var input: PageKinds {
    PageKinds(
      unwritten: [
        "buttons", "calendar", "date", "editor", "field", "input", "otp", "select",
        "slider",
        "switch",
      ]
    ) {
      Button("Deploy")
    }
  }
}
