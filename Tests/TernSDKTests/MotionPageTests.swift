import TernSDK
import TernWire

extension KindCoverage {
  /// The motion page's kinds: each written kind's sample, and the kinds not written yet.
  static var motion: PageKinds {
    PageKinds(
      unwritten: [
        "chart", "effort", "elapsed", "meter", "progress", "rate", "shimmer", "skeleton",
        "spinner",
      ]
    ) {
    }
  }
}
