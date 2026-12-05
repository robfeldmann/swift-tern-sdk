import TernSDK
import TernWire

extension KindCoverage {
  /// The chrome page's kinds: each written kind's sample, and the kinds not written yet.
  static var chrome: PageKinds {
    PageKinds(unwritten: ["overlay", "seg", "status", "toast"]) {
    }
  }
}
