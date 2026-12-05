import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// The kinds of one page of the reference the SDK writes: a sample node of each kind it has
/// a type for, and the kinds it has none for yet.
struct PageKinds {
  /// A node of each kind written, made by its type.
  var samples: [AnyElement<SampleAction>]
  /// The kinds with no type yet.
  var unwritten: Set<Kind>

  /// The kinds of the samples' roots.
  var written: Set<Kind> {
    Set(
      samples.compactMap { sample in
        Page(main: sample).render().regions.main?.kind
      })
  }

  /// The page whose kinds `unwritten` have no type yet, the others each a node of
  /// `samples`.
  init(
    unwritten: Set<Kind>,
    @ElementBuilder<SampleAction> samples: () -> [AnyElement<SampleAction>]
  ) {
    self.samples = samples()
    self.unwritten = unwritten
  }
}

/// Each page of the reference's kinds, as its `<Page>PageTests.swift` lists them.
enum KindCoverage {}

/// Each kind of the reference has a type, or is named among its page's unwritten kinds; a
/// page agent who writes a kind moves it from `unwritten` to a sample in its page's file.
@Suite(.timeLimit(.minutes(1)))
struct BuilderCoverageTests {
  /// The reference's kinds by page, as `spec/elements/` groups them.
  static let reference: [String: Set<Kind>] = [
    "chrome": ["overlay", "seg", "status", "toast"],
    "data": [
      "attachment", "avatar", "avatars", "badge", "carousel", "icon", "image", "json",
      "kbd",
      "kv", "media", "stats", "table", "tree",
    ],
    "el": ["el"],
    "input": [
      "button", "buttons", "calendar", "date", "editor", "field", "input", "otp",
      "select",
      "slider", "switch",
    ],
    "layout": [
      "card", "col", "empty", "row", "rule", "scroll", "section", "spacer", "split",
    ],
    "lists": [
      "breadcrumb", "item", "list", "menu", "menubar", "nav", "pager", "picker", "tabs",
    ],
    "motion": [
      "chart", "effort", "elapsed", "meter", "progress", "rate", "shimmer", "skeleton",
      "spinner",
    ],
    "text": ["ansi", "code", "diff", "math", "md", "rows", "text"],
    "work": [
      "agent", "block", "checklist", "message", "prefs", "questions", "stacktrace",
      "suggestions", "tool", "trace",
    ],
  ]

  /// Each page's kinds as its file lists them.
  static var pages: [String: PageKinds] {
    [
      "chrome": KindCoverage.chrome, "data": KindCoverage.data, "el": KindCoverage.el,
      "input": KindCoverage.input, "layout": KindCoverage.layout,
      "lists": KindCoverage.lists, "motion": KindCoverage.motion,
      "text": KindCoverage.text,
      "work": KindCoverage.work,
    ]
  }

  /// Expects each kind of `page` to have a type in `kinds` or be named in its `unwritten`,
  /// and nothing else to be named or written there.
  static func expectCovered(_ page: String, _ kinds: PageKinds) {
    let reference = Self.reference[page] ?? []
    let written = kinds.written

    expectNoDifference(written.subtracting(reference).map(\.rawValue), [])
    expectNoDifference(written.intersection(kinds.unwritten).map(\.rawValue), [])
    expectNoDifference(
      kinds.unwritten.subtracting(reference).map(\.rawValue).sorted(), [])
    expectNoDifference(
      reference.subtracting(written).subtracting(kinds.unwritten).map(\.rawValue)
        .sorted(), [])
  }

  @Test func `the pages hold the reference's kinds, each once`() {
    let kinds = Self.reference.values.flatMap(\.self)

    #expect(kinds.count == Set(kinds).count)
    expectNoDifference(Set(kinds), Set(Kind.reference))
  }

  @Test(arguments: reference.keys.sorted())
  func `each kind of the page has a type, or is named unwritten`(page: String) throws {
    Self.expectCovered(page, try #require(Self.pages[page]))
  }

  @Test func `a kind of another page, or no kind, named unwritten fails the page`() {
    var stray = KindCoverage.layout
    stray.unwritten.formUnion(["sectoin", "tabs"])

    withKnownIssue {
      Self.expectCovered("layout", stray)
    } matching: { issue in
      String(describing: issue).contains("sectoin")
        && String(describing: issue).contains("tabs")
    }
  }
}
