import TernSDK
import TernWire

extension KindCoverage {
  /// The lists page's kinds: each written kind's sample, and the kinds not written yet.
  static var lists: PageKinds {
    PageKinds(
      unwritten: [
        "breadcrumb", "item", "list", "menu", "menubar", "nav", "pager", "picker",
      ]
    ) {
      Tabs([TabsItem("Logs", id: "logs")], selection: "logs")
    }
  }
}
