import TernSDK
import TernWire

extension KindCoverage {
  /// The text page's kinds: each written kind's sample, and the kinds not written yet.
  static var text: PageKinds {
    PageKinds(unwritten: ["ansi", "code", "diff", "math", "md", "rows"]) {
      Text("Saved")
    }
  }
}
