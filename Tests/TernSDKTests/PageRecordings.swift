import Foundation
import Synchronization
import TernCore
import TernWire
import Testing

/// The recordings of the screens the page suites rebuild, written for swift-tsp's views to
/// draw beside the TypeScript program's.
///
/// Where the environment variable `TERN_PAGE_RECORDINGS` names a folder, each
/// `RecordedPage.expect(screen:)`, `expect(dock:)` and `expect(layer:)` also writes there
/// the screen in that state as the Swift SDK sends it:
/// `<folder>/<page>/<key>.<state>.raw` and `.jsonl`, in the fixtures' two-file form, with
/// `<state>` the state's place among the screen's (`RecordedPage.states(of:)`), and
/// `<folder>/<page>/index.json`, which names for each recording the regions it holds and
/// the number, in the TypeScript recording, of the message whose frame is that state
/// (`render --message`). Unset, nothing is written and nothing changes.
///
/// A recording is a ``TernCore/ProgramSession`` that sent its `hello` query, as the
/// TypeScript program did, was answered by that program's own terminal reply, opened the
/// surface as that program did, and rendered the regions its tests built: `main` the
/// screen's `rule`, its label from the recorded state, and then the screen's `col`.
///
/// A screen's regions come from different calls, which run in parallel and in any order,
/// so each call keeps what it gives and rewrites that recording's files, and its page's
/// index, whole from all that has come. The store is behind a lock: this is test-only
/// code, whose calls share nothing else, and the SDK holds no lock.
enum PageRecordings {
  /// A region a call gives.
  enum Region {
    case dock
    case layer
    case main

    /// The region's place in a ``TernCore/SurfaceRegions``.
    var path: WritableKeyPath<SurfaceRegions, Node?> {
      switch self {
      case .main: \.main
      case .dock: \.dock
      case .layer: \.layer
      }
    }
  }

  /// A recording: a page's screen in one of its states.
  private struct Slot: Hashable {
    var page: String
    var screen: String
    var state: Int
  }

  /// What has arrived for a recording.
  private struct Held {
    /// The regions given so far.
    var regions: SurfaceRegions
    /// The TypeScript recording's state this is, with the recording it is of.
    var state: RecordedPage.State
    var page: RecordedPage
  }

  /// Everything held, and the pages whose old files were removed in this run.
  private struct Store {
    var held: [Slot: Held] = [:]
    var cleaned: Set<String> = []
  }

  /// A recording that could not be made or written.
  private struct Failure: Error, CustomStringConvertible {
    var description: String
  }

  /// What `index.json` lists of a recording.
  private struct Entry: Encodable {
    var key: String
    var state: Int
    var file: String
    var regions: [String]
    var message: Int
    var line: Int
  }

  /// What `index.json` holds.
  private struct Index: Encodable {
    var page: String
    var typescript: String
    var recordings: [Entry]
  }

  /// The folder `TERN_PAGE_RECORDINGS` names, nil when it is unset or empty.
  static let folder: URL? = {
    guard let path = ProcessInfo.processInfo.environment["TERN_PAGE_RECORDINGS"],
      !path.isEmpty
    else {
      return nil
    }
    return URL(filePath: path, directoryHint: .isDirectory)
  }()

  private static let store = Mutex(Store())

  /// Adds `node`, the root of the `region` of the screen `state` shows, to its recording,
  /// and writes the files again. A call without `node` has nothing to add, and one with no
  /// folder to write to does nothing; a failure to write is an issue.
  static func add(
    _ node: Node?, as region: Region, of state: RecordedPage.State, in page: RecordedPage,
    sourceLocation: SourceLocation
  ) {
    guard let folder, let node,
      let index = page.states(of: state.screen).firstIndex(where: {
        $0.frame == state.frame
      })
    else {
      return
    }
    let slot = Slot(page: page.page, screen: state.screen, state: index)
    let failure = store.withLock { store -> String? in
      store.held[slot, default: Held(regions: SurfaceRegions(), state: state, page: page)]
        .regions[keyPath: region.path] = node
      do {
        try write(slot, of: &store, into: folder)
        return nil
      } catch {
        return "\(error)"
      }
    }
    if let failure {
      Issue.record(
        "\(page.name): the recording of \(state.screen) could not be written: \(failure)",
        sourceLocation: sourceLocation)
    }
  }

  /// Writes the recording `slot` and its page's index. The first write for a page removes
  /// the files an earlier run left in its folder, so none outlives the screen it was of.
  private static func write(_ slot: Slot, of store: inout Store, into folder: URL) throws
  {
    let manager = FileManager.default
    let place = folder.appending(path: slot.page, directoryHint: .isDirectory)
    if store.cleaned.insert(slot.page).inserted, manager.fileExists(atPath: place.path())
    {
      for file in try manager.contentsOfDirectory(
        at: place, includingPropertiesForKeys: nil)
      where ["raw", "jsonl", "json"].contains(file.pathExtension) {
        try manager.removeItem(at: file)
      }
    }
    try manager.createDirectory(at: place, withIntermediateDirectories: true)
    guard let held = store.held[slot] else {
      return
    }
    let (raw, jsonl) = try recording(of: held.regions, in: held.page)
    let name = "\(slot.screen).\(slot.state)"
    try Data(raw).write(to: place.appending(path: name + ".raw"), options: .atomic)
    try jsonl.write(to: place.appending(path: name + ".jsonl"), options: .atomic)

    let entries = store.held.filter { $0.key.page == slot.page }
      .sorted { $0.value.state.frame < $1.value.state.frame }
      .map { slot, held in
        let regions = held.regions
        return Entry(
          key: slot.screen, state: slot.state, file: "\(slot.screen).\(slot.state)",
          regions: [
            ("main", regions.main), ("dock", regions.dock), ("layer", regions.layer),
          ]
          .filter { $0.1 != nil }.map(\.0),
          message: held.state.message, line: held.state.line)
      }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    let index = Index(page: slot.page, typescript: held.page.name, recordings: entries)
    try encoder.encode(index).write(
      to: place.appending(path: "index.json"), options: .atomic)
  }

  /// The two files of the session that sent `hello`, was answered, opened the surface as
  /// `page`'s program did and rendered `regions`: every byte the program wrote, and a line
  /// for each message of the protocol, with the step clock the fixtures keep: 0.25 s for
  /// each message before it.
  private static func recording(
    of regions: SurfaceRegions, in page: RecordedPage
  ) throws -> (raw: [UInt8], jsonl: Data) {
    var session = ProgramSession(
      ProgramSession.Configuration(hello: try HelloQuery(json: page.query)))
    var writes = session.start().writes
    _ = session.read(
      [0x1B] + Array("_tsp;r;".utf8) + page.reply.encoded() + [0x1B, UInt8(ascii: "\\")])
    let open = try Open(json: page.open)
    let (surface, opened) = try session.openSurface(
      ProgramSession.SurfaceOptions(
        id: open.id, mode: open.mode ?? .inline, title: open.title, role: open.role,
        listen: open.listen ?? true, adopt: open.adopt ?? false,
        closable: open.closable ?? false, font: open.font))
    writes += opened.writes
    writes += try session.render(regions, on: surface).writes
    var jsonl = Data()
    for (number, write) in writes.enumerated() {
      let body = write.message.encodedBody()
      let line = JSONValue.object([
        "t": .number(0.25 * Double(number)),
        "verb": .string(write.message.verb),
        "params": .array(
          write.message.parameters.map { .string("\($0.key)=\($0.value)") }),
        "bytes": .integer(body.count),
        "body": try JSONValue(parsing: body),
      ])
      jsonl.append(contentsOf: line.encoded() + [0x0A])
    }
    return (writes.flatMap(\.bytes), jsonl)
  }
}
