import Foundation
import TernSDK

// The working folder as a table, shown in the scrollback of Tern, or printed as plain text
// where Tern is not; the connect and the plain path are `show`'s.
do {
  let listing = try page(of: workingFolder())
  #if os(macOS) || os(Linux) || os(Windows)
    try await show(listing)
  #else
    // swiftlint:disable:next no_print
    print(plain(listing, columns: 80), terminator: "")
  #endif
} catch {
  try? FileHandle.standardError.write(contentsOf: Data("table: \(error)\n".utf8))
  exit(1)
}
