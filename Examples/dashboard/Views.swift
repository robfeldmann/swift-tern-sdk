import ExampleSupport
import Foundation
import TernSDK

/// A button the detail card shows, with the key that runs it.
struct RowAction {
  let label: String
  let key: String
  let icon: IconName
  let action: Action
}

/// The detail card of the selected row.
struct Detail {
  let head: String
  let meta: String
  let items: [KVItem]
  /// The one primary action, drawn in the card head.
  let primary: RowAction?
  /// Default buttons in the card's action row.
  let more: [RowAction]
  /// A destructive trigger: it opens a confirm strip, never acts.
  let danger: RowAction?
}

/// A run of text that goes out as `{t, s: ""}`, as the TypeScript example's runs with no
/// style do, and not as the bare string the SDK writes for a run with no token.
private func run(_ text: String, _ style: [SpanToken]) -> TextSpan {
  TextSpan(text, SpanToken(rawValue: style.map(\.rawValue).joined(separator: " ")))
}

/// A run drawn with the tokens `style`.
private func run(_ text: String, _ style: SpanToken...) -> TextSpan {
  run(text, style)
}

/// A run in the tone's color.
private func run(_ text: String, tone: Tone) -> TextSpan {
  TextSpan(text, SpanToken(rawValue: tone.rawValue))
}

/// `4m 12s`, `—` for a rollout that hasn't run.
private func took(_ seconds: Int) -> String {
  if seconds == 0 {
    return "—"
  }
  let minutes = seconds / 60
  if minutes == 0 {
    return "\(seconds)s"
  }
  let rest = seconds % 60
  return "\(minutes)m \(rest < 10 ? "0" : "")\(rest)s"
}

extension Dashboard {
  private func restartAction(_ service: Service) -> RowAction {
    RowAction(label: "Restart", key: "s", icon: "repeat", action: .restart(service.id))
  }

  private func rollbackAction(_ service: Service) -> RowAction {
    RowAction(
      label: "Roll back \(service.name)", key: "x", icon: "undo",
      action: .ask(.rollback, service.id))
  }

  private func approveAction(_ service: Service) -> RowAction {
    RowAction(
      label: "Approve \(service.version)", key: "a", icon: "check",
      action: .ask(.approve, service.id))
  }

  /// The detail of the row `id` of the active view, or nil when there is no such row.
  func detail(of id: String) -> Detail? {
    switch view {
    case .services: serviceDetail(id)
    case .deploys: deployDetail(id)
    case .incidents: incidentDetail(id)
    }
  }

  private func serviceDetail(_ id: String) -> Detail? {
    guard let service = service(id) else {
      return nil
    }
    let health = service.health
    return Detail(
      head: service.name, meta: service.region,
      items: [
        KVItem("Health", [run(health.label, tone: health.tone)]),
        KVItem("Version", [run(service.version, .code)]),
        KVItem("Deployed", ago(service.deployed)),
        KVItem("Owner", service.owner),
        KVItem(
          "Throughput", [run(grouped(service.rps), .mono), run(" req/s", .muted)]),
        KVItem(
          "p95",
          [run("\(service.p95) ms", service.p95 > 500 ? [.mono, .warning] : [.mono])]),
        KVItem("CPU", [run("\(jsRound(service.cpu * 100))%", .mono)]),
      ],
      primary: health == .awaiting ? approveAction(service) : nil,
      more: [restartAction(service)], danger: rollbackAction(service))
  }

  private func deployDetail(_ id: String) -> Detail? {
    guard let deploy = deploys.first(where: { $0.id == id }),
      let service = service(deploy.service)
    else {
      return nil
    }
    let status = deploy.status
    let live = status == .shipped && service.version == deploy.version
    return Detail(
      head: deploy.id, meta: "\(service.name) \(deploy.version)",
      items: [
        KVItem("Change", deploy.change),
        KVItem("Status", [run(status.label, tone: status.tone)]),
        KVItem("Version", [run(deploy.version, .code)]),
        KVItem("Author", deploy.author),
        KVItem("Started", ago(deploy.at)),
        KVItem("Took", [run(took(deploy.took), .mono)]),
      ],
      primary: status == .awaiting ? approveAction(service) : nil, more: [],
      danger: live ? rollbackAction(service) : nil)
  }

  private func incidentDetail(_ id: String) -> Detail? {
    guard let incident = incidents.first(where: { $0.id == id }),
      let service = service(incident.service)
    else {
      return nil
    }
    let severity = incident.severity
    let status: Spans =
      incident.acknowledged ? "Acknowledged" : [run("Open", tone: .pending)]
    let primary =
      incident.acknowledged
      ? RowAction(label: "Resolve", key: "a", icon: "check", action: .resolve(id))
      : RowAction(label: "Acknowledge", key: "a", icon: "bell", action: .acknowledge(id))
    return Detail(
      head: incident.id, meta: service.name,
      items: [
        KVItem("Incident", incident.title),
        KVItem("Severity", [run(severity.label, tone: severity.tone)]),
        KVItem("Status", status),
        KVItem("Opened", ago(incident.opened)),
        KVItem("Owner", service.owner),
        KVItem("Service p95", [run("\(service.p95) ms", .mono)]),
      ],
      primary: primary, more: [restartAction(service)], danger: rollbackAction(service))
  }

  // MARK: Tables

  private var columns: [TableColumn] {
    switch view {
    case .services:
      [
        TableColumn("name", head: "Service", priority: 9, grow: 1),
        TableColumn("health", head: "Health", priority: 6),
        TableColumn("version", head: "Version", priority: 4, monospaced: true),
        TableColumn("rps", head: "Req/s", alignment: .end, priority: 8, monospaced: true),
        TableColumn("p95", head: "p95", alignment: .end, priority: 7, monospaced: true),
        TableColumn("trend", head: "Trend", priority: 2),
        TableColumn("cpu", head: "CPU", priority: 3),
      ]
    case .deploys:
      [
        TableColumn("change", head: "Change", priority: 9, grow: 1),
        TableColumn("service", head: "Service", priority: 7),
        TableColumn("version", head: "Version", priority: 4, monospaced: true),
        TableColumn("status", head: "Status", priority: 8),
        TableColumn("took", head: "Took", alignment: .end, priority: 5, monospaced: true),
        TableColumn(
          "at", head: "Started", alignment: .end, priority: 6, monospaced: true),
      ]
    case .incidents:
      [
        TableColumn("title", head: "Incident", priority: 9, grow: 1),
        TableColumn("service", head: "Service", priority: 7),
        TableColumn("severity", head: "Severity", priority: 8),
        TableColumn("status", head: "Status", priority: 5),
        TableColumn(
          "opened", head: "Opened", alignment: .end, priority: 6, monospaced: true),
      ]
    }
  }

  private var rows: [TableRow] {
    switch view {
    case .services:
      services.map { service in
        let health = service.health
        return TableRow(
          service.id,
          cells: [
            "name": .text(service.name, dot: health.tone),
            "health": .badge(health.label, tone: health.tone),
            "version": TableCell(service.version),
            "rps": TableCell(grouped(service.rps)),
            "p95": [run("\(service.p95) ms", service.p95 > 500 ? [.warning] : [])],
            "trend": .spark(service.history.map(Double.init), tone: health.tone),
            "cpu": .meter(service.cpu, thresholds: Thresholds(warn: 0.7, bad: 0.9)),
          ],
          menu: ["restart", "rollback"])
      }
    case .deploys:
      deploys.map { deploy in
        let status = deploy.status
        return TableRow(
          deploy.id,
          cells: [
            "change": .text(deploy.change, dot: status.tone),
            "service": TableCell(service(deploy.service)?.name ?? deploy.service),
            "version": TableCell(deploy.version),
            "status": .badge(status.label, tone: status.tone),
            "took": [run(took(deploy.took), deploy.took == 0 ? [.muted] : [])],
            "at": [run(ago(deploy.at), .muted)],
          ])
      }
    case .incidents:
      incidents.map { incident in
        let severity = incident.severity
        let status: TableCell =
          incident.acknowledged ? [run("Acknowledged", .muted)] : "Open"
        return TableRow(
          incident.id,
          cells: [
            "title": .text(incident.title, dot: severity.tone),
            "service": TableCell(service(incident.service)?.name ?? incident.service),
            "severity": .badge(severity.label, tone: severity.tone),
            "status": status,
            "opened": [run(ago(incident.opened), .muted)],
          ])
      }
    }
  }

  private var empty: String {
    switch view {
    case .services: "No services yet."
    case .deploys: "No deploys yet."
    case .incidents: "No open incidents. Every service is serving traffic."
    }
  }

  private var label: String {
    switch view {
    case .services: "Services"
    case .deploys: "Deploys"
    case .incidents: "Incidents"
    }
  }

  private func count(of view: ViewID) -> Int {
    ids(of: view).count
  }

  // MARK: The page

  /// The head row: title and meta on the left, status and Refresh on the right.
  private func head() -> Row<Action> {
    let open = incidents.count
    let regions = Set(services.map(\.region)).count
    return Row(alignment: .center) {
      Text(
        TextSpan("Production services", .title),
        TextSpan(
          "   \(services.count) services · \(regions) regions · updated \(ago(updated))",
          .muted)
      )
      .id("title")
      Row(alignment: .center, spacing: .sm) {
        if open > 0 {
          Badge(open == 1 ? "1 open incident" : "\(open) open incidents")
            .tone(.error).id("status")
        } else {
          Badge("All clear").tone(.success).id("status")
        }
        Button("Refresh", icon: "redo", action: .refresh)
          .keyboardShortcut(["r"]).busy(refreshing).id("refresh")
      }
      .id("end")
    }
    .justify(.between).id("head")
  }

  /// At most four tiles, flat on the page.
  private func stats() -> Stats<Action> {
    let awaiting = services.filter { $0.health == .awaiting }
    let unhealthy = services.filter { $0.health == .degraded || $0.health == .failed }
    let rps = services.reduce(0) { $0 + $1.rps }
    let worst = services.dropFirst().reduce(services[0]) { $1.p95 > $0.p95 ? $1 : $0 }
    let unhealthyNames = unhealthy.map(\.name).joined(separator: ", ")
    let awaitingNames = awaiting.map(\.name).joined(separator: ", ")
    return Stats([
      StatsItem("Requests / s", value: grouped(rps), sub: "all regions"),
      StatsItem(
        "Worst p95", value: "\(worst.p95) ms", sub: worst.name,
        tone: worst.p95 > 500 ? .warning : .neutral),
      StatsItem(
        "Unhealthy", value: String(unhealthy.count),
        sub: unhealthyNames.isEmpty ? "none" : unhealthyNames,
        tone: unhealthy.isEmpty ? .success : .error),
      StatsItem(
        "Awaiting approval", value: String(awaiting.count),
        sub: awaitingNames.isEmpty ? "none" : awaitingNames,
        tone: awaiting.isEmpty ? .neutral : .pending),
    ])
    .id("stats")
  }

  /// The underline tabs that switch views, each with a muted count.
  private func nav() -> Tabs<Action> {
    let labels = ["Services", "Deploys", "Incidents"]
    return Tabs(
      zip(ViewID.allCases, labels).map { id, label in
        TabsItem(
          [TextSpan(label), TextSpan(" \(count(of: id))", .muted)], id: id.rawValue)
      },
      selection: view.rawValue
    )
    .onSelect { Action.pick($0) }
    .id("nav")
  }

  /// The detail card of the selected row: its primary action in the head.
  private func detailCard(_ detail: Detail) -> Card<Action> {
    Card(detail.head, meta: detail.meta) {
      KV(detail.items).id("kv")
      if !detail.more.isEmpty || detail.danger != nil {
        Row(alignment: .center, spacing: .sm) {
          for action in detail.more {
            Button(action.label, icon: action.icon, action: action.action)
              .keyboardShortcut([action.key]).id(action.key)
          }
          if let danger = detail.danger {
            Button(danger.label, icon: danger.icon, action: danger.action)
              .variant(.danger).keyboardShortcut([danger.key]).id("danger")
          }
        }
        .id("actions")
      }
    } end: {
      if let primary = detail.primary {
        Button(primary.label, icon: primary.icon, action: primary.action)
          .variant(.primary).controlSize(.sm).keyboardShortcut([primary.key])
      }
    }
    .frame(minWidth: .characters(44), maxWidth: .characters(56))
    .id("detail")
  }

  /// The active view: a full-width table beside the detail card. Plain text prints a `row`
  /// on one line, so the fallback stacks them instead.
  private func body(stacked: Bool) -> AnyElement<Action> {
    let id = current
    var table = Table(columns: columns, rows: rows)
      .selectable().selected(id).empty(empty)
      .onSelect { Action.select($0) }
      .onActivate { Action.activate($0) }
    if view == .services {
      table =
        table
        .onAction("restart") { Action.restart($0.item ?? "") }
        .onAction("rollback") { Action.ask(.rollback, $0.item ?? "") }
    }
    let list = Col { table.id("table") }.grow(1).basis(.fraction(0)).id("list")
    let card = detail(of: id).map(detailCard)
    if stacked {
      return Col(spacing: .md) {
        list
        if let card { card }
      }
      .id(view.rawValue).anyElement
    }
    return Row(alignment: .stretch, spacing: .lg) {
      list
      if let card { card }
    }
    .id(view.rawValue).anyElement
  }

  /// The page's `main`, rebuilt from the data on every change.
  func main(stacked: Bool) -> Col<Action> {
    Col(spacing: .md) {
      head()
      stats()
      nav()
      body(stacked: stacked)
    }
  }

  /// The confirm strip for the pending approval or rollback.
  private func confirmStrip() -> Card<Action>? {
    guard let pending = confirmation, let service = service(pending.service) else {
      return nil
    }
    let rollback = pending.kind == .rollback
    return Card(
      rollback
        ? "Roll \(service.name) back to the previous release?"
        : "Ship \(service.name) \(service.version) to production?"
    ) {
      Text(
        TextSpan(
          rollback
            ? "Live traffic moves at once."
            : "The rollout starts at once and cannot be paused.", .muted)
      )
      .id("q")
    } end: {
      Row(spacing: .sm) {
        Button("Cancel", action: .cancel).variant(.quiet).keyboardShortcut(["esc"])
          .id("cancel")
        Button(rollback ? "Roll back" : "Approve", action: .confirm)
          .variant(rollback ? .danger : .primary).keyboardShortcut(["enter"]).id("go")
      }
    }
    .tone(rollback ? .error : .accent).id("confirm")
  }

  /// The key legend, with the last note on the right.
  private func legend() -> Row<Action> {
    var keys = [("↑↓", "move"), ("tab", "switch view")]
    if let primary = detail(of: current)?.primary {
      keys.append(("enter", primary.label.lowercased()))
    }
    keys += [("r", "refresh"), ("q", "quit")]
    var spans: [TextSpan] = []
    for (index, entry) in keys.enumerated() {
      let last = index == keys.count - 1
      spans.append(TextSpan(entry.0, .key))
      spans.append(TextSpan(last ? " \(entry.1)" : " \(entry.1)   ", .muted))
    }
    return Row(alignment: .center) {
      Text(spans).id("keys")
      if !note.isEmpty {
        Text(TextSpan(note, .muted)).id("note")
      }
    }
    .justify(.between).id("legend")
  }

  /// The whole surface: the page in `main`, the strip and legend in `dock`.
  func page() -> Page<Action> {
    Page(
      main: main(stacked: false),
      dock: Col(spacing: .sm) {
        if let strip = confirmStrip() { strip }
        legend()
      })
  }
}
