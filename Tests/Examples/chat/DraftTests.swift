import CustomDump
import TernSDK
import Testing

@testable import chat

/// A paste of `text`, as the terminal sends it.
private func paste(_ text: String) -> Key {
  Key(name: "paste", text: text)
}

/// A key that is only its name, such as an arrow or Backspace.
private func press(_ name: String) -> Key {
  Key(name: name)
}

@Test func `a draft deletes and inserts whole code points, keeping a combining mark`() {
  var draft = Draft()
  draft.edit(paste("A😀界e\u{301}"))
  draft.edit(press("home"))
  draft.edit(press("right"))
  draft.edit(press("delete"))
  expectNoDifference(draft, Draft(text: "A界e\u{301}", cursor: 1))
  draft.edit(press("right"))
  draft.edit(press("backspace"))
  draft.edit(paste("🙂"))
  expectNoDifference(draft, Draft(text: "A🙂e\u{301}", cursor: 3))
}

@Test func `a draft's caret steps over a surrogate pair, and backspace takes it whole`() {
  var draft = Draft()
  draft.edit(paste("a😀界"))
  expectNoDifference(draft, Draft(text: "a😀界", cursor: 4))
  draft.edit(press("left"))
  expectNoDifference(draft, Draft(text: "a😀界", cursor: 3))
  draft.edit(press("backspace"))
  expectNoDifference(draft, Draft(text: "a界", cursor: 1))
  draft.edit(press("delete"))
  expectNoDifference(draft, Draft(text: "a", cursor: 1))
}

@Test func `a composer edits by code point and reports its caret in UTF-16`() throws {
  var chat = Chat()
  let typed = chat.handle(paste("a😀é"))
  let moved = chat.handle(press("left"))
  #expect(typed && moved)
  expectNoDifference(chat.draft, Draft(text: "a😀é", cursor: 3))
  let pasted = chat.handle(paste("界"))
  #expect(pasted)
  expectNoDifference(chat.draft, Draft(text: "a😀界é", cursor: 4))
  let editor = try #require(chat.page().render().regions.dock?.children.first)
  #expect(editor.id == "dock.ed")
  #expect(editor.props["cursor"] == .integer(4))
  #expect(editor.props["text"] == .string("a😀界é"))
  let stepped = chat.handle(press("left"))
  #expect(stepped)
  expectNoDifference(chat.draft, Draft(text: "a😀界é", cursor: 3))
  let steppedEditor = try #require(chat.page().render().regions.dock?.children.first)
  #expect(steppedEditor.props["cursor"] == .integer(3))
  let returned = chat.handle(press("right"))
  #expect(returned)
  expectNoDifference(chat.draft, Draft(text: "a😀界é", cursor: 4))
  let erased = chat.handle(press("backspace"))
  #expect(erased)
  expectNoDifference(chat.draft, Draft(text: "a😀é", cursor: 3))
  let deleted = chat.handle(press("delete"))
  #expect(deleted)
  expectNoDifference(chat.draft, Draft(text: "a😀", cursor: 3))
}

@Test func `pasted emoji moves the caret by code point, with UTF-16 cursors`() {
  var draft = Draft()
  draft.edit(paste("a😀漢"))
  expectNoDifference(draft, Draft(text: "a😀漢", cursor: 4))
  draft.edit(press("left"))
  draft.edit(press("left"))
  expectNoDifference(draft, Draft(text: "a😀漢", cursor: 1))
  draft.edit(press("right"))
  #expect(draft.cursor == 3)
  draft.edit(press("backspace"))
  expectNoDifference(draft, Draft(text: "a漢", cursor: 1))
  draft.edit(paste("😀"))
  draft.edit(press("left"))
  draft.edit(press("delete"))
  expectNoDifference(draft, Draft(text: "a漢", cursor: 1))
  draft.edit(press("home"))
  draft.edit(press("left"))
  #expect(draft.cursor == 0)
  draft.edit(press("end"))
  draft.edit(press("right"))
  #expect(draft.cursor == 2)
}
