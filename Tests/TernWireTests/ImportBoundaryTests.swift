import Foundation
import Testing

/// `TernWire` stays pure: it imports nothing, not even `Foundation`, so no UI framework
/// and nothing an app needs reaches it, and a program with no screen can use it alone,
/// on every platform the package builds for. The one exception is CryptoKit, which
/// hashes a blob for its id on Apple's platforms: one file imports it, inside
/// `#if canImport(CryptoKit)`.
struct ImportBoundaryTests {
  /// What one import of a source is: its line, its module, and the conditions of the
  /// `#if` blocks it sits in, outermost first. A condition is the `#if`'s own text, or
  /// `else` and its text for a branch that runs when the text does not hold.
  typealias Import = (line: Int, module: String, conditions: [String])

  /// An import that a single file may make, and only inside one condition.
  struct Exception {
    /// The file of `Sources/TernWire` that may import the module.
    var file: String
    /// The condition of the `#if` the import sits in.
    var condition: String
  }

  /// The modules `Sources/TernWire` may import everywhere: none.
  private static let allowedModules: Set<String> = []

  /// The modules `Sources/TernWire` may import in one file, inside one condition.
  private static let exceptions: [String: Exception] = [
    "CryptoKit": Exception(
      file: "CryptoKitSHA256.swift", condition: "canImport(CryptoKit)")
  ]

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
  private static func imports(in source: String) -> [Import] {
    var imports: [Import] = []
    var conditions: [String] = []
    for (number, line) in code(of: source).enumerated() {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if trimmed.hasPrefix("#if ") {
        conditions.append(
          String(trimmed.dropFirst(4)).trimmingCharacters(in: .whitespaces))
      } else if trimmed.hasPrefix("#elseif ") || trimmed == "#else" {
        // A branch after the first holds when the `#if`'s own text does not.
        let first = conditions.popLast().map { $0.hasPrefix("else ") ? $0 : "else \($0)" }
        conditions.append(first ?? "else")
      } else if trimmed.hasPrefix("#endif") {
        _ = conditions.popLast()
      }
      for statement in line.split(separator: ";") {
        if let module = importedModule(statement) {
          imports.append((number + 1, module, conditions))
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

  /// The imports of the file `file` that `allowed` does not list and `exceptions` does
  /// not allow it, as `line: module`: an exception holds for its file, in a block of its
  /// condition, where no `#else` or `#elseif` of it came before.
  private static func offenders(
    in source: String, file: String, allowed: Set<String>,
    exceptions: [String: Exception]
  ) -> [String] {
    imports(in: source).compactMap { found in
      if allowed.contains(found.module) {
        return nil
      }
      guard let exception = exceptions[found.module] else {
        return "\(found.line): \(found.module)"
      }
      if exception.file != file {
        return "\(found.line): \(found.module), which only \(exception.file) may import"
      }
      if !found.conditions.contains(exception.condition) {
        return "\(found.line): \(found.module), outside #if \(exception.condition)"
      }
      return nil
    }
  }

  /// Source text that imports CryptoKit, with `wrapper` around the import.
  private static func cryptoKitImport(inside open: String, _ close: String = "#endif")
    -> String
  {
    "\(open)\nimport CryptoKit\n\(close)\n"
  }

  private static func cryptoKitOffenders(_ source: String, file: String) -> [String] {
    Self.offenders(
      in: source, file: file, allowed: Self.allowedModules, exceptions: Self.exceptions)
  }

  @Test func `TernWire imports nothing but CryptoKit, in one file, where it exists`()
    throws
  {
    let files = try #require(
      FileManager.default.enumerator(
        at: Self.sourceFolder, includingPropertiesForKeys: nil),
      "No sources at \(Self.sourceFolder.path)")
    var count = 0
    var offenders: [String] = []
    for case let file as URL in files where file.pathExtension == "swift" {
      count += 1
      let source = try String(contentsOf: file, encoding: .utf8)
      offenders +=
        Self.offenders(
          in: source, file: file.lastPathComponent, allowed: Self.allowedModules,
          exceptions: Self.exceptions
        ).map { "\(file.lastPathComponent):\($0)" }
    }
    #expect(count > 0, "No Swift sources in \(Self.sourceFolder.path)")
    #expect(
      offenders.isEmpty,
      "TernWire imports nothing but CryptoKit, in one file, where it exists, but:\n\(offenders.joined(separator: "\n"))"
    )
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
      Self.offenders(
        in: source, file: "A.swift", allowed: ["Foundation", "Synchronization"],
        exceptions: [:])
        == ["1: SwiftUI", "2: SwiftUI", "3: Cocoa", "4: SwiftUICore", "14: CryptoKit"])
  }

  @Test func `CryptoKit is imported in its file inside the condition that finds it`() {
    let file = "CryptoKitSHA256.swift"

    #expect(
      Self.cryptoKitOffenders(
        Self.cryptoKitImport(inside: "#if canImport(CryptoKit)"), file: file
      ).isEmpty)
    #expect(
      Self.cryptoKitOffenders(
        "#if os(macOS)\n#if canImport(CryptoKit)\n  import CryptoKit\n#endif\n#endif\n",
        file: file
      ).isEmpty)
    #expect(
      Self.cryptoKitOffenders(
        "#if canImport(CryptoKit)\n  @preconcurrency import CryptoKit\n#endif\nstruct S {}\n",
        file: file
      ).isEmpty)
  }

  @Test func `CryptoKit is refused in any other file`() {
    let source = Self.cryptoKitImport(inside: "#if canImport(CryptoKit)")

    #expect(
      Self.cryptoKitOffenders(source, file: "Node.swift")
        == ["2: CryptoKit, which only CryptoKitSHA256.swift may import"])
  }

  @Test func `CryptoKit is refused outside the condition that finds it`() {
    let file = "CryptoKitSHA256.swift"
    let outside = "outside #if canImport(CryptoKit)"

    #expect(
      Self.cryptoKitOffenders("import CryptoKit\n", file: file) == [
        "1: CryptoKit, \(outside)"
      ])
    #expect(
      Self.cryptoKitOffenders(
        Self.cryptoKitImport(inside: "#if os(macOS)"), file: file)
        == ["2: CryptoKit, \(outside)"])
    #expect(
      Self.cryptoKitOffenders(
        "#if canImport(CryptoKit)\n#endif\nimport CryptoKit\n", file: file)
        == ["3: CryptoKit, \(outside)"])
    #expect(
      Self.cryptoKitOffenders(
        "#if canImport(CryptoKit)\n#else\nimport CryptoKit\n#endif\n", file: file)
        == ["3: CryptoKit, \(outside)"])
    #expect(
      Self.cryptoKitOffenders(
        "#if os(Linux)\n#elseif canImport(CryptoKit)\nimport CryptoKit\n#endif\n",
        file: file) == ["3: CryptoKit, \(outside)"])
  }

  @Test func `every other module is refused in every file, CryptoKit's condition or not`()
  {
    let file = "CryptoKitSHA256.swift"

    #expect(
      Self.cryptoKitOffenders(
        "#if canImport(CryptoKit)\nimport CryptoKit\nimport Foundation\n#endif\n",
        file: file) == ["3: Foundation"])
    #expect(
      Self.cryptoKitOffenders(
        "import Foundation\nimport Synchronization\n", file: "A.swift")
        == ["1: Foundation", "2: Synchronization"])
  }
}
