extension Key {
  /// What the key types, or nil when it types nothing: a key with Control, Option or
  /// Command held types nothing, and a paste is not typed.
  public var typed: String? {
    if !modifiers.isDisjoint(with: [.control, .option, .command]) || name == "paste" {
      return nil
    }
    return text
  }

  /// Whether this is the chord `chord`: modifiers and a name joined by `+` (`ctrl+c`,
  /// `shift+tab`, `escape`, `ctrl++`), every modifier matching exactly.
  ///
  /// The modifiers are `ctrl`, `alt`, `shift` and `meta` (also written `cmd` or `super`),
  /// in any order; the name is what is left after them, compared as the scalars it is
  /// made of. A key with a modifier the chord does not name is not that chord, and the
  /// chord `c` is not `ctrl+c`.
  public func matches(_ chord: String) -> Bool {
    var wanted: Modifiers = []
    var name = chord.unicodeScalars[...]
    while let plus = name.firstIndex(of: "+") {
      let modifier: Modifiers
      switch String(name[..<plus]) {
      case "ctrl": modifier = .control
      case "alt": modifier = .option
      case "shift": modifier = .shift
      case "meta", "cmd", "super": modifier = .command
      default: modifier = []
      }
      if modifier.isEmpty {
        break
      }
      wanted.formUnion(modifier)
      name = name[name.index(after: plus)...]
    }
    return self.name.unicodeScalars.elementsEqual(name) && modifiers == wanted
  }
}

extension Key: CustomStringConvertible {
  /// The key as a chord, `ctrl+alt+shift+meta+` for each modifier held, then its name:
  /// `ctrl+right`, `shift+a`, `escape`.
  public var description: String {
    var chord = ""
    for (modifier, prefix) in [
      (Modifiers.control, "ctrl+"), (.option, "alt+"), (.shift, "shift+"),
      (.command, "meta+"),
    ] where modifiers.contains(modifier) {
      chord += prefix
    }
    return chord + name
  }
}
