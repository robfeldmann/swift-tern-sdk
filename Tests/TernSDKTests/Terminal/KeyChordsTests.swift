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
