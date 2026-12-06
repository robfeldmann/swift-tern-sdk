import Foundation
import TernSDK

// The working folder as a table, shown in the scrollback of Tern, or printed as plain text
// where Tern is not; the connect and the plain path are `show`'s.
do {
  let rows = try entries(in: workingFolder())
  #if os(macOS) || os(Linux) || os(Windows)
    try await show(listingTable(rows))
  #else
    // swiftlint:disable:next no_print
    print(plain(listingTable(rows), columns: 80), terminator: "")
  #endif
} catch {
  try? FileHandle.standardError.write(contentsOf: Data("table: \(error)\n".utf8))
  exit(1)
}
