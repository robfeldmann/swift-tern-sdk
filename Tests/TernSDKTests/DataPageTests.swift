import TernSDK
import TernWire

extension KindCoverage {
  /// The data page's kinds: each written kind's sample, and the kinds not written yet.
  static var data: PageKinds {
    PageKinds(
      unwritten: [
        "attachment", "avatar", "avatars", "badge", "carousel", "icon", "image", "json",
        "kbd", "kv", "media", "stats", "table", "tree",
      ]
    ) {
    }
  }
}
