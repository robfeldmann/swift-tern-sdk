import Foundation
import Synchronization
import TernCore
import TernWire
import Testing

/// The recordings of the screens the page suites rebuild, written for swift-tsp's views
/// to draw beside the TypeScript program's.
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
  private struct Entry: Codable {
    var key: String
    var state: Int
    var file: String
    var regions: [String]
    var message: Int
    var line: Int
  }

  /// What `index.json` holds.
  private struct Index: Codable {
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

  /// Removes from the page folder `place` what an earlier run wrote there: its
  /// `index.json` and the `.raw` and `.jsonl` of each recording that index lists, and
  /// nothing else. A folder without a readable `index.json` is left as it is.
  static func removeEarlierFiles(in place: URL) throws {
    let manager = FileManager.default
    let index = place.appending(path: "index.json")
    guard let data = try? Data(contentsOf: index),
      let earlier = try? JSONDecoder().decode(Index.self, from: data)
    else {
      return
    }
    var files = [index]
    for entry in earlier.recordings where !entry.file.contains("/") {
      for pathExtension in ["raw", "jsonl"] {
        files.append(place.appending(path: "\(entry.file).\(pathExtension)"))
      }
    }
    for file in files where manager.fileExists(atPath: file.path(percentEncoded: false)) {
      try manager.removeItem(at: file)
    }
  }

  /// Adds `node`, the root of the `region` of the screen `state` shows, to its
  /// recording, and writes the files again. A call without `node` has nothing to add, and
  /// one with no folder to write to does nothing; a failure to write is an issue.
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
  /// the files an earlier run wrote there, so none outlives the screen it was of.
  private static func write(_ slot: Slot, of store: inout Store, into folder: URL) throws
  {
    let manager = FileManager.default
    let place = folder.appending(path: slot.page, directoryHint: .isDirectory)
    if store.cleaned.insert(slot.page).inserted {
      try removeEarlierFiles(in: place)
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
  /// `page`'s program did, offered the blobs `regions`' nodes name (the recording's own,
  /// in its order) and rendered `regions`: every byte the program wrote, and a line for
  /// each message of the protocol, with the step clock the fixtures keep: 0.25 s for each
  /// message before it.
  static func recording(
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
    var named: Set<String> = []
    for case let node? in [regions.main, regions.dock, regions.layer] {
      collectStrings(in: node, into: &named)
    }
    for blob in page.blobs where named.contains(blob.id) {
      writes += try session.offer(blob).response.writes
    }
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
        "body": try Self.json(of: body, sentBy: write.message),
      ])
      jsonl.append(contentsOf: line.encoded() + [0x0A])
    }
    return (writes.flatMap(\.bytes), jsonl)
  }

  /// A message's body as the recordings keep it: its JSON, or for a blob, whose body is
  /// base64 text, that text and its length as `raw` and `bytes`, as the fixtures do.
  private static func json(of body: [UInt8], sentBy message: ProgramMessage) throws
    -> JSONValue
  {
    guard case .blob = message else {
      return try JSONValue(parsing: body)
    }
    guard let text = String(bytes: body, encoding: .utf8) else {
      throw Failure(description: "a blob's base64 is not text")
    }
    return .object(["raw": .string(text), "bytes": .integer(body.count)])
  }

  /// Adds to `strings` every string a prop of `node` or of a node under it holds.
  private static func collectStrings(in node: Node, into strings: inout Set<String>) {
    for value in node.props.values {
      collectStrings(in: value, into: &strings)
    }
    for child in node.children {
      collectStrings(in: child, into: &strings)
    }
  }

  /// Adds to `strings` every string `value` holds, however deep.
  private static func collectStrings(
    in value: JSONValue, into strings: inout Set<String>
  ) {
    switch value {
    case .array(let values):
      for element in values {
        collectStrings(in: element, into: &strings)
      }
    case .object(let fields):
      for element in fields.values {
        collectStrings(in: element, into: &strings)
      }
    case .string(let text):
      strings.insert(text)
    default:
      break
    }
  }
}
