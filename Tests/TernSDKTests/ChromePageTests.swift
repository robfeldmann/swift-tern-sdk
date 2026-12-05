import TernCore
import TernSDK
import TernWire
import Testing

extension KindCoverage {
  /// The chrome page's kinds: each written kind's sample, and the kinds not written yet.
  static var chrome: PageKinds {
    PageKinds(unwritten: []) {
      Status { Seg("main") }.transparent()
      Seg("main", icon: "branch", priority: 3)
      Toast("Saved").ttl(2_000)
      Overlay("Inspector", side: .right, size: .fraction(0.4)) {}
    }
  }
}

@Suite(.timeLimit(.minutes(1)))
struct ChromePageTests {
  let page: RecordedPage
  init() throws { page = try RecordedPage("chrome") }

  private func closeButton() -> Button<SampleAction> {
    Button("", icon: "x").controlSize(.sm).variant(.quiet).help("Close")
      .gestures(click: "close").prop("text", nil)
  }

  @Test func `a status strip with segments of both groups`() {
    page.expect(screen: "status") {
      Text("Deployments: api-gateway, billing, search").id("body")
    }
    page.expect(dock: "status") {
      Status {
        Seg("main", icon: "branch", priority: 3).id("branch")
        Seg([TextSpan("src/server.lua", "path")], priority: 5)
          .frame(minWidth: .characters(12)).id("path")
        Seg("ready", priority: 2).tone(.success).frame(minWidth: .fraction(0.3))
          .id("ready")
        Seg("2", icon: "warn", side: .right, priority: 4).tone(.error)
          .gestures(click: "show-errors").id("errors")
        Seg("menu", side: .right, priority: 0)
          .gestures(doubleClick: "open", menu: ["copy", "open"]).id("menu")
        Seg("12:00", side: .right, priority: 1).id("clock")
      }
      .id("bar")
    }
  }

  @Test func `a transparent status with an accessible name`() {
    page.expect(screen: "status transparent") {
      Text("The strip shows the view behind it.").id("body")
    }
    page.expect(dock: "status transparent") {
      Status {
        Seg("main", icon: "branch", priority: 3).id("branch")
        Seg("2", icon: "warn", side: .right, priority: 4).tone(.error).id("errors")
      }
      .transparent().accessibilityLabel("Build status").id("bar")
    }
  }

  @Test func `a seg of each tone, and one outside a status`() {
    page.expect(screen: "seg tones") {
      Seg("outside a status", icon: "info").tone(.muted).id("solo")
    }
    page.expect(dock: "seg tones") {
      Status {
        Seg("neutral").tone(.neutral).id("neutral")
        Seg("accent").tone(.accent).id("accent")
        Seg("info", icon: "info").tone(.info).id("info")
        Seg("success").tone(.success).id("success")
        Seg("warning", icon: "warn").tone(.warning).id("warning")
        Seg("error", icon: "warn").tone(.error).id("error")
        Seg("pending", icon: "clock").tone(.pending).id("pending")
        Seg("muted").tone(.muted).id("muted")
        Seg("user").tone(.user).id("user")
      }
      .id("tones")
    }
  }

  @Test func `a toast changing its text, detail, tone and ttl`() {
    page.expect(screen: "toast", state: 0) {
      Toast("Saved").tone(.success).ttl(2_000).id("notice")
    }
    page.expect(screen: "toast", state: 1) {
      Toast("Sync stalled", sub: "disk full: /Users/dev/acme").tone(.error).id("notice")
    }
    page.expect(screen: "toast", state: 2) {
      Toast("Build passed").tone(.info).ttl(1_500).id("notice")
    }
    page.expect(screen: "toast", state: 3) {
      Toast("Link copied").tone(.accent).id("notice")
    }
    page.expect(screen: "toast", state: 4) {
      Toast("Sync queued", sub: "acme-api").tone(.warning).id("notice")
    }
  }

  @Test func `a modal centered overlay with an end and a foot`() {
    page.expect(screen: "overlay center") { Text("Notes: 3 selected").id("body") }
    page.expect(layer: "overlay center") {
      Overlay(
        TextSpan("Remove 3 notes?", .strong), icon: "trash", meta: "in acme-api",
        anchor: .center, size: .sm
      ) {
        Text(TextSpan("This can't be undone.", .muted)).id("warn")
      } end: {
        closeButton()
      } foot: {
        Row(spacing: .sm) {
          Button("Cancel").variant(.quiet).keyboardShortcut(["esc"])
            .gestures(click: "cancel").id("cancel")
          Button("Delete").variant(.danger).keyboardShortcut(["enter"])
            .gestures(click: "delete").id("delete")
        }
        .justify(.end)
      }
      .modal().accessibilityLabel("Delete notes").id("confirm")
    }
  }

  @Test func `an overlay of each size`() {
    for state in 0..<4 {
      page.expect(screen: "overlay size", state: state) {
        Text("The overlay size changes in turn.").id("body")
      }
    }
    let sizes: [(OverlaySize, String, String)] = [
      (.sm, "Small", "320 px wide"), (.md, "Medium", "480 px wide"),
      (.lg, "Large", "600 px wide"), (.full, "Full", "a panel covering the layer"),
    ]
    for (state, (size, head, body)) in sizes.enumerated() {
      page.expect(layer: "overlay size", state: state) {
        Overlay(head, size: size) { Text(body).id("body") }.id("sized")
      }
    }
  }

  @Test func `an overlay at the top, the bottom and beside a node`() {
    for state in 0..<5 {
      page.expect(screen: "overlay anchor", state: state) {
        Text("Anchors place the card in turn.").id("body")
        Button("Target").variant(.quiet).id("target")
      }
    }
    page.expect(layer: "overlay anchor", state: 0) {
      Overlay("Top", anchor: .top, size: .sm) { Text("24 px from the top").id("body") }
        .id("top")
    }
    page.expect(layer: "overlay anchor", state: 1) {
      Overlay("Bottom", anchor: .bottom) { Text("12 px from the bottom").id("body") }
        .id("bottom")
    }
    page.expect(layer: "overlay anchor", state: 2) {
      Overlay(
        anchor: .node("main.overlay-anchor.target", side: .above), size: .sm
      ) { Text("above the target").id("body") }
      .id("above")
    }
    page.expect(layer: "overlay anchor", state: 3) {
      Overlay(
        "Below", anchor: .node("main.overlay-anchor.target", side: .below)
      ) { Text("below the target").id("body") }
      .id("below")
    }
  }

  // The completion list (`list` and `item`, the lists page's kinds) is not written here:
  // the overlay's own props are compared with the recording's, and the list left out.
  @Test func `an overlay at a caret`() throws {
    let recorded = try #require(
      page.states(of: "overlay anchor").last?.regions.layer?.children.first)
    let rendered = Page(
      layer: Col<SampleAction> { Overlay(anchor: .caret("dock.draft")) {}.id("complete") }
    )
    let sdk = try #require(
      ReconciledDocument(rendered.render().regions).regions.layer?.children.first)
    #expect(recorded.id == sdk.id)
    #expect(recorded.props["anchor"] == sdk.props["anchor"])
  }

  @Test func `a modal sheet on the right`() {
    for state in 0..<5 {
      page.expect(screen: "overlay sheet", state: state) {
        Text("Deployments: api-gateway, billing, search").id("body")
      }
    }
    page.expect(layer: "overlay sheet", state: 0) {
      Overlay("Inspector", side: .right, size: .lg) {
        Text("service: api-gateway").id("service")
        Text("replicas: 3").id("replicas")
      } end: {
        closeButton()
      } foot: {
        Row(spacing: .sm) {
          Button("Cancel").variant(.quiet).keyboardShortcut(["esc"])
            .gestures(click: "close").id("cancel")
          Button("Apply").variant(.primary).keyboardShortcut(["enter"])
            .gestures(click: "apply").id("apply")
        }
        .justify(.end)
      }
      .modal().accessibilityLabel("Service inspector").id("inspect")
    }
  }

  @Test func `a left sheet, a drawer, and two inset docks`() {
    page.expect(layer: "overlay sheet", state: 1) {
      Overlay(
        "Services", icon: "list", side: .left, variant: .edge, size: .sm
      ) {
        Text([TextSpan("api-gateway", .strong), TextSpan("  4", .num)]).id("api")
        Text("billing  2").id("billing")
      } end: {
        closeButton()
      }
      .modal(false).id("services")
    }
    page.expect(layer: "overlay sheet", state: 2) {
      Overlay(
        "Logs", icon: "terminal", meta: "api-gateway", side: .bottom,
        size: .fraction(0.55)
      ) {
        Text([TextSpan("GET /health ", .muted), TextSpan("200", .success)]).id("l1")
        Text([TextSpan("GET /search ", .muted), TextSpan("503", .error)]).id("l2")
      } end: {
        closeButton()
      }
      .modal(false).id("logs")
    }
    page.expect(layer: "overlay sheet", state: 3) {
      Overlay("Inset sheet", side: .right, variant: .inset, size: .fraction(0.4)) {
        Text("floats 8 px off the edges").id("body")
      } foot: {
        Row(spacing: .sm) {
          Button("Apply").variant(.primary).gestures(click: "apply").id("apply")
        }
        .justify(.end)
      }
      .id("inspect-inset")
    }
    page.expect(layer: "overlay sheet", state: 4) {
      Overlay(
        "Restart acme-api?", icon: "repeat", side: .bottom, variant: .inset
      ) {
        Text("Running requests end.").id("body")
      } foot: {
        Row(spacing: .sm) {
          Button("Cancel").variant(.quiet).keyboardShortcut(["esc"])
            .gestures(click: "cancel").id("cancel")
          Button("Restart").variant(.danger).keyboardShortcut(["enter"])
            .gestures(click: "restart").id("restart")
        }
        .justify(.end)
      }
      .modal().id("restart")
    }
  }

  @Test
  func `a seg with no text and no icon holds children, and a priority may be a fraction`()
    throws
  {
    let rendered = Page(
      dock: Status<SampleAction> {
        Seg { Text("m") }.id("bare")
        Seg("a", priority: 2).id("whole")
        Seg("b", priority: 2.5).id("half")
      }
    )
    let strip = try #require(
      ReconciledDocument(rendered.render().regions).regions.dock)
    #expect(strip.children[0].props["priority"] == nil)
    #expect(strip.children[0].children.count == 1)
    #expect(strip.children[1].props["priority"] == .number(2))
    #expect(strip.children[2].props["priority"] == .number(2.5))
  }

  @Test func `a toast sends its action and label`() throws {
    let toast = Toast<SampleAction>("Deleted").ttl(3_000)
      .onAction("undo", label: "Undo it", action: "undone")
      .id("notice")
    let rendering = Page(main: toast).render()
    let node = try #require(try ReconciledDocument(rendering.regions).regions.main)
    #expect(node.props["action"] == .string("undo"))
    #expect(node.props["label"] == .string("Undo it"))
    #expect(node.props["text"] == .string("Deleted"))
    #expect(node.props["ttl"] == .integer(3_000))
    func press(_ act: String) -> RoutedEvent {
      RoutedEvent(
        surface: nil, node: node.id,
        event: .action(ActionEvent(surface: "s1", id: node.id, act: act)))
    }
    #expect(rendering.action(for: press("undo")) == "undone")
    #expect(rendering.action(for: press("redo")) == nil)
  }

  @Test func `a toast's closure form sets its button and hands the press's value on`()
    throws
  {
    let rendering = Page(
      main: Toast<SampleAction>("Deleted").onAction("undo=3", label: "Undo") { event in
        guard case .string(let value)? = event.value else {
          return "none"
        }
        return SampleAction(stringLiteral: "undone-" + value)
      }
    ).render()
    let bare = Page(main: Toast<SampleAction>("D").onAction("undo") { _ in "x" }).render()
    let node = try #require(try ReconciledDocument(rendering.regions).regions.main)
    let bareNode = try #require(try ReconciledDocument(bare.regions).regions.main)
    #expect(node.props["action"] == .string("undo=3"))
    #expect(node.props["label"] == .string("Undo"))
    #expect(bareNode.props["action"] == .string("undo"))
    #expect(bareNode.props["label"] == nil)
    let press = RoutedEvent(
      surface: nil, node: node.id,
      event: .action(ActionEvent(surface: "s1", id: node.id, act: "undo", value: "3")))
    #expect(rendering.action(for: press) == "undone-3")
  }
}
