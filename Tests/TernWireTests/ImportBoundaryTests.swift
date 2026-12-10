import Foundation
import TernComputeBound
import Testing

/// `TernWire` stays pure: it imports nothing, not even `Foundation`, so no UI framework
/// and nothing an app needs reaches it, and a program with no screen can use it alone,
/// on every platform the package builds for. The one exception is CryptoKit, which
/// hashes a blob for its id on Apple's platforms: one file imports it, inside
/// `#if canImport(CryptoKit)`. `TernCore` is held as `TernWire` is: it imports
/// `TernWire` and nothing else. Neither passes a key path, which Embedded Swift refuses.
/// `TernSDK` imports `TernCore` and `TernWire` and nothing else, so that a program that
/// describes its interface brings no framework with it; the files that reach the system
/// for the tty, `connect` and the recording's file are the exception, each inside
/// `#if os(macOS) || os(Linux) || os(Windows)`.
struct ImportBoundaryTests {
  /// What one import of a source is: its line, its module, the conditions of the
  /// `#if` blocks it sits in, outermost first, and the attributes and access level
  /// written before `import`. A condition is the `#if`'s own text, or `else` and its
  /// text for a branch that runs when the text does not hold.
  typealias Import = (
    line: Int, module: String, conditions: [String], modifiers: [String]
  )

  /// An import that only some files may make, and only inside one condition.
  struct Exception {
    /// The files of the target that may import the module.
    var files: Set<String>
    /// The condition of the `#if` the import sits in.
    var condition: String
  }

  /// The modules `Sources/TernWire` may import everywhere: none.
  private static let allowedModules: Set<String> = []

  /// The modules `Sources/TernWire` may import in one file, inside one condition.
  private static let exceptions: [String: Exception] = [
    "CryptoKit": Exception(
      files: ["CryptoKitSHA256.swift"], condition: "canImport(CryptoKit)")
  ]

  /// The modules `Sources/TernCore` may import everywhere: `TernWire` alone.
  private static let coreAllowedModules: Set<String> = ["TernWire"]

  /// The modules `Sources/TernSDK` may import everywhere: `TernCore` and `TernWire`.
  private static let sdkAllowedModules: Set<String> = ["TernCore", "TernWire"]

  /// The condition of the files of `Sources/TernSDK` that call the system: the
  /// platforms with a tty, so that they compile to nothing for iOS and WebAssembly.
  private static let ttyPlatforms = "os(macOS) || os(Linux) || os(Windows)"

  /// The modules files of `Sources/TernSDK` may import inside ``ttyPlatforms``:
  /// `Foundation` for the process's environment (`ProcessInfo`) and the `tmux` program
  /// (`Process`, the `PATH` search and a pipe) in `Connect.swift`, the recording's wall
  /// clock in `SessionRecorder+File.swift` and the tty's reading thread in `Tty.swift`,
  /// and `CTernTty`, the package's C target, for the tty's system calls (`Tty.swift`)
  /// and the recording file's open, write and close (`SessionRecorder+File.swift`).
  /// `Session+Connect.swift` imports `TernCore` and `TernWire` alone: it takes the
  /// environment, `tmux` and the `Tty` from `Connect.swift` and `Tty.swift` inside
  /// ``ttyPlatforms``, and outside them its `connect(_:)` gives nil. Its `connect` over
  /// the caller's terminal is built everywhere, from `Handshake.swift`, which imports
  /// `TernCore` alone and is outside ``ttyPlatforms``.
  private static let sdkExceptions: [String: Exception] = [
    "CTernTty": Exception(
      files: ["SessionRecorder+File.swift", "Tty.swift"], condition: ttyPlatforms),
    "Foundation": Exception(
      files: ["Connect.swift", "SessionRecorder+File.swift", "Tty.swift"],
      condition: ttyPlatforms),
  ]

  /// The words that may come between an import's attributes and `import`.
  private static let accessLevels: Set<Substring> = [
    "fileprivate", "internal", "package", "private", "public",
  ]

  /// The kinds of declaration an import may name in place of a whole module.
  private static let importKinds: Set<Substring> = [
    "class", "enum", "func", "let", "protocol", "struct", "typealias", "var",
  ]

  /// The folder of the sources of `target`, three folders above this file is the
  /// package's root.
  private static func sourceFolder(_ target: String) -> URL {
    URL(filePath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appending(path: "Sources/\(target)")
  }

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
        if let parsed = parsedImport(statement) {
          imports.append((number + 1, parsed.module, conditions, parsed.modifiers))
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
  /// so an import written inside one is not read; a line keeps its place. What an
  /// interpolation holds, `\(…)`, is code: it stays, with the strings, comments and
  /// parentheses inside it read as anywhere else. A line ends at any newline, `\r\n`
  /// included, which is one `Character`.
  private static func code(of source: String) -> [String] {
    /// What the scanner is inside of, the innermost last.
    enum Frame {
      /// A string literal: how many `#`s open it and close it, and whether it spans lines.
      case string(hashes: Int, multiline: Bool)
      /// An interpolation, with the parentheses opened in it and not yet closed.
      case interpolation(parentheses: Int)
    }
    var lines: [String] = []
    var line = ""
    var inBlockComment = 0
    var frames: [Frame] = []
    var characters = Array(source)[...]
    while let character = characters.popFirst() {
      let next = characters.first
      if character.isNewline {
        lines.append(line)
        line = ""
        if case .string(_, false)? = frames.last {
          frames.removeLast()
        }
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
      if case .string(let count, let multiline)? = frames.last {
        let hashes = Array(repeating: Character("#"), count: count)
        let quotes = Array(repeating: Character("\""), count: multiline ? 3 : 1)
        if character == "\\", characters.starts(with: hashes) {
          // An escape: a backslash and as many `#`s as opened the string. `(` after
          // them opens an interpolation; any other escaped character is skipped, unless
          // it ends the line.
          characters.removeFirst(hashes.count)
          if characters.first == "(" {
            characters.removeFirst()
            frames.append(.interpolation(parentheses: 0))
          } else if let escaped = characters.first, !escaped.isNewline {
            characters.removeFirst()
          }
        } else if character == quotes[0],
          characters.starts(with: quotes.dropFirst() + hashes)
        {
          characters.removeFirst(quotes.count - 1 + hashes.count)
          frames.removeLast()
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
      default:
        if case .interpolation(let open)? = frames.last {
          if character == "(" {
            frames[frames.count - 1] = .interpolation(parentheses: open + 1)
          } else if character == ")" && open == 0 {
            frames.removeLast()
            continue
          } else if character == ")" {
            frames[frames.count - 1] = .interpolation(parentheses: open - 1)
          }
        }
        // A string literal opens with any number of `#`s, then `"` or `"""`.
        let hashes = character == "#" ? 1 + characters.prefix { $0 == "#" }.count : 0
        let quote = hashes == 0 ? character : characters.dropFirst(hashes - 1).first
        guard quote == "\"" else {
          line.append(character)
          continue
        }
        characters.removeFirst(hashes)
        let multiline = characters.prefix(2) == ["\"", "\""]
        characters.removeFirst(multiline ? 2 : 0)
        frames.append(.string(hashes: hashes, multiline: multiline))
      }
    }
    lines.append(line)
    return lines
  }

  /// The module `statement` imports, or nil for a statement that is not an import. A
  /// `#if` line, which only tests whether a module can be imported, is not one.
  private static func importedModule(_ statement: Substring) -> String? {
    parsedImport(statement)?.module
  }

  /// The module `statement` imports and the attributes and access level written before
  /// `import`, or nil for a statement that is not an import.
  private static func parsedImport(_ statement: Substring)
    -> (module: String, modifiers: [String])?
  {
    var words = statement.split(whereSeparator: \.isWhitespace)[...]
    var modifiers: [String] = []
    while let first = words.first, first.hasPrefix("@") || accessLevels.contains(first) {
      modifiers.append(String(first))
      words.removeFirst()
    }
    guard words.popFirst() == "import" else {
      return nil
    }
    if let kind = words.first, importKinds.contains(kind) {
      words.removeFirst()
    }
    return words.first?.split(separator: ".").first.map { (String($0), modifiers) }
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
      if !exception.files.contains(file) {
        let files = exception.files.sorted().joined(separator: ", ")
        return "\(found.line): \(found.module), which only \(files) may import"
      }
      if !found.conditions.contains(exception.condition) {
        return "\(found.line): \(found.module), outside #if \(exception.condition)"
      }
      // Anything but a plain or `internal` import would show the module to a consumer
      // of `TernWire`, or to the compiler in some other way than the file's own.
      let shown = found.modifiers.filter { $0 != "internal" }
      if !shown.isEmpty {
        return "\(found.line): \(found.module), imported \(shown.joined(separator: " "))"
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

  /// The Swift files of `Sources/<target>` with their names and their text; the
  /// expectation that there are some fails a folder that moved or emptied.
  private static func sources(of target: String) throws -> [(file: String, text: String)]
  {
    let folder = sourceFolder(target)
    let files = try #require(
      FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil),
      "No sources at \(folder.path)")
    var sources: [(file: String, text: String)] = []
    for case let file as URL in files where file.pathExtension == "swift" {
      sources.append(
        (file.lastPathComponent, try String(contentsOf: file, encoding: .utf8)))
    }
    #expect(!sources.isEmpty, "No Swift sources in \(folder.path)")
    return sources
  }

  /// The imports of the sources of `target` that `allowed` and `exceptions` do not
  /// allow, as `file:line: module`.
  private static func offenders(
    inTarget target: String, allowed: Set<String>, exceptions: [String: Exception]
  ) throws -> [String] {
    try sources(of: target).flatMap { source in
      Self.offenders(
        in: source.text, file: source.file, allowed: allowed, exceptions: exceptions
      ).map { "\(source.file):\($0)" }
    }
  }

  /// The lines of `source` that hold a backslash outside a comment or a string, as
  /// `line: text`. There a backslash begins a key path, which Embedded Swift refuses,
  /// or sits in a regex literal, `/\d+/` or `#/\d+/#`, which it refuses too: it has no
  /// `Regex`, though WebAssembly's WASI SDK builds one and no import is needed to write
  /// one. The scanner does not tell a regex literal from a division, so it reports the
  /// backslash and not the literal. The sources hold no regex literal, and a backslash
  /// that is not a key path would need telling apart here.
  private static func keyPaths(in source: String) -> [String] {
    code(of: source).enumerated().compactMap { number, line in
      line.contains("\\")
        ? "\(number + 1): \(line.trimmingCharacters(in: .whitespaces))" : nil
    }
  }

  @Test(.computeBound)
  func `TernWire imports nothing but CryptoKit, in one file, where it exists`()
    throws
  {
    let offenders = try Self.offenders(
      inTarget: "TernWire", allowed: Self.allowedModules, exceptions: Self.exceptions)
    #expect(
      offenders.isEmpty,
      "TernWire imports nothing but CryptoKit, in one file, where it exists, but:\n\(offenders.joined(separator: "\n"))"
    )
  }

  @Test(.computeBound) func `TernCore imports nothing but TernWire`() throws {
    let offenders = try Self.offenders(
      inTarget: "TernCore", allowed: Self.coreAllowedModules, exceptions: [:])
    #expect(
      offenders.isEmpty,
      "TernCore imports nothing but TernWire, but:\n\(offenders.joined(separator: "\n"))")
  }

  @Test(.computeBound)
  func `TernSDK imports nothing but TernCore and TernWire, but in its tty's files`()
    throws
  {
    let offenders = try Self.offenders(
      inTarget: "TernSDK", allowed: Self.sdkAllowedModules,
      exceptions: Self.sdkExceptions)
    #expect(
      offenders.isEmpty,
      "TernSDK imports nothing but TernCore and TernWire, but:\n\(offenders.joined(separator: "\n"))"
    )
  }

  @Test func `TernSDK's tty files import Foundation only on the platforms with a tty`() {
    let gated = "#if os(macOS) || os(Linux) || os(Windows)\nimport Foundation\n#endif\n"
    let offenders = { (source: String, file: String) in
      Self.offenders(
        in: source, file: file, allowed: Self.sdkAllowedModules,
        exceptions: Self.sdkExceptions)
    }
    #expect(offenders(gated, "Tty.swift").isEmpty)
    #expect(
      offenders("import Foundation\n", "Tty.swift")
        == ["1: Foundation, outside #if os(macOS) || os(Linux) || os(Windows)"])
    #expect(
      offenders(gated, "Session+Connect.swift")
        == [
          "2: Foundation, which only Connect.swift, SessionRecorder+File.swift, Tty.swift may import"
        ])
    #expect(
      offenders("import Foundation\n", "Connect.swift")
        == ["1: Foundation, outside #if os(macOS) || os(Linux) || os(Windows)"])
    #expect(offenders(gated, "Connect.swift").isEmpty)
    #expect(
      offenders(gated, "Session.swift")
        == [
          "2: Foundation, which only Connect.swift, SessionRecorder+File.swift, Tty.swift may import"
        ])
  }

  @Test func `TernWire and TernCore pass no key path, which Embedded Swift refuses`()
    throws
  {
    var offenders: [String] = []
    for target in ["TernWire", "TernCore"] {
      for source in try Self.sources(of: target) {
        offenders += Self.keyPaths(in: source.text).map { "\(source.file):\($0)" }
      }
    }
    #expect(
      offenders.isEmpty,
      "TernWire and TernCore pass no key path, but:\n\(offenders.joined(separator: "\n"))"
    )
  }

  @Test func `a key path is found in code and in an interpolation, and none in a string`()
  {
    let source = ##"""
      let names = items.map(\.name)
      let path = \Item.name
      let nested = items.sorted(by: \.owner.name)
      // items.map(\.name)
      /* items.map(\.name) */
      let text = "items.map(\.name) and \(value)"
      let raw = #"items.map(\.name) and \#(value)"#
      let multiline = """
        items.map(\.name)
        """
      let closure = items.map { $0.name }
      let interpolated = "\(items.map(\.name)) and \(count)"
      let inner = "a \(format("b \(items.map(\.id))")) c"
      let block = """
        \(items.map(\.name))
        """
      let harmless = "\(items.map { $0.name }) and \\ (\(count)"
      let digits = /\d+/
      let rawDigits = #/\d+/#
      """##
    // The regex literals are reported: a backslash is, and the scanner reads no literal.
    #expect(
      Self.keyPaths(in: source).map { $0.prefix { $0 != ":" } }
        == ["1", "2", "3", "12", "13", "15", "18", "19"])
    #expect(
      Self.keyPaths(in: source).first == "1: let names = items.map(\\.name)")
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
        "#if canImport(CryptoKit)\n  internal import CryptoKit\n#endif\nstruct S {}\n",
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

  @Test func `CryptoKit is refused when imported with an attribute or an access level`() {
    let file = "CryptoKitSHA256.swift"
    let cases: [(written: String, shown: String)] = [
      ("public import CryptoKit", "public"),
      ("package import CryptoKit", "package"),
      ("@_exported import CryptoKit", "@_exported"),
      ("@_exported public import CryptoKit", "@_exported public"),
      ("@preconcurrency import CryptoKit", "@preconcurrency"),
      ("@_spi(Testing) internal import CryptoKit", "@_spi(Testing)"),
    ]
    for (written, shown) in cases {
      #expect(
        Self.cryptoKitOffenders(
          "#if canImport(CryptoKit)\n\(written)\n#endif\n", file: file)
          == ["2: CryptoKit, imported \(shown)"],
        "\(written)")
    }
    #expect(
      Self.cryptoKitOffenders(
        "#if canImport(CryptoKit)\ninternal import CryptoKit\n#endif\n", file: file
      ).isEmpty)
  }

  @Test func `an import after a raw string with a quote and a backslash is found`() {
    let source = ##"let s = #"a\"#; import Foundation"## + "\n"

    #expect(Self.importedModules(in: source) == ["Foundation"])
    #expect(
      Self.importedModules(in: ###"let s = ##"a\"#"##; import Foundation"###)
        == ["Foundation"])
  }

  @Test func `an import after a multi-line raw string with quotes in it is found`() {
    let source = ##"""
      let s = #"""
        text
        """
        still text
        \#"""
        import Combine
        """#
      import Foundation
      """##

    #expect(Self.importedModules(in: source) == ["Foundation"])
  }

  @Test func `an import inside a raw string is not found, whatever it escapes`() {
    let source = ##"""
      let a = #"quote \#" ; import Combine"#
      let b = ##"one # and "# ; import AppKit"##
      let c = #"""
        \#
        import UIKit
        """#
      import Foundation
      """##

    #expect(Self.importedModules(in: source) == ["Foundation"])
  }
}
