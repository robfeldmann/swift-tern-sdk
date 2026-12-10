import Foundation
import TernSDK

// The working folder as a table, shown in the scrollback of Tern, or printed as plain text
// where Tern is not; the connect and the plain path are `show`'s.
// snippet.show-once
do {
  let rows = try entries(in: workingFolder())
  try await show(listingTable(rows))
} catch {
  try? FileHandle.standardError.write(contentsOf: Data("table: \(error)\n".utf8))
  exit(1)
}
