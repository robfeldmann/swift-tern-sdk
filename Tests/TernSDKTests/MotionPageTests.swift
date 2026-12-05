import TernCore
import TernSDK
import TernWire
import Testing

extension KindCoverage {
  /// The motion page's kinds: each written kind's sample, and the kinds not written yet.
  static var motion: PageKinds {
    PageKinds(unwritten: []) {
      Chart(bars: [ChartBar(1)])
      Effort(.high)
      Elapsed(age: 1_000)
      Meter(0.5)
      ProgressView(0.5)
      Rate(1, unit: "tok/s")
      Shimmer("Thinking…")
      Skeleton(.rows)
      Spinner("Fetching", style: .dots)
    }
  }
}

/// Both modules name a chart point; the SDK's is `ChartValue`, so naming it as a type in
/// a file that imports both stays unambiguous.
private let chartValues: [ChartValue] = []

/// The reference's motion page, rebuilt with the SDK's builders, against the recording of
/// the page as Tern's TypeScript SDK sent it.
@Suite(.timeLimit(.minutes(1)))
struct MotionPageTests {
  /// The label of the second spinner's recording: a run, then a muted one.
  static let syncing: [TextSpan] = ["Syncing ", TextSpan("3 repos", .muted)]

  /// The labels of the latency lines.
  static let days: [String] = [
    "Mon", "", "", "", "Wed", "", "", "", "", "Fri", "", "", "", "Sun",
  ]

  /// The recording, replayed.
  let page: RecordedPage

  init() throws {
    page = try RecordedPage("motion")
  }

  /// The quota meter of the `meter level` screen, `value` of the way full.
  static func quota(_ value: Double, label: String) -> Meter<SampleAction> {
    Meter(value).thresholds(Thresholds(warn: 0.8, bad: 0.95))
      .marks([MeterMark(at: 0.9, tone: .warning, title: "quota")])
      .label(label).total("512G").id("quota")
  }

  /// The week of bars of the `chart bars grow` screen, then `more` of them.
  static func week(_ more: [ChartBar] = []) -> Chart<SampleAction> {
    Chart(
      bars: [
        ChartBar(3, label: "Mon"), ChartBar(7, label: "Tue"), ChartBar(5, label: "Wed"),
        ChartBar(9, label: "Thu"), ChartBar(4, label: "Fri"), ChartBar(1, label: "Sat"),
        ChartBar(2, label: "Sun"),
      ] + more
    )
    .size(.sm).id("week")
  }

  @Test func `spinner looks`() {
    page.expect(screen: "spinner looks") {
      Spinner("braille", style: .braille).id("braille")
      Spinner("starburst", style: .starburst).id("starburst")
      Spinner("dots", style: .dots).id("dots")
      Spinner("orbit", style: .orbit).id("orbit")
      Spinner(Self.syncing, style: .dots).tone(.info).id("syncing")
      Spinner().tone(.success).id("bare")
      Spinner("Fetching", style: .braille).accessibilityLabel("Fetching hosts").id(
        "named")
    }
  }

  @Test func `spinner tones`() {
    page.expect(screen: "spinner tones") {
      for name in [
        "neutral", "accent", "info", "success", "warning", "error", "pending", "muted",
        "user",
      ] {
        Spinner(name, style: .dots).tone(Tone(rawValue: name)).id(name)
      }
    }
  }

  @Test func shimmer() {
    page.expect(screen: "shimmer") {
      Shimmer("Thinking…").mode(.classic).id("thinking")
      Shimmer("Building the preview…").mode(.kitt)
        .palette(ShimmerPalette(low: .muted, mid: .info, high: .accent)).id("deploy")
      Shimmer([TextSpan("Compacting ", .strong), TextSpan("history", .muted)])
        .id("compact")
      Shimmer("Applying patch…").palette(ShimmerPalette(high: "toolDiffAdded")).id(
        "patch")
    }
  }

  @Test func `skeleton variants`() {
    page.expect(screen: "skeleton variants") {
      for variant in [SkeletonVariant.shimmer, .pulse, .wire] {
        let name = variant.rawValue
        Skeleton(.text, variant: variant).lines(3).id("\(name)-text")
        Skeleton(.avatar, variant: variant).id("\(name)-avatar")
        Skeleton(.rows, variant: variant).rows(4).id("\(name)-rows")
        Skeleton(.card, variant: variant).tiles(3).id("\(name)-card")
        Skeleton(.block, variant: variant).frame(minHeight: .lines(5)).id("\(name)-block")
      }
    }
  }

  @Test func `skeleton options`() {
    page.expect(screen: "skeleton options") {
      Skeleton(.block, variant: .shimmer).tone(.accent)
        .frame(minHeight: .lines(5), maxWidth: .fraction(0.3)).id("accent-block")
      Skeleton(.text).lines(1).id("one-line")
      Skeleton(.text, variant: .pulse).lines(6).tone(.muted).id("many-lines")
      Skeleton(.card, variant: .pulse).tiles(8).accessibilityLabel("Loading stats")
        .id("tiles")
      Skeleton(.rows, variant: .wire).rows(6).tone(.info).id("rows-tone")
      Skeleton().id("bare")
    }
  }

  @Test func elapsed() {
    page.expect(screen: "elapsed", state: 0) {
      Elapsed(age: 12_345).id("build")
      Elapsed(stopped: 18_400).id("tests")
      Elapsed(age: -30_000).format(.clock).id("retry")
      Elapsed(age: 3_725_000).format(.clock).id("long")
      Elapsed(age: 3_725_000).format(.short).id("short")
      Elapsed().id("idle")
    }
    page.expect(screen: "elapsed", state: 1) {
      Elapsed(stopped: 13_800).id("build")
      Elapsed(stopped: 18_400).id("tests")
      Elapsed(age: -30_000).format(.clock).id("retry")
      Elapsed(age: 3_725_000).format(.clock).id("long")
      Elapsed(age: 3_725_000).format(.short).id("short")
      Elapsed().id("idle")
    }
  }

  @Test func rate() {
    page.expect(screen: "rate", state: 0) {
      Rate(42.26, unit: "tok/s").id("dl")
      Rate(1_234, unit: "req/s").id("rps")
      Rate().id("idle")
    }
    page.expect(screen: "rate", state: 1) {
      Rate(88.5, unit: "tok/s").id("dl")
      Rate(1_234, unit: "req/s").id("rps")
      Rate(7.5).id("idle")
    }
  }

  @Test func progress() {
    page.expect(screen: "progress") {
      ProgressView(0.4, label: [TextSpan("40% ", .strong), TextSpan("12 MB", .muted)])
        .id("upload")
      ProgressView(0.85, label: "85%").tone(.success).id("sync")
      ProgressView(nil, label: "Preparing…").id("prep")
      ProgressView(0.6, label: "neutral").tone(.neutral).id("neutral")
      ProgressView(0.3, label: "30%").tone(.warning).id("warn")
      ProgressView(0.9, label: "90%").tone(.error).id("bad")
      ProgressView(0.5).tone(.info).id("quiet")
      ProgressView(0).id("empty")
    }
  }

  @Test func `progress moving`() {
    page.expect(screen: "progress moving", state: 0) {
      ProgressView(0, label: "Uploading…").id("upload")
    }
    page.expect(screen: "progress moving", state: 1) {
      ProgressView(0.7, label: "Uploading…").id("upload")
    }
    page.expect(screen: "progress moving", state: 2) {
      ProgressView(1, label: "Done").id("upload")
    }
  }

  @Test func `meter bar`() {
    page.expect(screen: "meter bar") {
      Meter(0.84).thresholds(Thresholds(warn: 0.8, bad: 0.95))
        .marks([
          MeterMark(at: 0.9, tone: .warning, title: "quota"),
          MeterMark(at: 0.5, title: "trims here", icon: "bolt"),
        ])
        .label("84%").total("512G").id("quota")
      Meter(0.5).style(.bar).size(.sm).label("sm").id("size-sm")
      Meter(0.5).style(.bar).size(.md).label("md").id("size-md")
      Meter(0.5).style(.bar).size(.lg).label("lg").id("size-lg")
      Meter(0.6).thresholds(Thresholds(warn: 0.5)).tone(.success).label("60%").id("toned")
      Meter(
        parts: [
          MeterPart(0.42, token: .info, label: "used"),
          MeterPart(0.08, token: .muted, label: "cache", hatch: true),
          MeterPart(0.1, token: "track", label: "free"),
          MeterPart(0.5, label: "overflow"),
        ]
      )
      .help("Disk: used and cached").label("50%").id("parts")
      Meter().label("waiting").id("unknown")
    }
  }

  @Test func `meter level`() {
    page.expect(screen: "meter level", state: 0) {
      Self.quota(0.84, label: "84%")
    }
    page.expect(screen: "meter level", state: 1) {
      Self.quota(0.97, label: "97%")
    }
  }

  @Test func `meter ring`() {
    page.expect(screen: "meter ring") {
      Meter(0.5).style(.ring).size(.sm).id("ring-sm")
      Meter(parts: [
        MeterPart(0.42, token: .info, label: "used"),
        MeterPart(0.08, token: .muted, label: "cache", hatch: true),
      ])
      .style(.ring).size(.md).label("50%").id("ring-md")
      Meter(0.75).style(.ring).size(.lg).thresholds(Thresholds(warn: 0.7, bad: 0.9))
        .marks([MeterMark(at: 0.5, tone: .muted), MeterMark(at: 0.9, tone: .error)])
        .label("75%").id("ring-lg")
    }
  }

  @Test func `meter blocks`() {
    page.expect(screen: "meter blocks") {
      Meter(0.6).style(.blocks).size(.sm).label("60%").id("blocks-sm")
      Meter(0.6).style(.blocks).size(.md).label("60%").id("blocks-md")
      Meter(0.6).style(.blocks).size(.lg).label("60%").id("blocks-lg")
      Meter(0.6).style(.blocks).steps(5).total("5 steps").id("steps")
      Meter(parts: [
        MeterPart(0.3, token: .success),
        MeterPart(0.2, token: .warning, hatch: true),
      ])
      .style(.blocks).size(.md).label("50%").id("blocks-parts")
    }
  }

  @Test func `chart heatmap`() {
    page.expect(screen: "chart heatmap") {
      Chart(
        heatmap: [
          [0, 0.25, 0.5, 0.75, 1, nil],
          [0.1, 0, 0.3, 0.6, 0.9, 0.2],
          [0.5, 0.5, 0, 0.25, 0.8, 0.4],
          [1, 0.75, 0.5, 0.25, 0, 0],
          [0.2, 0.4, 0.6, 0.8, 0.5, 0.1],
        ]
      )
      .token(.success).rows(["Mon", "", "Wed", "", "Fri"])
      .cols([
        ChartCol(at: 0, label: "Sep"), ChartCol(at: 2, label: "Oct"),
        ChartCol(at: 4, label: "Nov"),
      ])
      .tips([
        ["0 runs", "1 run", "2 runs", "3 runs", "4 runs", nil],
        ["1 run", "0 runs", "2 runs", "5 runs", "9 runs", "2 runs"],
        ["3 runs", "3 runs", "0 runs", "2 runs", "8 runs", "4 runs"],
        ["10 runs", "6 runs", "4 runs", "2 runs", "0 runs", "0 runs"],
        ["2 runs", "4 runs", "6 runs", "8 runs", "5 runs", "1 run"],
      ])
      .summary("412 builds").id("runs")
      Chart(heatmap: [[0.2, 0.6, 1], [0, 0.4, nil], [1, 0.8, 0.3]]).size(.sm).id("small")
      Chart(heatmap: [[0.9, 0.5, 0.1], [0.3, 0.7, 0], [0.6, 0.2, 1]]).size(.lg)
        .token(.info).id("large")
    }
  }

  @Test func `chart bars`() {
    page.expect(screen: "chart bars") {
      Self.week()
      Chart(
        bars: [
          ChartBar(6, label: "Mon", title: "6 runs"),
          ChartBar(8, label: "Tue", tone: .success), ChartBar(0, label: "Wed"),
          ChartBar(12, label: "Thu", tone: .error), ChartBar(-2, label: "Fri"),
        ]
      )
      .size(.md).domain(min: 0, max: 10)
      .marks([ChartMark(8, tone: .warning, title: "target")])
      .summary("jobs per day").id("lat")
      Chart(bars: [ChartBar(2), ChartBar(5), ChartBar(8)]).size(.lg).token(.info)
        .id("wide")
    }
  }

  @Test func `chart bars grow`() {
    page.expect(screen: "chart bars grow", state: 0) {
      Self.week()
    }
    page.expect(screen: "chart bars grow", state: 1) {
      Self.week([ChartBar(6, label: "Mon 2")])
    }
  }

  @Test func `chart spark`() {
    page.expect(screen: "chart spark") {
      Chart(
        spark: [4, 2, 3, 6, 5, 8, 7, 9, 6, 4, 7, 10, 8, 6, 9].map { ChartBar($0) }
      )
      .token(.success).summary("queue wait, last 15 min").id("trend")
      Chart(
        spark: [
          ChartBar(2, label: "a"), ChartBar(-1, label: "b"),
          ChartBar(12, label: "c", tone: .error),
        ]
      )
      .size(.lg).domain(min: 0, max: 10)
      .marks([ChartMark(6, tone: .warning, title: "limit")]).id("floor")
    }
  }

  @Test func `chart line`() {
    page.expect(screen: "chart line") {
      Chart(line: [182, 170, 165, nil, 190, 175, 160, 150, 158, 166, 172, 180, 169, 182])
        .size(.md).unit("ms").last(true).labels(Self.days)
        .summary("response time, last 7 days").id("latency")
      Chart(
        line: [
          ChartValue(58, label: "00h", title: "Midnight"), ChartValue(61, label: "06h"),
          ChartValue(66, label: "12h", title: "Noon peak"), ChartValue(nil, label: "18h"),
        ]
      )
      .size(.sm).token("pending").unit("req/s").last([TextSpan("now", .strong)]).id("req")
      Chart(line: [40, 55, nil, 70, 78, 79]).size(.lg).domain(min: 0, max: 100).unit("%")
        .last(false).labels(["Jan", "Feb", "Mar", "Apr", "May", "Jun"])
        .marks([ChartMark(75, tone: .success, title: "goal")]).id("goal")
    }
  }

  @Test func `chart line moving`() {
    page.expect(screen: "chart line moving", state: 0) {
      Chart(line: [182, 170, 165, nil, 190, 175, 160, 150, 158, 166, 172, 180, 169, 182])
        .unit("ms").labels(Self.days).id("latency")
    }
    page.expect(screen: "chart line moving", state: 1) {
      Chart(line: [176, 171, 168, 172, 185, 180, 166, 158, 160, 171, 175, 184, 177, 190])
        .unit("ms").labels(Self.days).id("latency")
    }
  }

  @Test func `chart series`() {
    page.expect(screen: "chart series") {
      Chart(
        lines: [
          ChartSeries("p50", values: [12, 14, 13, 15, 12, 11, 13]),
          ChartSeries(
            "p95", token: "pending",
            values: [
              45, 48, nil, 52, 44, 40, ChartValue(61, title: "deploy spike"),
            ]),
          ChartSeries("p99", token: .warning, values: [80, 85, 90, 88, 79, 75, 82]),
        ]
      )
      .size(.lg).unit("ms").labels(["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"])
      .id("pctl")
      Chart(
        areas: [
          ChartSeries("read", token: .info, values: [12, 30, 22, 18]),
          ChartSeries("write", token: .success, values: [4, 9, 14, 6]),
        ]
      )
      .size(.sm).unit("MB/s").labels(["06h", "12h", "18h", "24h"]).id("io")
    }
  }

  @Test func `chart area`() {
    page.expect(screen: "chart area") {
      Chart(area: [18, 19, 20.5, 21, 22.4, 23.6, 24.8]).domain(min: 0, max: 30).unit("GB")
        .labels(["Mon", "", "Wed", "", "Fri", "", "Sun"])
        .marks([ChartMark(20, tone: .warning, title: "quota")]).summary("disk used")
        .id("disk")
    }
  }

  @Test func `chart donut`() {
    page.expect(screen: "chart donut") {
      Chart(
        donut: [
          ChartSegment(552, label: "api"),
          ChartSegment(288, label: "web", token: .info),
          ChartSegment(216, label: "worker", token: "pending", title: "workers: 216 req"),
          ChartSegment(144, label: "cron", token: .warning),
        ]
      )
      .caption("requests").unit("req").id("reqs")
      Chart(
        donut: [
          ChartSegment(40, label: "apps"), ChartSegment(24, label: "cache"),
          ChartSegment(0, label: "empty"),
        ]
      )
      .size(.sm).unit("GB").total([TextSpan("64 GB", .strong)])
      .caption([TextSpan("used", .muted)]).id("disk")
      Chart(donut: [ChartSegment(882, label: "tokens", token: .success)]).size(.lg)
        .caption("tokens").id("tokens")
    }
  }

  @Test func effort() {
    page.expect(screen: "effort") {
      Effort().id("none")
      Effort(.off).id("off")
      Effort(.minimal).id("minimal")
      Effort(.low).id("low")
      Effort(.medium).id("medium")
      Effort(.high).accessibilityLabel("Reasoning effort").id("high")
      Effort(.xhigh).id("xhigh")
      Effort(.max).id("max")
      Effort(.auto).id("auto")
    }
  }

  @Test func `effort change`() {
    page.expect(screen: "effort change", state: 0) {
      Effort(.low).id("level")
    }
    page.expect(screen: "effort change", state: 1) {
      Effort(.max).id("level")
    }
    page.expect(screen: "effort change", state: 2) {
      Effort(.off).id("level")
    }
  }

  /// The props of `element` as a page renders it.
  private func props(of element: some Element<SampleAction>) throws -> [String: JSONValue]
  {
    let page = Page(main: element)
    let node = try #require(try ReconciledDocument(page.render().regions).regions.main)
    return node.props
  }

  @Test func `an empty chart compiles in every line and area form`() throws {
    let line: Chart<SampleAction> = Chart(line: [])
    let area: Chart<SampleAction> = Chart(area: [])
    let lines: Chart<SampleAction> = Chart(lines: [])
    let areas: Chart<SampleAction> = Chart(areas: [])
    for chart in [line, area, lines, areas] {
      #expect(try props(of: chart)["series"] == .array([]))
    }
  }

  @Test func `a line or an area takes literals, values, numbers and gaps alike`() throws {
    let doubles: [Double] = [1, 2]
    let gaps: [Double?] = [1, nil, 2.5]
    let values: [ChartValue] = [ChartValue(3, label: "a")]
    let lines: [Chart<SampleAction>] = [
      Chart(line: []), Chart(line: [1, nil, 2.5]), Chart(line: [1, 2]),
      Chart(line: values), Chart(line: doubles), Chart(line: gaps),
    ]
    let areas: [Chart<SampleAction>] = [
      Chart(area: []), Chart(area: [1, nil, 2.5]), Chart(area: [1, 2]),
      Chart(area: values), Chart(area: doubles), Chart(area: gaps),
    ]
    let series: [JSONValue] = [
      .array([]), .array([.number(1), .null, .number(2.5)]),
      .array([.number(1), .number(2)]),
      .array([.object(["value": .number(3), "label": .string("a")])]),
      .array([.number(1), .number(2)]), .array([.number(1), .null, .number(2.5)]),
    ]
    for charts in [lines, areas] {
      for (chart, expected) in zip(charts, series) {
        #expect(try props(of: chart)["series"] == expected)
      }
    }
  }

  @Test func `a meter of parts keeps its value for the thresholds`() throws {
    let meter: Meter<SampleAction> = Meter(
      parts: [MeterPart(0.5), MeterPart(0.3)], value: 0.8)
    let props = try props(of: meter)
    #expect(props["value"] == .number(0.8))
    #expect(props["parts"] != nil)
  }

  @Test func `a bare progress is indeterminate and a bare series has no label`() throws {
    let bar: ProgressView<SampleAction> = ProgressView()
    #expect(try props(of: bar)["value"] == nil)
    let chart: Chart<SampleAction> = Chart(lines: [ChartSeries(values: [1])])
    #expect(
      try props(of: chart)["series"]
        == .array([.object(["values": .array([.number(1)])])]))
  }
}
