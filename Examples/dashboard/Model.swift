import ExampleSupport
import Foundation
import TernSDK

/// How a service is doing.
enum Health: Equatable {
  case awaiting, degraded, failed, healthy

  /// The words for it.
  var label: String {
    switch self {
    case .healthy: "Healthy"
    case .degraded: "Degraded"
    case .awaiting: "Awaiting approval"
    case .failed: "Failed"
    }
  }

  /// Its tone.
  var tone: Tone {
    switch self {
    case .healthy: .success
    case .degraded: .warning
    case .awaiting: .pending
    case .failed: .error
    }
  }
}

/// Where a deploy is.
enum DeployStatus: Equatable {
  case awaiting, failed, rolledBack, shipped

  /// The words for it.
  var label: String {
    switch self {
    case .awaiting: "Awaiting approval"
    case .shipped: "Shipped"
    case .failed: "Failed"
    case .rolledBack: "Rolled back"
    }
  }

  /// Its tone.
  var tone: Tone {
    switch self {
    case .awaiting: .pending
    case .shipped: .success
    case .failed: .error
    case .rolledBack: .muted
    }
  }
}

/// How bad an incident is.
enum Severity: Equatable {
  case sev1, sev2, sev3

  /// The words for it.
  var label: String {
    switch self {
    case .sev1: "SEV1"
    case .sev2: "SEV2"
    case .sev3: "SEV3"
    }
  }

  /// Its tone.
  var tone: Tone {
    switch self {
    case .sev1: .error
    case .sev2: .warning
    case .sev3: .info
    }
  }
}

// The cases are in the tabs' order, which `allCases` gives and the views cycle by, so they
// are not sorted.
// swiftlint:disable sorted_enum_cases
/// A view of the dashboard, which is a tab.
enum ViewID: String, CaseIterable, Equatable {
  case services, deploys, incidents
}
// swiftlint:enable sorted_enum_cases

/// A service and its live numbers.
struct Service: Equatable {
  let id: String
  let name: String
  let region: String
  let owner: String
  var version: String
  var health: Health
  var rps: Int
  var p95: Int
  var cpu: Double
  /// The last sixteen values of `rps`, oldest first.
  var history: [Int]
  var deployed: Date
}

/// A rollout of a version of a service.
struct Deploy: Equatable {
  let id: String
  let service: String
  let version: String
  let change: String
  let author: String
  let at: Date
  /// How long the rollout took, in seconds; 0 while it hasn't run.
  var took: Int
  var status: DeployStatus
}

/// An open incident.
struct Incident: Equatable {
  let id: String
  let title: String
  let service: String
  let severity: Severity
  let opened: Date
  var acknowledged: Bool
}

/// The two things a confirm strip asks about.
enum ConfirmKind: Equatable {
  case approve, rollback
}

/// The action waiting for confirmation, on a service.
struct Confirmation: Equatable {
  let kind: ConfirmKind
  let service: String
}

/// What the page can ask for: every handler of the page, and the meaning of each key.
enum Action: Equatable {
  /// A service's incident was acknowledged (an incident's id).
  case acknowledge(String)
  /// A row was activated: its primary action, else just selected.
  case activate(String)
  /// A service waiting for approval was approved (a service's id).
  case approve(String)
  /// Asks first, before an approval or a rollback of a service.
  case ask(ConfirmKind, String)
  /// The confirm strip's cancel.
  case cancel
  /// The confirm strip's go.
  case confirm
  /// Enter: confirms a confirm strip, else activates the selected row.
  case enter
  /// Escape: backs out of a confirm strip, else quits.
  case escape
  /// The 600 ms after `refresh` passed.
  case finishRefresh
  /// The selection moves down (1) or up (-1) the rows.
  case move(Int)
  /// The next view, after the last the first.
  case nextView
  /// A tab was picked (a view's name).
  case pick(String)
  /// The view before, before the first the last.
  case previousView
  /// `q` and Control-C.
  case quit
  /// Refresh was asked for.
  case refresh
  /// An incident was resolved (an incident's id).
  case resolve(String)
  /// A service was restarted (a service's id).
  case restart(String)
  /// A service was rolled back to the release before (a service's id).
  case rollback(String)
  /// A row was selected.
  case select(String)
  /// The key named `name` runs the selected row's action bound to it.
  case shortcut(String)
  /// One second of live numbers passed.
  case tick

  /// What a key means: Control-C and `q` quit; Escape backs out of a confirm or quits;
  /// Enter confirms or runs the selected row's primary action; up and `k`, down and `j`
  /// move; Tab and `]` go to the next view, Shift-Tab and `[` to the one before; `r`
  /// refreshes; any other key runs the selected row's action it is bound to, if any.
  init(key: Key) {
    let name = key.name
    if key.modifiers.contains(.control) && name == "c" {
      self = .quit
    } else {
      switch name {
      case "escape": self = .escape
      case "q": self = .quit
      case "enter": self = .enter
      case "up", "k": self = .move(-1)
      case "down", "j": self = .move(1)
      case "tab": self = key.modifiers.contains(.shift) ? .previousView : .nextView
      case "]": self = .nextView
      case "[": self = .previousView
      case "r": self = .refresh
      default: self = .shortcut(name)
      }
    }
  }
}

/// What the program does after an action.
enum Outcome: Equatable {
  /// Render and go on.
  case carryOn
  /// Leave the dashboard.
  case quit
  /// The refresh started: render, wait 600 ms, then apply `finishRefresh` and render.
  case refreshStarted
}

/// A number as JavaScript's `Math.round` makes an integer of it: halves go up.
func jsRound(_ value: Double) -> Int {
  Int((value + 0.5).rounded(.down))
}

/// A number with a comma between each three digits, as `toLocaleString('en-US')`.
func grouped(_ value: Int) -> String {
  let digits = String(abs(value))
  var out = ""
  for (index, digit) in digits.enumerated() {
    if index > 0 && (digits.count - index).isMultiple(of: 3) {
      out.append(",")
    }
    out.append(digit)
  }
  return value < 0 ? "-" + out : out
}

/// A short history of a value wandering around `base`.
private func history(_ base: Double) -> [Int] {
  (0..<16).map { index in
    jsRound(base * (0.8 + 0.4 * abs(sin(Double(index) * 0.7 + base))))
  }
}

/// The dashboard's data and what the page shows besides it.
@MainActor final class Dashboard {
  /// The clock `ago` and the deploy times read.
  let clock: ExampleClock
  /// Where `tick`'s numbers come from.
  var random: ExampleRandom

  /// The services, in the order the table lists them.
  var services: [Service]
  /// The deploys, newest first.
  var deploys: [Deploy]
  /// The open incidents; a resolved one leaves the list.
  var incidents: [Incident]

  /// The active view.
  var view = ViewID.services
  /// The selected row of each view.
  var selected: [ViewID: String] = [
    .services: "api", .deploys: "d-412", .incidents: "inc-88",
  ]
  /// Whether a refresh is running.
  var refreshing = false
  /// The approval or rollback the confirm strip asks about, if one is open.
  var confirmation: Confirmation?
  /// The last thing that was done, shown on the right of the legend.
  var note = ""
  var updated: Date

  /// The selected row of the active view, kept on a row that exists.
  var current: String {
    let ids = ids(of: view)
    let id = selected[view] ?? ""
    return ids.contains(id) ? id : (ids.first ?? "")
  }

  /// The dashboard as it opens, at the clock's `now`.
  init(clock: ExampleClock, random: ExampleRandom) {
    self.clock = clock
    self.random = random
    let now = clock.now
    updated = now
    func minutes(_ count: Double) -> Date {
      now.addingTimeInterval(-count * 60)
    }
    services = [
      Service(
        id: "api", name: "api-gateway", region: "us-east-1", owner: "Platform",
        version: "v2.14.3", health: .healthy, rps: 1_840, p95: 112, cpu: 0.46,
        history: history(1_800), deployed: minutes(42)),
      Service(
        id: "auth", name: "auth", region: "us-east-1", owner: "Identity",
        version: "v1.9.0", health: .awaiting, rps: 620, p95: 88, cpu: 0.31,
        history: history(600), deployed: minutes(5)),
      Service(
        id: "billing", name: "billing-worker", region: "eu-west-1", owner: "Payments",
        version: "v3.2.1", health: .degraded, rps: 210, p95: 940, cpu: 0.88,
        history: history(220), deployed: minutes(180)),
      Service(
        id: "search", name: "search-indexer", region: "eu-west-1", owner: "Discovery",
        version: "v0.31.7", health: .healthy, rps: 95, p95: 240, cpu: 0.22,
        history: history(90), deployed: minutes(1_440)),
      Service(
        id: "notify", name: "notifications", region: "ap-south-1", owner: "Growth",
        version: "v5.0.0", health: .awaiting, rps: 340, p95: 76, cpu: 0.18,
        history: history(330), deployed: minutes(2)),
    ]
    deploys = [
      Deploy(
        id: "d-412", service: "notify", version: "v5.0.0",
        change: "Batch push sends per region", author: "ken", at: minutes(2), took: 0,
        status: .awaiting),
      Deploy(
        id: "d-411", service: "auth", version: "v1.9.0",
        change: "Rotate session signing keys", author: "mara", at: minutes(5), took: 0,
        status: .awaiting),
      Deploy(
        id: "d-410", service: "api", version: "v2.14.3",
        change: "Raise the idle timeout to 75 s", author: "jo", at: minutes(42),
        took: 252, status: .shipped),
      Deploy(
        id: "d-409", service: "billing", version: "v3.2.1",
        change: "Retry invoice writes on conflict", author: "priya", at: minutes(180),
        took: 400, status: .shipped),
      Deploy(
        id: "d-408", service: "billing", version: "v3.2.0",
        change: "Move ledger writes to the queue", author: "priya", at: minutes(300),
        took: 95, status: .failed),
      Deploy(
        id: "d-407", service: "search", version: "v0.31.7",
        change: "Reindex on schema change", author: "sam", at: minutes(1_440),
        took: 610, status: .shipped),
    ]
    incidents = [
      Incident(
        id: "inc-88", title: "p95 above 900 ms on invoice writes", service: "billing",
        severity: .sev2, opened: minutes(38), acknowledged: false),
      Incident(
        id: "inc-87", title: "Push delivery lag in ap-south-1", service: "notify",
        severity: .sev3, opened: minutes(95), acknowledged: true),
    ]
  }

  /// The service `id` names.
  func service(_ id: String) -> Service? {
    services.first { $0.id == id }
  }

  /// `42m ago`, `3h ago`.
  func ago(_ at: Date) -> String {
    let minutes = max(0, jsRound(clock.now.timeIntervalSince(at) / 60))
    if minutes < 1 {
      return "just now"
    }
    if minutes < 60 {
      return "\(minutes)m ago"
    }
    return "\(jsRound(Double(minutes) / 60))h ago"
  }

  /// The ids of the rows of `view`.
  func ids(of view: ViewID) -> [String] {
    switch view {
    case .services: services.map(\.id)
    case .deploys: deploys.map(\.id)
    case .incidents: incidents.map(\.id)
    }
  }

  /// Applies `action` to the state; the caller renders afterwards, and acts on what is
  /// returned.
  @discardableResult
  func apply(_ action: Action) -> Outcome {
    switch action {
    case .pick(let id): pick(id)
    case .nextView: step(1)
    case .previousView: step(-1)
    case .select(let id): select(id)
    case .move(let by): move(by)
    case .activate(let id): return activate(id)
    case .shortcut(let name): return shortcut(name)
    case .ask(let kind, let id): ask(kind, id)
    case .confirm: return confirm()
    case .cancel: confirmation = nil
    case .approve(let id): approve(id)
    case .restart(let id): restart(id)
    case .rollback(let id): rollback(id)
    case .acknowledge(let id): acknowledge(id)
    case .resolve(let id): resolve(id)
    case .refresh: return refresh()
    case .finishRefresh:
      tick()
      refreshing = false
    case .tick: tick()
    case .enter:
      return confirmation == nil ? activate(current) : confirm()
    case .escape:
      guard confirmation != nil else {
        return .quit
      }
      confirmation = nil
    case .quit: return .quit
    }
    return .carryOn
  }

  private func pick(_ id: String) {
    guard let picked = ViewID(rawValue: id) else {
      return
    }
    view = picked
    confirmation = nil
  }

  /// The view `by` places on, round the tabs; `by` is 1 or -1.
  private func step(_ by: Int) {
    let all = ViewID.allCases
    let at = all.firstIndex(of: view) ?? 0
    pick(all[(at + by + all.count) % all.count].rawValue)
  }

  private func select(_ id: String) {
    selected[view] = id
    confirmation = nil
  }

  private func move(_ by: Int) {
    let ids = ids(of: view)
    guard let at = ids.firstIndex(of: current) else {
      return
    }
    select(ids[min(ids.count - 1, max(0, at + by))])
  }

  /// Enter or a double-click: the row's primary action, else just selects it.
  private func activate(_ id: String) -> Outcome {
    let primary = detail(of: id)?.primary
    selected[view] = id
    if let primary {
      return apply(primary.action)
    }
    select(id)
    return .carryOn
  }

  /// Runs the selected row's action bound to `name`, if there is one.
  private func shortcut(_ name: String) -> Outcome {
    guard let detail = detail(of: current) else {
      return .carryOn
    }
    let actions = ([detail.primary] + detail.more.map { Optional($0) } + [detail.danger])
      .compactMap { $0 }
    guard let action = actions.first(where: { $0.key == name }) else {
      return .carryOn
    }
    return apply(action.action)
  }

  private func ask(_ kind: ConfirmKind, _ id: String) {
    guard let service = service(id), kind == .rollback || service.health == .awaiting
    else {
      return
    }
    confirmation = Confirmation(kind: kind, service: id)
  }

  private func confirm() -> Outcome {
    let pending = confirmation
    confirmation = nil
    switch pending?.kind {
    case .rollback: rollback(pending?.service ?? "")
    case .approve: approve(pending?.service ?? "")
    case nil: break
    }
    return .carryOn
  }

  private func approve(_ id: String) {
    guard let at = services.firstIndex(where: { $0.id == id }),
      services[at].health == .awaiting
    else {
      return
    }
    let now = clock.now
    services[at].health = .healthy
    services[at].deployed = now
    for index in deploys.indices
    where deploys[index].service == id && deploys[index].status == .awaiting {
      deploys[index].status = .shipped
      deploys[index].took = jsRound(now.timeIntervalSince(deploys[index].at))
    }
    note = "\(services[at].name) \(services[at].version) approved and rolling out."
  }

  private func restart(_ id: String) {
    guard let at = services.firstIndex(where: { $0.id == id }) else {
      return
    }
    services[at].deployed = clock.now
    note = "Restarting \(services[at].name)…"
  }

  private func rollback(_ id: String) {
    guard let at = services.firstIndex(where: { $0.id == id }) else {
      return
    }
    let version = services[at].version
    if let live = deploys.firstIndex(where: { $0.service == id && $0.version == version })
    {
      deploys[live].status = .rolledBack
    }
    let parts = version.dropFirst().split(
      separator: ".", omittingEmptySubsequences: false
    )
    .map { Int($0) ?? 0 }
    let patch = parts.count > 2 ? parts[2] : 1
    services[at].version = "v\(parts[0]).\(parts[1]).\(max(0, patch - 1))"
    services[at].health = .healthy
    services[at].deployed = clock.now
    note = "\(services[at].name) rolled back to \(services[at].version)."
  }

  private func acknowledge(_ id: String) {
    guard let at = incidents.firstIndex(where: { $0.id == id }) else {
      return
    }
    incidents[at].acknowledged = true
    note = "\(id) acknowledged."
  }

  private func resolve(_ id: String) {
    guard let at = incidents.firstIndex(where: { $0.id == id }) else {
      return
    }
    incidents.remove(at: at)
    selected[.incidents] =
      incidents.isEmpty ? "" : incidents[min(at, incidents.count - 1)].id
    note = "\(id) resolved."
  }

  /// One tick of live numbers: traffic and latency wander, the trend scrolls.
  func tick() {
    for index in services.indices {
      let rps = Double(services[index].rps) * (0.94 + random.unit() * 0.12)
      services[index].rps = max(1, jsRound(rps))
      let p95 = Double(services[index].p95) * (0.95 + random.unit() * 0.1)
      services[index].p95 = max(20, jsRound(p95))
      let cpu = services[index].cpu + (random.unit() - 0.5) * 0.06
      services[index].cpu = min(0.99, max(0.05, cpu))
      services[index].history.append(services[index].rps)
      services[index].history.removeFirst()
    }
    updated = clock.now
  }

  private func refresh() -> Outcome {
    guard !refreshing else {
      return .carryOn
    }
    refreshing = true
    return .refreshStarted
  }
}
