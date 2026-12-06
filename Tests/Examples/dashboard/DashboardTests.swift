import CustomDump
import ExampleSupport
import Foundation
import TernSDK
import TernWire
import Testing

@testable import dashboard

/// `json` read as a node tree, with each whole number an integer, as the recording's
/// JSON writes it (the page sends `1.0` for what TypeScript sends as `1`).
private func tree(_ json: String) throws -> Node {
  try whole(Node(json: JSONValue(parsing: Array(json.utf8))))
}

/// `node` with each whole `number` prop an `integer`, at any depth.
private func whole(_ node: Node) -> Node {
  var node = node
  node.props = node.props.mapValues(whole)
  node.children = node.children.map(whole)
  return node
}

private func whole(_ value: JSONValue) -> JSONValue {
  switch value {
  case .number(let number) where number == number.rounded() && abs(number) < 1e15:
    .integer(Int(number))
  case .array(let values): .array(values.map(whole))
  case .object(let fields): .object(fields.mapValues(whole))
  default: value
  }
}

private let pinned = [
  "TERN_EXAMPLE_NOW": "2026-08-29T12:00:00Z", "TERN_EXAMPLE_SEED": "1",
]

@MainActor private func opened() -> Dashboard {
  Dashboard(
    clock: ExampleClock(environment: pinned), random: ExampleRandom(environment: pinned))
}

/// `node` and its descendants, in order.
private func nodes(of node: Node) -> [Node] {
  [node] + node.children.flatMap(nodes(of:))
}

/// The page's two regions, with whole numbers.
@MainActor private func regions(_ dashboard: Dashboard) -> (main: Node, dock: Node) {
  let regions = dashboard.page().render().regions
  return (whole(regions.main!), whole(regions.dock!))
}

/// What the page sends when the node `id` of `dashboard`'s page gets `event`.
@MainActor private func send(
  _ event: Event, on id: String, to dashboard: Dashboard
) throws -> Action {
  try #require(
    dashboard.page().render().action(
      for: RoutedEvent(surface: nil, node: id, event: event)))
}

@MainActor private func click(_ id: String, _ dashboard: Dashboard) throws {
  let action = try send(
    .action(ActionEvent(surface: "s1", id: id, act: "click")), on: id, to: dashboard)
  dashboard.apply(action)
}

@MainActor private func press(_ name: String, shift: Bool = false, _ dashboard: Dashboard)
{
  dashboard.apply(Action(key: Key(name: name, modifiers: shift ? .shift : [])))
}

/// The dashboard against the TypeScript example's recording, with no Tern and no terminal.
@MainActor @Suite struct DashboardExampleTests {
  @Test func `the page as first rendered is the recording's first frame`() throws {
    let page = regions(opened())
    expectNoDifference(page.main, try tree(Recorded.openingMain))
    expectNoDifference(page.dock, try tree(Recorded.openingDock))
  }

  /// Each step of `dashboard.scenario`, and the page after it against the recording's
  /// document at that step: keys through `Action(key:)`, buttons through the handlers
  /// the page holds for them.
  @Test func `the page after each step of the scenario is the recording's`() throws {
    let dashboard = opened()
    func expect(_ step: String, _ main: String, _ dock: String) throws {
      let page = regions(dashboard)
      expectNoDifference(page.main, try tree(main), "\(step): main")
      expectNoDifference(page.dock, try tree(dock), "\(step): dock")
    }

    press("down", dashboard)
    try expect("afterDown", Recorded.afterDownMain, Recorded.afterDownDock)
    try click("main.services.detail.end", dashboard)
    try expect("approveAsked", Recorded.approveAskedMain, Recorded.approveAskedDock)
    press("enter", dashboard)
    try expect("approved", Recorded.approvedMain, Recorded.approvedDock)
    press("tab", dashboard)
    try expect("deploysTab", Recorded.deploysTabMain, Recorded.deploysTabDock)
    press("tab", dashboard)
    try expect("incidentsTab", Recorded.incidentsTabMain, Recorded.incidentsTabDock)
    try click("main.incidents.detail.end", dashboard)
    try expect("acknowledged", Recorded.acknowledgedMain, Recorded.acknowledgedDock)
    press("tab", shift: true, dashboard)
    try expect("deploysAgain", Recorded.deploysAgainMain, Recorded.deploysAgainDock)
    press("tab", shift: true, dashboard)
    try expect("servicesAgain", Recorded.servicesAgainMain, Recorded.servicesAgainDock)
    try click("main.services.detail.actions.danger", dashboard)
    try expect("rollbackAsked", Recorded.rollbackAskedMain, Recorded.rollbackAskedDock)
    #expect(dashboard.apply(Action(key: Key(name: "escape"))) == .carryOn)
    try expect(
      "rollbackCancelled", Recorded.rollbackCancelledMain, Recorded.rollbackCancelledDock)
    #expect(dashboard.apply(Action(key: Key(name: "escape"))) == .quit)
  }

  @Test func `the stacked page is what the TypeScript source builds for it`() throws {
    let regions = Page(main: opened().main(stacked: true)).render().regions
    expectNoDifference(whole(regions.main!), try tree(Recorded.stackedMain))
  }

  /// Two ticks with seed 1, against the numbers `bun` gives when it runs the example's
  /// `tick` under `clock.ts`, the same calls in the same order.
  @Test func `tick moves the numbers as the TypeScript tick does with seed 1`() {
    let dashboard = opened()
    let start = dashboard.updated
    func numbers() -> [String] {
      dashboard.services.map { "\($0.id) \($0.rps) \($0.p95) \($0.cpu) \($0.history)" }
    }
    func recorded(_ rows: [(String, Int, Int, Double, [Int])]) -> [String] {
      rows.map { "\($0.0) \($0.1) \($0.2) \($0.3) \($0.4)" }
    }
    dashboard.apply(.tick)
    expectNoDifference(numbers(), recorded(Recorded.tick1))
    dashboard.apply(.tick)
    expectNoDifference(numbers(), recorded(Recorded.tick2))
    #expect(dashboard.updated == start)
  }

  @Test func `a tab, a row and the row menu change the page`() throws {
    let dashboard = opened()
    let picked = try send(
      .select(ItemEvent(surface: "s1", id: "main.nav", item: .string("incidents"))),
      on: "main.nav", to: dashboard)
    dashboard.apply(picked)
    #expect(dashboard.view == .incidents)
    let row = try send(
      .select(
        ItemEvent(surface: "s1", id: "main.incidents.list.table", item: .string("inc-87"))
      ),
      on: "main.incidents.list.table", to: dashboard)
    dashboard.apply(row)
    #expect(dashboard.current == "inc-87")
    dashboard.apply(.pick("services"))
    let restart = try send(
      .action(
        ActionEvent(
          surface: "s1", id: "main.services.list.table", act: "restart", item: "billing")),
      on: "main.services.list.table", to: dashboard)
    dashboard.apply(restart)
    #expect(dashboard.note == "Restarting billing-worker\u{2026}")
    #expect(dashboard.service("billing")?.deployed == dashboard.clock.now)
  }

  @Test func `the selection stops at either end of the rows`() {
    let dashboard = opened()
    press("up", dashboard)
    #expect(dashboard.current == "api")
    for _ in 0..<9 {
      press("j", dashboard)
    }
    #expect(dashboard.current == "notify")
    press("down", dashboard)
    #expect(dashboard.current == "notify")
    press("k", dashboard)
    #expect(dashboard.current == "search")
  }

  @Test func `a key means what the example's handler gives it`() {
    func action(_ name: String, _ modifiers: Key.Modifiers = []) -> Action {
      Action(key: Key(name: name, modifiers: modifiers))
    }
    #expect(action("q") == .quit)
    #expect(action("c", .control) == .quit)
    #expect(action("escape") == .escape)
    #expect(action("enter") == .enter)
    #expect(action("up") == .move(-1))
    #expect(action("k") == .move(-1))
    #expect(action("down") == .move(1))
    #expect(action("j") == .move(1))
    #expect(action("tab") == .cycle(1))
    #expect(action("]") == .cycle(1))
    #expect(action("tab", .shift) == .cycle(-1))
    #expect(action("[") == .cycle(-1))
    #expect(action("r") == .refresh)
    #expect(action("a") == .shortcut("a"))
  }

  @Test func `a view cycles round both ways`() {
    let dashboard = opened()
    dashboard.apply(.cycle(-1))
    #expect(dashboard.view == .incidents)
    dashboard.apply(.cycle(1))
    #expect(dashboard.view == .services)
  }

  @Test func `refresh starts once and its end ticks and stops the refreshing`() {
    let dashboard = opened()
    #expect(dashboard.apply(.refresh) == .refreshStarted)
    #expect(dashboard.refreshing)
    #expect(dashboard.apply(.refresh) == .carryOn)
    let before = dashboard.services.map(\.rps)
    #expect(dashboard.apply(.finishRefresh) == .carryOn)
    #expect(!dashboard.refreshing)
    #expect(dashboard.services.map(\.rps) != before)
  }

  @Test
  func `the keys a row binds run its actions, and one it does not bind does nothing`()
    throws
  {
    let dashboard = opened()
    press("a", dashboard)
    #expect(dashboard.confirmation == nil)
    press("x", dashboard)
    #expect(dashboard.confirmation == Confirmation(kind: .rollback, service: "api"))
    press("enter", dashboard)
    #expect(dashboard.confirmation == nil)
    #expect(dashboard.service("api")?.version == "v2.14.2")
    #expect(dashboard.note == "api-gateway rolled back to v2.14.2.")
    press("down", dashboard)
    press("a", dashboard)
    #expect(dashboard.confirmation == Confirmation(kind: .approve, service: "auth"))
    press("escape", dashboard)
    #expect(dashboard.confirmation == nil)
    press("s", dashboard)
    #expect(dashboard.note == "Restarting auth\u{2026}")
    // A version with no patch to go back to stays where it is, as in TypeScript.
    dashboard.apply(.rollback("auth"))
    #expect(dashboard.service("auth")?.version == "v1.9.0")
    #expect(dashboard.apply(Action(key: Key(name: "q"))) == .quit)
  }

  @Test func `an incident resolves and the selection moves to the next one`() {
    let dashboard = opened()
    dashboard.apply(.pick("incidents"))
    dashboard.apply(.acknowledge("inc-88"))
    dashboard.apply(.resolve("inc-88"))
    #expect(dashboard.incidents.map(\.id) == ["inc-87"])
    #expect(dashboard.current == "inc-87")
    #expect(dashboard.note == "inc-88 resolved.")
  }

  @Test
  func
    `only a service waiting for approval asks for one, and approving ships its deploy`()
  {
    let dashboard = opened()
    dashboard.apply(.ask(.approve, "api"))
    #expect(dashboard.confirmation == nil)
    dashboard.apply(.approve("api"))
    #expect(dashboard.note == "")
    dashboard.apply(.approve("auth"))
    #expect(dashboard.service("auth")?.health == .healthy)
    #expect(dashboard.deploys.first { $0.id == "d-411" }?.status == .shipped)
    #expect(dashboard.deploys.first { $0.id == "d-411" }?.took == 300)
  }

  @Test func `the confirm strip's cancel button closes it and leaves the service alone`()
    throws
  {
    let dashboard = opened()
    dashboard.apply(.ask(.rollback, "api"))
    try click("dock.confirm.end.cancel", dashboard)
    #expect(dashboard.confirmation == nil)
    #expect(dashboard.service("api")?.version == "v2.14.3")
  }

  @Test func `the last incident resolved leaves no selection and an all clear head`()
    throws
  {
    let dashboard = opened()
    dashboard.apply(.pick("incidents"))
    dashboard.apply(.resolve("inc-87"))
    #expect(dashboard.current == "inc-88")
    dashboard.apply(.resolve("inc-88"))
    #expect(dashboard.incidents.isEmpty)
    #expect(dashboard.selected[.incidents] == "")
    let status = try #require(
      nodes(of: regions(dashboard).main).first { $0.id == "main.head.end.status" })
    #expect(status.props["text"] == .string("All clear"))
  }

  @Test func `a tick stamps the time the clock then reads`() async throws {
    let clock = ExampleClock(environment: pinned) { _ in }
    let dashboard = Dashboard(clock: clock, random: ExampleRandom(environment: pinned))
    let start = dashboard.updated
    try await clock.sleep(for: .milliseconds(600))
    dashboard.apply(.finishRefresh)
    #expect(dashboard.updated == start.addingTimeInterval(0.6))
  }

  @Test
  func `activating a row runs its primary action, and a row with none is only selected`()
    throws
  {
    let dashboard = opened()
    func activate(_ id: String) throws {
      let table = "main.services.list.table"
      let action = try send(
        .activate(ItemEvent(surface: "s1", id: table, item: .string(id))), on: table,
        to: dashboard)
      dashboard.apply(action)
    }
    try activate("billing")
    #expect(dashboard.current == "billing")
    #expect(dashboard.confirmation == nil)
    try activate("auth")
    #expect(dashboard.current == "auth")
    #expect(dashboard.confirmation == Confirmation(kind: .approve, service: "auth"))
    dashboard.apply(.escape)
    press("enter", dashboard)
    #expect(dashboard.confirmation == Confirmation(kind: .approve, service: "auth"))
  }

  @Test func `the numbers group by thousands and round as JavaScript does`() {
    #expect(grouped(1_840) == "1,840")
    #expect(grouped(95) == "95")
    #expect(grouped(1_234_567) == "1,234,567")
    #expect(jsRound(2.5) == 3)
    #expect(jsRound(-2.5) == -2)
  }
}
