import CustomDump
import Foundation
import TernCore
import Testing

@testable import TernSDK
@testable import table

/// The example's listing held to the text the TypeScript example writes for the same
/// folder, over folders of the tests' own.
struct ListingTests {
  /// Go's `TestDirectoryViewPlainAlignsSizes`, over two files and a folder. The TypeScript
  /// example lists the folder first, and writes `-` for it where Go leaves it blank.
  @Test func `plain text aligns the sizes of a folder's entries`() throws {
    let folder = try makeFolder(files: ["a.txt": 5, "big.bin": 3_000], folders: ["src"])
    defer { try? FileManager.default.removeItem(at: folder) }
    expectNoDifference(
      try plainListing(of: folder),
      """
      Name     Size
      src/        -
      a.txt       5
      big.bin  2.9K

      """)
  }

  /// Rust's `a_file_named_head_does_not_collide_with_the_header`: a file named `head` is
  /// listed under its header, and the page reconciles, so no two of its nodes share an id.
  @Test func `a file named head does not collide with the header`() throws {
    let folder = try makeFolder(files: ["head": 12])
    defer { try? FileManager.default.removeItem(at: folder) }
    _ = try ReconciledDocument(try shown(folder).render().regions)
    expectNoDifference(try plainListing(of: folder), "Name  Size\nhead    12\n")
  }

  /// The TypeScript example's `table example renders an entry named head without colliding
  /// with its header`, which lists a folder holding a 5-byte `head`.
  @Test func `renders an entry named head without colliding with its header`() throws {
    let folder = try makeFolder(files: ["head": 5])
    defer { try? FileManager.default.removeItem(at: folder) }
    expectNoDifference(try plainListing(of: folder), "Name  Size\nhead     5\n")
  }

  /// Hidden entries are left out, and folders come before files, each group in the order
  /// the TypeScript example's `localeCompare` gives the names shown. For `a.txt` and `B.txt`
  /// that order differs from code-point order.
  @Test func `hidden entries are left out and folders come before files`() throws {
    let folder = try makeFolder(
      files: [".env": 1, "B.txt": 2, "a.txt": 1],
      folders: [".git", "src", "Docs"])
    defer { try? FileManager.default.removeItem(at: folder) }
    expectNoDifference(
      try plainListing(of: folder),
      """
      Name   Size
      Docs/     -
      src/      -
      a.txt     1
      B.txt     2

      """)
  }

  /// A link is sized by what it points to, as the TypeScript example's `statSync` sizes
  /// it, and listed as a file.
  @Test func `a link is sized by the file it points to`() throws {
    let folder = try makeFolder(files: ["target": 3_000])
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createSymbolicLink(
      at: folder.appending(path: "link"),
      withDestinationURL: folder.appending(path: "target"))
    expectNoDifference(
      try plainListing(of: folder),
      """
      Name    Size
      link    2.9K
      target  2.9K

      """)
  }

  /// A size as the TypeScript example's `human` writes it: a half rounds up, as `toFixed`
  /// rounds it, so 1280 bytes is `1.3K`; a value of ten or more is a whole number.
  @Test func `a size is written as the TypeScript example writes it`() {
    let sizes: [UInt64] = [
      0, 312, 1_023, 1_024, 1_280, 2_150, 3_000, 10_230, 10_240, 14_680_064, 1_048_575,
      1_099_511_627_776, 9_961_472,
    ]
    expectNoDifference(
      sizes.map(human),
      [
        "0", "312", "1023", "1.0K", "1.3K", "2.1K", "2.9K", "10.0K", "10K", "14M",
        "1024K",
        "1.0T", "9.5M",
      ])
  }
  /// `shownBefore` on names that `localizedCompare` calls equal, which `localeCompare`
  /// orders: hiragana against katakana, and a digraph against the letters it spells.
  @Test func `names that localizedCompare calls equal sort as localeCompare does`() {
    #expect(shownBefore("か", "カ"))
    #expect(!shownBefore("カ", "か"))
    #expect(shownBefore("dž", "ǆ"))
    #expect(!shownBefore("ǆ", "dž"))
  }

  /// The page's main node: a column holding the table, its columns, rows, cells and icons
  /// as the TypeScript example's page has them.
  @Test func `the page is a column holding the table, its columns, rows and icons`()
    throws
  {
    let folder = try makeFolder(files: ["a.txt": 5], folders: ["src"])
    defer { try? FileManager.default.removeItem(at: folder) }
    let main = try #require(try shown(folder).render().regions.main)
    let expected: JSONValue = [
      "id": "main",
      "k": "col",
      "c": [
        [
          "id": "main.0",
          "k": "table",
          "p": [
            "cols": [
              ["id": "name", "head": "Name", "grow": 1.0, "mono": true],
              ["id": "size", "head": "Size", "align": "end", "mono": true],
            ],
            "rows": [
              [
                "id": "src/",
                "cells": ["name": ["text": "src/", "icon": "folder"], "size": "-"],
              ],
              [
                "id": "a.txt",
                "cells": ["name": ["text": "a.txt", "icon": "file"], "size": "5"],
              ],
            ],
          ],
        ]
      ],
    ]
    expectNoDifference(main.json, expected)
  }
}

/// A new folder in the temporary folder, holding `files` of their sizes in bytes and the
/// `folders`, which the caller removes.
private func makeFolder(files: [String: Int] = [:], folders: [String] = []) throws -> URL
{
  let folder = FileManager.default.temporaryDirectory.appending(
    path: UUID().uuidString, directoryHint: .isDirectory)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  for (name, bytes) in files {
    try Data(count: bytes).write(to: folder.appending(path: name))
  }
  for name in folders {
    try FileManager.default.createDirectory(
      at: folder.appending(path: name), withIntermediateDirectories: false)
  }
  return folder
}

/// The text `show` writes for the folder at `folder` where Tern is not: the page's plain
/// text at 80 columns, with a newline after it unless it ends with one.
private func plainListing(of folder: URL) throws -> String {
  let text = plain(listingTable(try entries(in: folder)), columns: 80)
  return text.hasSuffix("\n") ? text : text + "\n"
}

/// The page `show` sends for the folder at `folder`: the table under a column, which
/// `show` roots a bare element in (`Page(main: element.rootedInColumn)`).
private func shown(_ folder: URL) throws -> Page<Never> {
  Page(main: listingTable(try entries(in: folder)).rootedInColumn)
}
