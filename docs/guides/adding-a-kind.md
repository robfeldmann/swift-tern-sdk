---
type: guide
description: How a kind of the reference becomes a type of TernSDK, its props modifiers, its handlers kept beside the nodes, and the rules a later closure handler depends on
---

# Adding a kind

`TernSDK` has one type for each kind of the reference (`spec/elements/`), named as the reference names it (`Col`, `Button`), with SwiftUI's labels and modifier names. Foundation's `Calendar`, `Date` and `Progress` take the suffix `View`; an HTML tag is a lowercase type written as the tag (`p`, `input`). The kinds live in `Sources/TernSDK/Kinds/`, one file for each group of the reference.

## The type

1. Declare `public struct <Kind><Action>: Element` with one stored property, `public var anyElement: AnyElement<Action>`. Nothing else is stored: every prop, child and handler lives in `anyElement`.
2. Make the node in each initializer: `AnyElement(kind: "<kind>")`, or with `children:` from an `@ElementBuilder<Action> content` closure, and with `slots:` for a prop that holds a node's id (`Card`'s `head` and `end`). Set each prop with `anyElement.set("<prop>", value)`, which leaves a `nil` value out. A slot's child is keyed by its slot's name, so the slot names are keys the kind's children may not take, and the type's documentation comment lists them (`Card`: `end` and `head`; see [Ids](#ids)).
3. Give the initializer the prop the kind cannot go without (a button's label, a text's string) as an unlabeled first argument, and every other prop a label SwiftUI uses for the same thing (`alignment:`, `spacing:`) or the reference's name.
4. Write a modifier for each remaining prop of this kind alone: `public func <name>(_ value: …) -> Self { setting("<prop>", value) }`. A prop every kind takes (`id`, `tone`, `hidden`, `frame`) is already a modifier on `Element` in `Modifiers.swift`.
5. A prop takes a type that conforms to `PropValue`, the module's internal protocol of a value as the wire carries it (`json`): `Bool`, `Double`, `Int`, `String`, `JSONValue` and an array of these already do. A prop whose values are a closed list of names is a `NamedValue` in `PropValues.swift` that also conforms to `PropValue` (`struct Tone: NamedValue, PropValue`), with a static property for each name the reference lists, so a new name from the terminal is still a value. Its name is never a kind's name, since each kind is a type of the same module: check it against `spec/elements/index.md` (a card's `status` is `WorkStatus`, as `status` is a kind). A set of values several kinds share is one type, and a kind added later adds the values its page lists to it (`WorkStatus` serves `card`, `tool`, `agent` and `trace`).
6. A prop value is plain data: every public prop-value type is `Hashable` and `Sendable` (`NamedValue` refines both; `Basis`, `Extent`, `MenuItem` and `Tab` declare them), so a program can compare, keep and send the values it builds a view from. Only nodes, pages, the rendering and the handler table promise nothing ([What no kind promises](#what-no-kind-promises)).

Every public declaration has a documentation comment that names the prop or kind it sets in backticks, in the protocol's terms.

Inside an extension of `Array`, `Sequence` or `Collection`, `Element` names the collection's element, not the protocol: write `TernSDK.Element` there, as a helper that turns a list of models into a view must (`extension Array where Element == Build { func view() -> some TernSDK.Element<AppAction> }`), and `Self.Element` for the collection's (`PropValues.swift`). The protocol's documentation comment says so.

## Handlers

What a handler sends is the program's `Action`. A handler is never stored in a node's props: `anyElement.handle(trigger, reaction)` records it beside the node, and `Page.render()` returns the nodes and a table of handlers keyed by the reconciler's ids.

- A kind without children may take `action:` in its initializer (`Button("Refresh", action: .refresh)`), as `.click` with `.send(action)`.
- A kind with children takes a handler only as a modifier (`.onClick(.refresh)` on a `Card`), never as an initializer argument, so a closure handler added later is a new overload of the modifier and not a second trailing closure beside `content`.
- An event that carries a value takes a function from that value to an action (`Tabs.onSelect { .tab($0) }`), written with `modified { $0.handle(.event(<event>), .derive { … }) }`.
- Of two handlers on one node for the same event, the later wins: a kind's own `action:` is a handler given first, so a modifier after it replaces it. Each handler modifier says so in its documentation comment.
- The acts the terminal runs itself never reach a handler of the `action` event: `copy`, `open` and `zoom` send no event, and `toggle`, `select` and `activate` send events of their own names (the table in `protocol/input.md`). A modifier that answers one of these names answers its own event, as `Tabs.onSelect` answers `select`.
- Some events name another node than the one a reader expects, and a handler answers the event on the node it names. A `list`'s `select` and `activate` carry the list's id, with the item in `item` (`protocol/input.md`, "Pointer actions"), as a `table`'s carry the table's, so their handler is a modifier of `List` or `Table`, never of an item or a row. A kind whose events work this way says so in the documentation comment of its handler modifier.

## Ids

A node's id is its parent's id, a `.`, and its key, else its place among its siblings: `SurfaceRegions.childID`, the reconciler's own rule. Sibling ids must differ, and the reconciler reports two that do not (`duplicateID`); `TernSDK` adds no check of its own, and `id(_:)` says what collides in its documentation comment:

- A key that is a slot's name: a slot's child is keyed by its slot's name, so a kind's slot names are keys its children may not take (`card`: `end` and `head`). A kind with slots lists them in the documentation comment of its type.
- A key that is an unkeyed sibling's place: `.id(0)`, or `.id("0")`, beside an unkeyed first child.
- Two siblings with the same key.

A key holding a `.` reads as more than one component of an id, so `"a.b"` beside a sibling keyed `a` with a child keyed `b` gives two nodes the same id, which no check finds, and the later node's handlers answer the events of both. Neither the TypeScript SDK nor the reference refuses a `.` in a key, so `TernSDK` does not either, and `id(_:)` says so.

## What no kind promises

No kind conforms to `Codable`, `Equatable`, `Hashable` or `Sendable`, and nothing asks any of these of `Action`: a closure handler, which a later release adds, holds a closure, and none of these conformances survives one. A test compares the lowered nodes (`Page.render().regions`) and the action a handler gives for an event (`Rendering.action(for:)`), never two kinds.

## Text among children

A string among a node's children is a `text` child. `ElementBuilder` takes it as `some StringProtocol`, never as `String`: with a concrete `String` overload, a misspelled action in a container's handler modifier is reported on a correct node higher in the page, as a conversion to `String`, on Swift 6.3 and 6.4.

Text made of styled spans (the `text` kind's `spans`) is not written yet: this release has no `Span` type, and `Text` takes a plain string (`text`). The pick writes it as the sketch did, a `Text` of `Span` values (`Text(Span("2 min", .muted), Span(" ago"))`), and a kind that holds spans (a `kv` item's value, a table cell) takes them the same way.

## Its test

`Tests/TernSDKTests/RenderTests.swift` writes a page of the kinds and compares what it lowers to with the nodes written by hand, and the action each handler gives for its event. A new kind joins that page, or a test of its own when it has a handler of a sort the page holds none of.
