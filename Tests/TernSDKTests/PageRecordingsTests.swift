import Foundation
import TernCore
import TernWire
import Testing

@testable import TernSDK

@Suite("Page recordings")
struct PageRecordingsTests {
  /// A fresh folder under the temporary one, its name with a space and a letter outside
  /// ASCII, as an owner's folder may have.
  private static func folder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory
      .appending(
        path: "page recordings é \(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  private static func exists(_ name: String, in folder: URL) -> Bool {
    FileManager.default.fileExists(
      atPath: folder.appending(path: name).path(percentEncoded: false))
  }

  /// The verbs of a recording's `.jsonl`, in order.
  private static func verbs(of jsonl: Data) throws -> [String] {
    try jsonl.split(separator: UInt8(ascii: "\n")).map { line in
      guard case .object(let fields) = try JSONValue(parsing: Array(line)),
        case .string(let verb)? = fields["verb"]
      else {
        throw RecordedPage.Unreadable(description: "a line is not a message")
      }
      return verb
    }
  }

  @Test
  func `an earlier run's files go and a stranger's stay, in a folder with an é`() throws {
    let folder = try Self.folder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let index = """
      {"page":"layout","typescript":"t","recordings":[
        {"key":"card","state":0,"file":"card.0","regions":["main"],"message":3,"line":4},
        {"key":"x","state":0,"file":"../escape.0","regions":[],"message":4,"line":5}]}
      """
    let files = [
      "index.json": index, "card.0.raw": "", "card.0.jsonl": "", "package.json": "{}",
      "notes.jsonl": "", "other.raw": "", "card.1.raw": "",
    ]
    for (name, text) in files {
      try Data(text.utf8).write(to: folder.appending(path: name))
    }
    let outside = folder.deletingLastPathComponent().appending(path: "escape.0.raw")
    try Data().write(to: outside)
    defer { try? FileManager.default.removeItem(at: outside) }

    try PageRecordings.removeEarlierFiles(in: folder)

    for gone in ["index.json", "card.0.raw", "card.0.jsonl"] {
      #expect(!Self.exists(gone, in: folder), "\(gone) is an earlier run's")
    }
    for stays in ["package.json", "notes.jsonl", "other.raw", "card.1.raw"] {
      #expect(Self.exists(stays, in: folder), "\(stays) is not listed by the index")
    }
    #expect(FileManager.default.fileExists(atPath: outside.path(percentEncoded: false)))
  }

  @Test
  func `a folder without an index of its own is left as it is`() throws {
    let folder = try Self.folder()
    defer { try? FileManager.default.removeItem(at: folder) }
    for name in ["package.json", "card.0.raw", "card.0.jsonl"] {
      try Data().write(to: folder.appending(path: name))
    }
    try PageRecordings.removeEarlierFiles(in: folder)
    for name in ["package.json", "card.0.raw", "card.0.jsonl"] {
      #expect(Self.exists(name, in: folder))
    }
  }

  @Test
  func `a screen that names blobs offers those of the recording, after the open`() throws
  {
    let page = try RecordedPage("data")
    #expect(page.blobs.count == 3)
    let image = try #require(
      page.states(of: "image").last?.regions.main?.children.first {
        $0.id == "main.image"
      })
    // `image` names the photo and the chart, not the face of the avatar screens.
    let named = try PageRecordings.recording(of: SurfaceRegions(main: image), in: page)
    #expect(try Self.verbs(of: named.jsonl) == ["q", "o", "b", "b", "f"])

    let avatars = try #require(
      page.states(of: "avatars").last?.regions.main?.children.first {
        $0.id == "main.avatars"
      })
    let face = try PageRecordings.recording(of: SurfaceRegions(main: avatars), in: page)
    #expect(try Self.verbs(of: face.jsonl) == ["q", "o", "b", "f"])
  }

  @Test
  func `a screen that names no blob offers none`() throws {
    let page = try RecordedPage("data")
    let kv = try #require(
      page.states(of: "kv").last?.regions.main?.children.first {
        $0.id == "main.kv"
      })
    let recording = try PageRecordings.recording(of: SurfaceRegions(main: kv), in: page)
    #expect(try Self.verbs(of: recording.jsonl) == ["q", "o", "f"])
  }
}
