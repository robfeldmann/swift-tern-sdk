import CustomDump
import Testing

@testable import TernSDK

/// Chords: whether a key is one, what it is called, and what it types.
@Suite(.timeLimit(.minutes(1)))
struct KeyChordsTests {
  @Test
  func `a key with Control held is the chord ctrl+c and not the chord c`() {
    // The Rust doctest of `Key::is`.
    let key = Key(name: "c", text: nil, modifiers: .control)
    #expect(key.matches("ctrl+c"))
    #expect(!key.matches("c"))
  }

  @Test
  func `modifiers match exactly, in any order, with cmd and super for meta`() {
    let key = Key(name: "tab", text: nil, modifiers: [.shift, .control, .command])
    #expect(key.matches("ctrl+shift+meta+tab"))
    #expect(key.matches("meta+shift+ctrl+tab"))
    #expect(key.matches("cmd+ctrl+shift+tab"))
    #expect(key.matches("super+ctrl+shift+tab"))
    #expect(!key.matches("ctrl+shift+tab"))
    #expect(!key.matches("alt+ctrl+shift+meta+tab"))
    #expect(!Key(name: "tab", text: nil, modifiers: []).matches("shift+tab"))
  }

  @Test
  func
    `the plus key is the chord ctrl++, and a name that is not a modifier ends the chord`()
  {
    let plus = Key(name: "+", text: nil, modifiers: .control)
    #expect(plus.matches("ctrl++"))
    #expect(!plus.matches("ctrl+"))
    #expect(Key(name: "+", text: "+", modifiers: []).matches("+"))
    #expect(!Key(name: "x", text: nil, modifiers: []).matches("foo+x"))
  }

  @Test
  func `control, option and command are read as ctrl, alt and meta`() {
    let control = Key(name: "c", text: nil, modifiers: .control)
    #expect(control.matches("control+c"))
    #expect(!control.matches("option+c"))
    #expect(!control.matches("command+c"))
    let option = Key(name: "c", text: nil, modifiers: .option)
    #expect(option.matches("option+c"))
    #expect(!option.matches("control+c"))
    #expect(!option.matches("command+c"))
    let command = Key(name: "c", text: nil, modifiers: .command)
    #expect(command.matches("command+c"))
    #expect(!command.matches("control+c"))
    #expect(!command.matches("option+c"))
  }

  @Test
  func `the new words mix with the old ones in any order`() {
    let key = Key(name: "b", text: nil, modifiers: [.control, .option])
    #expect(key.matches("control+alt+b"))
    #expect(key.matches("ctrl+option+b"))
    #expect(key.matches("option+ctrl+b"))
    #expect(key.matches("alt+control+b"))
    #expect(!key.matches("control+b"))
    #expect(!key.matches("control+option+shift+b"))
    let all = Key(
      name: "tab", text: nil, modifiers: [.control, .option, .shift, .command])
    #expect(all.matches("command+shift+option+control+tab"))
    #expect(all.matches("control+alt+shift+cmd+tab"))
  }

  @Test
  func `a modifier named twice, by one word or two, is named once`() {
    let control = Key(name: "c", text: nil, modifiers: .control)
    #expect(control.matches("ctrl+control+c"))
    #expect(control.matches("control+control+c"))
    #expect(control.matches("ctrl+ctrl+c"))
    #expect(!control.matches("ctrl+control+alt+c"))
    let command = Key(name: "c", text: nil, modifiers: .command)
    #expect(command.matches("meta+cmd+super+command+c"))
  }

  @Test
  func `a key named like a modifier word is that word only as the last one`() {
    // As with `ctrl`: only a word followed by `+` is a modifier, and the last word is
    // the name.
    for word in ["ctrl", "control", "alt", "option", "shift", "meta", "command"] {
      let named = Key(name: word, text: nil, modifiers: [])
      #expect(named.matches(word))
      #expect(!named.matches("shift+\(word)"))
      let held = Key(name: word, text: nil, modifiers: .control)
      #expect(held.matches("ctrl+\(word)"))
      #expect(held.matches("control+\(word)"))
      #expect(!held.matches(word))
    }
    #expect(!Key(name: "c", text: nil, modifiers: .control).matches("control"))
    #expect(!Key(name: "c", text: nil, modifiers: []).matches("option+c"))
  }

  @Test
  func `a modifier word is lowercase, and a misspelled one is part of the name`() {
    let control = Key(name: "c", text: nil, modifiers: .control)
    #expect(!control.matches("Control+c"))
    #expect(!control.matches("CONTROL+c"))
    #expect(!control.matches("controls+c"))
    #expect(!control.matches("ctr+c"))
    #expect(!Key(name: "c", text: nil, modifiers: .option).matches("Option+c"))
    #expect(!Key(name: "c", text: nil, modifiers: .command).matches("Command+c"))
    #expect(!Key(name: "c", text: nil, modifiers: []).matches("opt+c"))
  }

  @Test
  func `the new words do not change how a key is written`() {
    let key = Key(name: "b", text: nil, modifiers: [.control, .option, .command])
    #expect(key.description == "ctrl+alt+meta+b")
    #expect(key.matches("control+option+command+b"))
  }

  @Test
  func `a key is written as its chord, with its modifiers in a fixed order`() {
    let key = Key(
      name: "right", text: nil, modifiers: [.command, .shift, .option, .control])
    #expect(key.description == "ctrl+alt+shift+meta+right")
    #expect(Key(name: "escape", text: nil, modifiers: []).description == "escape")
    #expect(key.matches(key.description))
  }

  @Test
  func `a key types its text unless Control, Option or Command is held or it is a paste`()
  {
    #expect(Key(name: "a", text: "a", modifiers: []).typed == "a")
    #expect(Key(name: "a", text: "A", modifiers: .shift).typed == "A")
    #expect(Key(name: "enter", text: nil, modifiers: []).typed == nil)
    #expect(Key(name: "a", text: "a", modifiers: .control).typed == nil)
    #expect(Key(name: "a", text: "å", modifiers: .option).typed == nil)
    #expect(Key(name: "a", text: "a", modifiers: .command).typed == nil)
    #expect(Key(name: "paste", text: "pasted", modifiers: []).typed == nil)
  }
}
