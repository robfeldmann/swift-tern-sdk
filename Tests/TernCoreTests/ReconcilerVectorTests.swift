import TernCore
import TernWire
import Testing

/// The reconciler held to the vectors of Stencil's SDKs: the 144 pairs, through the
/// TypeScript SDK and through the Rust SDK, and the hand-built cases, through each.
///
/// Of a pair, the two views are given with their ids removed; the documents must hold
/// the pair's ids, and the operations from one to the other must be the pair's, byte
/// for byte.
///
/// Of the cases, a group is held to the port `docs/guides/oracles.md` names for it:
///
/// - In both files: `duplicate-keys`, `empty-views`, `explicit-ids`, `keyed-children`,
///   `keys`, `props`, `region-changes`, `text-edits`, `text-kinds` and `tree-edits`; and
///   `duplicate-key-message`, of which a refusal is compared as a refusal, never its
///   message, as of every refused view.
/// - In the Rust file alone: `key-duplicate-one-number`, its case of two integers past
///   2^53 alone, since the other two have a float key; `key-number-form-integer`, but
///   for `key-u64-max`; `props-js-names`, where the TypeScript SDK loses a prop named
///   as a property of a JavaScript object; and `props-number-form`, where it reads
///   every number as a double, but for `props-u64-max-neighbours`. The two left out
///   hold 2^64 - 1, which a Swift program cannot give: the wire's integer is an `Int`,
///   so the number reads as a `Double`.
///
/// No group holds the rest: `key-number-form-float`, as a Swift program's key is a
/// string or an integer; `loader-malformed-nodes`, `loader-refusal-order` and
/// `loader-region-shapes`, which read a view from JSON, which this reconciler, given the
/// wire's typed nodes, never does; and `text-kind-doc`, as this reconciler's text kinds
/// are the reference's, which do not hold `doc`, where both SDKs count it.
struct ReconcilerVectorTests {
  /// The groups held in both files.
  private static let groupsOfBoth: Set<String> = [
    "duplicate-key-message", "duplicate-keys", "empty-views", "explicit-ids",
    "keyed-children", "keys", "props", "region-changes", "text-edits", "text-kinds",
    "tree-edits",
  ]

  /// The groups held in the Rust file alone, each with the cases of it not held.
  private static let groupsOfRust: [String: Set<String>] = [
    "key-duplicate-one-number": [
      "key-float-integral-and-int-duplicate", "key-negative-zero-and-zero-duplicate",
    ],
    "key-number-form-integer": ["key-u64-max"],
    "props-js-names": [],
    "props-number-form": ["props-u64-max-neighbours"],
  ]

  /// The groups no test holds.
  private static let groupsOfNone: Set<String> = [
    "key-number-form-float", "loader-malformed-nodes", "loader-refusal-order",
    "loader-region-shapes", "text-kind-doc",
  ]

  /// The lines held of each group of a cases file, by group, as the lines present.
  private static let heldOfRust: [String: Int] = [
    "duplicate-key-message": 44, "duplicate-keys": 27, "empty-views": 10,
    "explicit-ids": 9, "key-duplicate-one-number": 1, "key-number-form-integer": 5,
    "keyed-children": 61, "keys": 30, "props": 40, "props-js-names": 39,
    "props-number-form": 12, "region-changes": 15, "text-edits": 68, "text-kinds": 30,
    "tree-edits": 13,
  ]

  /// A view as an SDK built it, its three regions always present.
  private static func regions(_ json: JSONValue) throws -> JSONValue {
    [
      "dock": try ReconcilerVectors.field("dock", of: json),
      "layer": try ReconcilerVectors.field("layer", of: json),
      "main": try ReconcilerVectors.field("main", of: json),
    ]
  }

  /// Holds the reconciler to one pair of `file`: the ids derived for both views, and the
  /// operations between them.
  private static func holdPair(_ line: JSONValue, number: Int, of file: String) throws {
    let first = try ReconcilerVectors.field("first", of: line)
    let second = try ReconcilerVectors.field("second", of: line)
    let expectedOperations = try ReconcilerVectors.field("ops", of: line)
    var reconciler = Reconciler(surface: "s1")
    let added = try reconciler.reconcile(ReconcilerVectors.view(first))
    let built = reconciler.document.regions
    #expect(
      added
        == [built.main, built.dock, built.layer].compactMap { region in
          region.map { .add(id: $0.id, parent: "s1", before: nil, node: $0) }
        },
      "\(file):\(number): the first view from nothing")
    #expect(
      ReconcilerVectors.bytes(ReconcilerVectors.json(reconciler.document))
        == ReconcilerVectors.bytes(try Self.regions(first)),
      "\(file):\(number): the first view's ids")
    let operations = try reconciler.reconcile(ReconcilerVectors.view(second))
    #expect(
      ReconcilerVectors.bytes(ReconcilerVectors.json(reconciler.document))
        == ReconcilerVectors.bytes(try Self.regions(second)),
      "\(file):\(number): the second view's ids")
    #expect(
      ReconcilerVectors.bytes(ReconcilerVectors.json(operations))
        == ReconcilerVectors.bytes(expectedOperations),
      """
      \(file):\(number): the operations
      this: \(ReconcilerVectors.text(ReconcilerVectors.json(operations)))
      SDK:  \(ReconcilerVectors.text(expectedOperations))
      """)
  }

  /// Holds the reconciler to one case, and gives whether the case's group is held in
  /// `file`.
  private static func holdCase(_ line: JSONValue, of file: String, isRust: Bool) throws
    -> Bool
  {
    let group = try ReconcilerVectors.string("group", of: line)
    let name = try ReconcilerVectors.string("case", of: line)
    if let excluded = groupsOfRust[group] {
      guard isRust, !excluded.contains(name) else {
        return false
      }
    } else if groupsOfNone.contains(group) {
      return false
    } else if !groupsOfBoth.contains(group) {
      throw ReconcilerVectors.Malformed(
        description: "\(name) is of a group no list names")
    }
    let input = try ReconcilerVectors.field("input", of: line)
    let views = (
      try ReconcilerVectors.view(ReconcilerVectors.field("first", of: input)),
      try ReconcilerVectors.view(ReconcilerVectors.field("second", of: input))
    )
    let built = (
      try ReconcilerVectors.field("first", of: line),
      try ReconcilerVectors.field("second", of: line)
    )
    var documents: [ReconciledDocument] = []
    for (view, expected, which) in [
      (views.0, built.0, "first"), (views.1, built.1, "second"),
    ] {
      if ReconcilerVectors.isRefusal(expected) {
        #expect(throws: ReconciliationError.self, "\(file): \(name): the \(which) view") {
          try ReconciledDocument(view)
        }
        continue
      }
      let document = try ReconciledDocument(view)
      #expect(
        ReconcilerVectors.bytes(ReconcilerVectors.json(document))
          == ReconcilerVectors.bytes(try regions(expected)),
        """
        \(file): \(name): the \(which) view's ids
        this: \(ReconcilerVectors.text(ReconcilerVectors.json(document)))
        SDK:  \(ReconcilerVectors.text(expected))
        """)
      documents.append(document)
    }
    let expectedOperations = try ReconcilerVectors.field("ops", of: line)
    var reconciler = Reconciler(surface: "s1")
    let first = try? reconciler.reconcile(views.0)
    #expect((first == nil) == ReconcilerVectors.isRefusal(built.0))
    let kept = reconciler.document
    guard documents.count == 2 else {
      #expect(expectedOperations == .null, "\(file): \(name): operations of a refusal")
      if ReconcilerVectors.isRefusal(built.1) {
        // A refused view leaves the last one accepted.
        #expect(throws: ReconciliationError.self) { try reconciler.reconcile(views.1) }
        #expect(reconciler.document == kept, "\(file): \(name): the last view kept")
      } else {
        _ = try reconciler.reconcile(views.1)
        #expect(reconciler.document == documents.last, "\(file): \(name): the second")
      }
      return true
    }
    let operations = documents[0].operations(to: documents[1], surface: "s1")
    #expect(try reconciler.reconcile(views.1) == operations)
    #expect(
      ReconcilerVectors.bytes(ReconcilerVectors.json(operations))
        == ReconcilerVectors.bytes(expectedOperations),
      """
      \(file): \(name): the operations
      this: \(ReconcilerVectors.text(ReconcilerVectors.json(operations)))
      SDK:  \(ReconcilerVectors.text(expectedOperations))
      """)
    return true
  }

  @Test(arguments: ["reconciler-pairs.jsonl", "reconciler-rust-pairs.jsonl"])
  func `every pair derives the SDK's ids and gives its operations`(file: String) throws {
    let lines = try ReconcilerVectors.lines(file)
    #expect(lines.count == 144)
    for (index, line) in lines.enumerated() {
      try Self.holdPair(line, number: index + 1, of: file)
    }
  }

  @Test(arguments: [
    ("reconciler-cases-rust.jsonl", true), ("reconciler-cases-typescript.jsonl", false),
  ])
  func `every case of a group held gives the port's ids, operations and refusals`(
    file: String, isRust: Bool
  ) throws {
    let lines = try ReconcilerVectors.lines(file)
    #expect(lines.count == 517)
    var held: [String: Int] = [:]
    for line in lines where try Self.holdCase(line, of: file, isRust: isRust) {
      held[try ReconcilerVectors.string("group", of: line), default: 0] += 1
    }
    let expected = Self.heldOfRust.filter { group, _ in
      isRust || Self.groupsOfBoth.contains(group)
    }
    #expect(held == expected)
    #expect(!held.values.contains(0))
  }
}
