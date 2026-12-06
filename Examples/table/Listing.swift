import Foundation
import TernSDK

/// One entry of the listed folder, named and sized as the TypeScript example names and
/// sizes it.
struct Entry {
  /// The name shown: a folder's name with a `/` after it, a file's as it is.
  let name: String
  /// Whether the entry is a folder.
  let isFolder: Bool
  /// The size shown: `-` for a folder, else ``human(_:)`` of the file's bytes.
  let size: String
}

/// The working folder, which the example lists.
func workingFolder() -> URL {
  URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
}

/// The entries of the folder at `folder` that the example lists: those whose names do not
/// start with a dot, folders first, then each group in `shownBefore` order. A dangling
/// link is listed with the link's own size, where the TypeScript example's `statSync`
/// throws and it exits 1: a departure, kept on purpose.
func entries(in folder: URL) throws -> [Entry] {
  let items = try FileManager.default.contentsOfDirectory(
    at: folder, includingPropertiesForKeys: [.isDirectoryKey])
  let listed = try items.compactMap { (item: URL) throws -> Entry? in
    let name = item.lastPathComponent
    guard name.utf8.first != UInt8(ascii: ".") else {
      return nil
    }
    // A folder is an entry that is itself a folder, not a link to one. A file's size is its
    // link target's, as `statSync` gives it; a dangling link keeps its own size.
    let values = try item.resourceValues(forKeys: [.isDirectoryKey])
    if values.isDirectory == true {
      return Entry(name: name + "/", isFolder: true, size: "-")
    }
    let target = item.resolvingSymlinksInPath()
    let attributes = try FileManager.default.attributesOfItem(atPath: target.path)
    let size = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
    return Entry(name: name, isFolder: false, size: human(size))
  }
  return listed.sorted { lhs, rhs in
    if lhs.isFolder != rhs.isFolder {
      return lhs.isFolder
    }
    return shownBefore(lhs.name, rhs.name)
  }
}

/// Whether the name `lhs` sorts before `rhs` as the TypeScript example's `localeCompare`
/// sorts them. `compare` with `.literal` and the current locale orders the names that
/// `localizedCompare` calls equal, such as hiragana and katakana, and a sort keeps the
/// folder's own order for those.
func shownBefore(_ lhs: String, _ rhs: String) -> Bool {
  lhs.compare(rhs, options: .literal, locale: .current) == .orderedAscending
}

/// A byte count as the TypeScript example's `human` writes it: `312`, `2.1K`, `14M`.
/// It divides by 1024 while the value is at least 1024, up to `T`; a value of ten or more
/// is rounded to a whole number, a smaller one to a tenth, and a half rounds up, as
/// `toFixed` rounds it, so 1280 bytes is `1.3K`. The division is done on integers, so no
/// binary rounding moves a half.
func human(_ bytes: UInt64) -> String {
  let units = ["", "K", "M", "G", "T"]
  var unit = 0
  while unit < units.count - 1, bytes >> (10 * unit) >= 1_024 {
    unit += 1
  }
  guard unit > 0 else {
    return String(bytes)
  }
  let shift = UInt64(10 * unit)
  let half = UInt64(1) << (shift - 1)
  let shown: String
  if bytes >> shift >= 10 {
    shown = String((bytes + half) >> shift)
  } else {
    let tenths = (bytes * 10 + half) >> shift
    shown = "\(tenths / 10).\(tenths % 10)"
  }
  return shown + units[unit]
}

/// The page `show` shows for the folder at `folder`: its entries in a table, under a
/// column, the root the TypeScript example's `print` gives a bare element.
func page(of folder: URL) throws -> Page<Never> {
  let rows = try entries(in: folder)
  return Page(main: Col<Never> { listingTable(rows) })
}

/// The table of `entries`: a name column that grows, its cells the folder or file icon
/// and the name, and a size column ending at its edge, both in the mono face.
func listingTable(_ entries: [Entry]) -> Table<Never> {
  Table<Never>(
    columns: [
      TableColumn("name", head: "Name", grow: 1, monospaced: true),
      TableColumn("size", head: "Size", alignment: .end, monospaced: true),
    ],
    rows: entries.map { entry in
      TableRow(
        entry.name,
        cells: [
          "name": .text(entry.name, icon: entry.isFolder ? "folder" : "file"),
          "size": TableCell(entry.size),
        ])
    })
}
