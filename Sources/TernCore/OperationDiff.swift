import TernWire

/// The operations that turn one document's regions into another's, as the Rust SDK
/// gives them.
///
/// A region gone is deleted, a region new is added to the surface, and a region whose
/// root changes kind is deleted and added again. Two nodes with one id and kind diff:
/// a `set` of the props that changed, with each prop gone set to null; for a text kind
/// (``/TernWire/Kind/isText``), then, a `text` operation that appends when the new text
/// extends a non-empty old one and replaces it otherwise, or a `set` of `text` to null
/// when the text is gone; then their children. Of the children, those gone are deleted
/// first, in their old order; then, from the last child back, a new child is added and
/// one that changed kind is deleted and added before its next sibling, and one that kept
/// its id and kind but is not on one longest run of rising old places moves there, and
/// diffs. A node both documents share, unchanged, gives nothing.
enum OperationDiff {
  /// What remains to do, last first.
  private enum Task {
    /// Diff two nodes with one id and kind.
    case diff(old: Node, new: Node)
    /// Place the child `new` of `parent` before `before` and diff it with `old`, the
    /// child of that id the last document had, if it had one.
    case place(old: Node?, new: Node, parent: String, before: String?, moves: Bool)
  }

  /// The operations that turn `old` into `new` on the surface `surface`.
  static func operations(
    from old: SurfaceRegions, to new: SurfaceRegions, surface: String
  ) -> [FrameOperation] {
    var operations: [FrameOperation] = []
    for region in SurfaceRegions.names.indices {
      switch (old[region], new[region]) {
      case (nil, nil):
        continue
      case (let old?, nil):
        operations.append(.delete(id: old.id))
      case (nil, let new?):
        operations.append(.add(id: new.id, parent: surface, before: nil, node: new))
      case (let old?, let new?) where !old.kind.hasSameName(as: new.kind):
        operations.append(.delete(id: old.id))
        operations.append(.add(id: new.id, parent: surface, before: nil, node: new))
      case (let old?, let new?):
        diff(old, new, into: &operations)
      }
    }
    return operations
  }

  /// Appends the operations that turn `old` into `new`, which have one id and kind. The
  /// work waits on a stack, rather than in a recursion, so a deep tree diffs within a
  /// thread's stack.
  private static func diff(
    _ old: Node, _ new: Node, into operations: inout [FrameOperation]
  ) {
    var tasks = [Task.diff(old: old, new: new)]
    while let task = tasks.popLast() {
      switch task {
      case .diff(let old, let new):
        guard !isShared(old, new) else {
          continue
        }
        props(old, new, into: &operations)
        children(old, new, into: &operations, tasks: &tasks)
      case .place(let old, let new, let parent, let before, let moves):
        guard let old else {
          operations.append(.add(id: new.id, parent: parent, before: before, node: new))
          continue
        }
        guard old.kind.hasSameName(as: new.kind) else {
          operations.append(.delete(id: new.id))
          operations.append(.add(id: new.id, parent: parent, before: before, node: new))
          continue
        }
        if moves {
          operations.append(.move(id: new.id, parent: parent, before: before))
        }
        tasks.append(.diff(old: old, new: new))
      }
    }
  }

  /// Whether `old` and `new`, which have one id, are one node: the same kind and props
  /// and their children in one storage, as a node the reconciler kept is.
  private static func isShared(_ old: Node, _ new: Node) -> Bool {
    old.children.span.isIdentical(to: new.children.span)
      && old.kind.hasSameName(as: new.kind)
      && old.props.hasSameProps(as: new.props)
  }

  /// Appends the `set` and `text` operations that turn `old`'s props into `new`'s. A
  /// removed name canonically equivalent to a name set (a precomposed letter where the
  /// other has the letter and its combining mark) cannot share a `set` with it, whose
  /// names compare as `String` does, so its removal follows in a `set` of its own.
  private static func props(
    _ old: Node, _ new: Node, into operations: inout [FrameOperation]
  ) {
    let text = new.kind.isText
    var set: [String: JSONValue] = [:]
    for (name, value) in new.props where !(text && name.hasSameScalars(as: "text")) {
      if old.props.value(named: name).map({ value.isIdentical(to: $0) }) != true {
        set[name] = value
      }
    }
    var removed: [String: JSONValue] = [:]
    for name in old.props.keys where !(text && name.hasSameScalars(as: "text")) {
      guard new.props.value(named: name) == nil else {
        continue
      }
      // The name is not in `new`, so a name of `set` that `String` finds for it is
      // another name, canonically equivalent.
      if set[name] == nil {
        set[name] = .null
      } else {
        removed[name] = .null
      }
    }
    if !set.isEmpty {
      operations.append(.set(id: new.id, props: set))
    }
    if !removed.isEmpty {
      operations.append(.set(id: new.id, props: removed))
    }
    guard text else {
      return
    }
    let before = old.props.value(named: "text")
    let after = new.props.value(named: "text")
    switch (before, after) {
    case (nil, nil):
      return
    case (let before?, let after?) where before.isIdentical(to: after):
      return
    case (_, .string(let after)?):
      if case .string(let before)? = before, !before.isEmpty,
        after.utf8.starts(with: before.utf8)
      {
        // A string's bytes end on a scalar's end, so the rest starts on a scalar, which
        // may be within a character: the scalars' view slices there, as `String` would not.
        let added = after.utf8.index(after.startIndex, offsetBy: before.utf8.count)
        operations.append(
          .text(id: new.id, mode: .append, text: String(after.unicodeScalars[added...])))
      } else {
        operations.append(.text(id: new.id, mode: .replace, text: after))
      }
    default:
      operations.append(.set(id: new.id, props: ["text": .null]))
    }
  }

  /// Appends the deletions among `old`'s children that `new` drops, and pushes the
  /// placing of `new`'s children, its first child deepest, so the last is placed first.
  private static func children(
    _ old: Node, _ new: Node, into operations: inout [FrameOperation], tasks: inout [Task]
  ) {
    let sameIDs =
      old.children.count == new.children.count
      && zip(old.children, new.children).allSatisfy { old, new in
        old.id.hasSameScalars(as: new.id)
      }
    if sameIDs {
      for (index, child) in new.children.enumerated() {
        tasks.append(
          .place(
            old: old.children[index], new: child, parent: new.id,
            before: next(after: index, in: new), moves: false))
      }
      return
    }
    var oldIndices: [ScalarString: Int] = [:]
    oldIndices.reserveCapacity(old.children.count)
    for (index, child) in old.children.enumerated() {
      oldIndices[ScalarString(value: child.id)] = index
    }
    let kept = Set(new.children.lazy.map { ScalarString(value: $0.id) })
    for child in old.children where !kept.contains(ScalarString(value: child.id)) {
      operations.append(.delete(id: child.id))
    }
    var keptPlaces: [Int] = []
    var keptIndices: [Int] = []
    for (place, child) in new.children.enumerated() {
      if let index = oldIndices[ScalarString(value: child.id)],
        old.children[index].kind.hasSameName(as: child.kind)
      {
        keptPlaces.append(place)
        keptIndices.append(index)
      }
    }
    var stays = [Bool](repeating: false, count: new.children.count)
    for run in risingRun(keptIndices) {
      stays[keptPlaces[run]] = true
    }
    for (place, child) in new.children.enumerated() {
      let index = oldIndices[ScalarString(value: child.id)]
      tasks.append(
        .place(
          old: index.map { old.children[$0] }, new: child, parent: new.id,
          before: next(after: place, in: new), moves: !stays[place]))
    }
  }

  /// The id of the child after the one at `index` in `node`, or nil for the last.
  private static func next(after index: Int, in node: Node) -> String? {
    index + 1 < node.children.count ? node.children[index + 1].id : nil
  }

  /// The indices into `sequence` of one longest strictly rising run, as the Rust SDK
  /// picks it: patience sorting, each value placed on the first pile whose top is not
  /// below it.
  static func risingRun(_ sequence: [Int]) -> [Int] {
    var tails: [Int] = []
    var previous = [Int?](repeating: nil, count: sequence.count)
    for (index, value) in sequence.enumerated() {
      var low = 0
      var high = tails.count
      while low < high {
        let middle = (low + high) / 2
        if sequence[tails[middle]] < value {
          low = middle + 1
        } else {
          high = middle
        }
      }
      previous[index] = low > 0 ? tails[low - 1] : nil
      if low == tails.count {
        tails.append(index)
      } else {
        tails[low] = index
      }
    }
    var run: [Int] = []
    run.reserveCapacity(tails.count)
    var current = tails.last
    while let index = current {
      run.append(index)
      current = previous[index]
    }
    return run.reversed()
  }
}
