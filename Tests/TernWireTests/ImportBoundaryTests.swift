import Foundation
import Testing

/// `TernWire` stays pure: it imports only the modules listed for it here, so no UI
/// framework and nothing an app needs reaches it, and a program with no screen can use it
/// alone, on every platform the package builds for.
struct ImportBoundaryTests {
  /// The modules `Sources/TernWire` may import.
  private static let allowedModules: Set<String> = ["Foundation", "Synchronization"]

  /// The folder of `TernWire`'s sources, three folders above this file is the package's
  /// root.
  private static let sourceFolder = URL(filePath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .appending(path: "Sources/TernWire")

  /// The words that may come between an import's attributes and `import`.
  private static let accessLevels: Set<Substring> = [
    "fileprivate", "internal", "package", "private", "public",
  ]

  /// The kinds of declaration an import may name in place of a whole module.
  private static let importKinds: Set<Substring> = [
    "class", "enum", "func", "let", "protocol", "struct", "typealias", "var",
  ]

  /// The modules `source` imports, in order, with the line of each: every statement of
  /// every line, split at `;`, outside comments and string literals.
  private static func imports(in source: String) -> [(line: Int, module: String)] {
    var imports: [(line: Int, module: String)] = []
    for (number, line) in code(of: source).enumerated() {
      for statement in line.split(separator: ";") {
        if let module = importedModule(statement) {
          imports.append((number + 1, module))
        }
      }
    }
    return imports
  }

  /// The modules `source` imports, in order.
  private static func importedModules(in source: String) -> [String] {
    imports(in: source).map(\.module)
  }

  /// Each line of `source` with its comments and its string literals' contents blanked,
  /// so an import written inside one is not read; a line keeps its place. A line ends at
  /// any newline, `\r\n` included, which is one `Character`.
  private static func code(of source: String) -> [String] {
    var lines: [String] = []
    var line = ""
    var inBlockComment = 0
    var inMultilineString = false
    var inString = false
    var characters = Array(source)[...]
    while let character = characters.popFirst() {
      let next = characters.first
      if character.isNewline {
        lines.append(line)
        line = ""
        inString = false
        continue
      }
      if inBlockComment > 0 {
        if character == "*", next == "/" {
          inBlockComment -= 1
          characters.removeFirst()
        } else if character == "/", next == "*" {
          inBlockComment += 1
          characters.removeFirst()
        }
        continue
      }
      if inMultilineString {
        if character == "\"", characters.prefix(2) == ["\"", "\""] {
          inMultilineString = false
          characters.removeFirst(2)
        }
        continue
      }
      if inString {
        if character == "\\" {
          _ = characters.popFirst()
        } else if character == "\"" {
          inString = false
        }
        continue
      }
      switch (character, next) {
      case ("/", "/"):
        // The rest of the line is a comment.
        while let rest = characters.first, !rest.isNewline {
          characters.removeFirst()
        }
      case ("/", "*"):
        inBlockComment = 1
        characters.removeFirst()
      case ("\"", _) where characters.prefix(2) == ["\"", "\""]:
        inMultilineString = true
        characters.removeFirst(2)
      case ("\"", _):
        inString = true
      default:
        line.append(character)
      }
    }
    lines.append(line)
    return lines
  }

  /// The module `statement` imports, or nil for a statement that is not an import. A
  /// `#if` line, which only tests whether a module can be imported, is not one.
  private static func importedModule(_ statement: Substring) -> String? {
    var words = statement.split(whereSeparator: \.isWhitespace)[...]
    while let first = words.first, first.hasPrefix("@") || accessLevels.contains(first) {
      words.removeFirst()
    }
    guard words.popFirst() == "import" else {
      return nil
    }
    if let kind = words.first, importKinds.contains(kind) {
      words.removeFirst()
    }
    return words.first?.split(separator: ".").first.map(String.init)
  }

  /// The imports of `source` that `allowed` does not list, as `line: module`.
  private static func offenders(in source: String, allowed: Set<String>) -> [String] {
    imports(in: source).filter { !allowed.contains($0.module) }.map {
      "\($0.line): \($0.module)"
    }
  }

  @Test func `TernWire imports only the modules it is allowed`() throws {
    let files = try #require(
      FileManager.default.enumerator(
        at: Self.sourceFolder, includingPropertiesForKeys: nil),
      "No sources at \(Self.sourceFolder.path)")
    var count = 0
    var offenders: [String] = []
    for case let file as URL in files where file.pathExtension == "swift" {
      count += 1
      let source = try String(contentsOf: file, encoding: .utf8)
      offenders += Self.offenders(in: source, allowed: Self.allowedModules).map {
        "\(file.lastPathComponent):\($0)"
      }
    }
    #expect(count > 0, "No Swift sources in \(Self.sourceFolder.path)")
    let allowed = Self.allowedModules.sorted().joined(separator: ", ")
    #expect(
      offenders.isEmpty,
      "Imports outside \(allowed):\n\(offenders.joined(separator: "\n"))")
  }

  @Test func `an import is found whatever its attributes, access and kind`() {
    let lines: [Substring] = [
      "import SwiftUI", "  public import UIKit", "@preconcurrency import AppKit",
      "@_exported internal import struct SwiftUI.Text",
      "@_spi(Testing) import Synchronization",
      "import TernWire.Node", "#if canImport(UIKit)", "let notAnImport = 1",
    ]
    #expect(
      lines.map(Self.importedModule)
        == [
          "SwiftUI", "UIKit", "AppKit", "SwiftUI", "Synchronization", "TernWire",
          nil, nil,
        ])
  }

  @Test func `every import of a source is found, and none in a comment or a string`() {
    let source = #"""
      import Foundation; import SwiftUI
      import SwiftUI;
      @preconcurrency import Cocoa
      public import SwiftUICore // views
      /* import UIKit
         import AppKit */
      let text = """
        import Combine
        """
      let name = "import Observation"
      // import Observation
      import struct Synchronization.Atomic
      #if canImport(CryptoKit)
      import CryptoKit
      #endif
      """#
    #expect(
      Self.importedModules(in: source)
        == [
          "Foundation", "SwiftUI", "SwiftUI", "Cocoa", "SwiftUICore", "Synchronization",
          "CryptoKit",
        ])
    #expect(
      Self.offenders(in: source, allowed: Self.allowedModules)
        == ["1: SwiftUI", "2: SwiftUI", "3: Cocoa", "4: SwiftUICore", "14: CryptoKit"])
  }
}
