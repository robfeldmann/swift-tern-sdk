import Foundation
import Testing

/// The public types `TernSDK` declares under a name `TernWire` declares too. A program
/// that imports both reads the SDK's by writing `TernSDK.<Name>`, so a name is shared
/// only where the SDK's type is the program's side of the wire's: a prop value's type
/// (`PickerFocus`) beside the closed set of names the wire decodes for it.
struct SharedNamesTests {
  /// The names the SDK shares with the wire on purpose; `shared` finds the real set, and
  /// a test fails for a name in one and not the other.
  private static let deliberate: Set<String> = [
    "AttachmentState", "AttachmentVariant", "PickerFocus",
  ]

  /// The declaration of a public type written at the left margin, its name last.
  private static var declaration: Regex<(Substring, name: Substring)> {
    #/
    (?m)^(?:@\w+(?:\([^\)]*\))?\h+)*
    public\h+
    (?:(?:final|indirect|nonisolated)\h+)*
    (?:struct|enum|class|actor|protocol|typealias)\h+
    (?<name>\w+)
    /#
  }

  /// The folder of the sources of `module`; three folders above this file is the package's
  /// root.
  private static func sourceFolder(_ module: String) -> URL {
    URL(filePath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appending(path: "Sources")
      .appending(path: module)
  }

  /// The names of the public types `module` declares at the top level of a source. A type
  /// nested in another (`ProgramStreamDecoder.Item`) is read as `Outer.Inner`, never as
  /// the bare name, so it does not clash.
  private static func publicTypes(of module: String) throws -> Set<String> {
    let folder = sourceFolder(module)
    let files = try #require(
      FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil))
    var names: Set<String> = []
    for case let file as URL in files where file.pathExtension == "swift" {
      let source = try String(contentsOf: file, encoding: .utf8)
      for match in source.matches(of: declaration) {
        names.insert(String(match.output.name))
      }
    }
    return names
  }

  /// The names both modules declare.
  private static func shared() throws -> Set<String> {
    try publicTypes(of: "TernSDK").intersection(publicTypes(of: "TernWire"))
  }

  @Test func `the SDK shares only the wire's type names that it lists`() throws {
    let shared = try Self.shared()

    #expect(
      shared.subtracting(Self.deliberate).isEmpty,
      """
      TernSDK and TernWire both declare \
      \(shared.subtracting(Self.deliberate).sorted()): rename the SDK's type, or list it \
      among `deliberate` here with why the SDK's is the program's side of the wire's
      """)
    #expect(
      Self.deliberate.subtracting(shared).isEmpty,
      "`deliberate` lists \(Self.deliberate.subtracting(shared).sorted()), which the two no longer share"
    )
  }

  @Test func `a type nested in another is no clash`() throws {
    // The wire's `ProgramStreamDecoder.Item` and the SDK's `Item` share a bare name.
    let wire = try Self.publicTypes(of: "TernWire")
    let sdk = try Self.publicTypes(of: "TernSDK")

    #expect(sdk.contains("Item"))
    #expect(!wire.contains("Item"))
    #expect(wire.contains("Node"))
  }
}
