---
type: guide
description: How a kind of the reference becomes a type of TernSDK, where each page's kinds live, the spans, keys and shared values they take, their handlers kept beside the nodes, and the test that compares a page with its recording
---

# Adding a kind

`TernSDK` has one type for each kind of the reference (`spec/elements/`), named as the reference names it (`Col`, `Button`), with SwiftUI's labels and modifier names. Foundation's `Calendar`, `Date` and `Progress` take the suffix `View` (`CalendarView`, `DateView`, `ProgressView`), as no other kind does; an HTML tag is a lowercase function named as the tag (`p { "Saved" }`, `input(type: .radio)`), not a type, so the `el` page's `span` tag is `span` and leaves `TextSpan` to spans.

Two kinds are not in the reference, and `BuilderCoverageTests` and `KindNamesTests` hold neither, since Tern's `hello` lists neither and they are outside `Kind.reference`. Each is held by a test of its own, which compares its node with the one a real program sends and gives its handlers the payloads a terminal sends:

- `Doc`, omp's and the wire's (`Kind.doc`, `DocProps`): a text kind, in `Sources/TernSDK/Kinds/Text+Doc.swift` with its values and in `Tests/TernSDKTests/DocTests.swift`, which compares its node with the one omp's plan review sends (`DocumentShapesTests`) and the one the TypeScript SDK's test expects.
- `Shell`, omp's and the SDKs' (each of Stencil's SDKs builds it): a work kind, since it draws a shell command as a `tool` does, in `Sources/TernSDK/Kinds/Work+Shell.swift` and `Tests/TernSDKTests/ShellTests.swift`, which compares its node with the one omp's `bash` call sends (a copy of the node in swift-tsp's `omp-19.4.1-bash-running` recording). `TernWire` has no `Kind` constant for it, so the builder writes `AnyElement(kind: "shell")`; a package that wants the name declares its own `Kind.shell`. Its `presentation`, the producer's own analysis of the command, is a `JSONValue` the SDK neither makes nor reads, and it has no handler of its own: its controls send `action` events of the act `shell-viz`, which `onAction("shell-viz")` answers.

Every other kind is written with its page of the reference, the page's TypeScript source (`scripts/elements/<page>.ts` in `swift-tsp`, with `page.ts` and `program.ts`) and the test helper `RecordedPage`, and needs nothing else.

## One file per page

Each page of the reference has these files, and a kind's code goes in its page's, so adding or changing a kind edits no other page's file:

| What                                | Where                                                                            |
| ----------------------------------- | -------------------------------------------------------------------------------- |
| The page's kinds                    | `Sources/TernSDK/Kinds/<Page>.swift` (`Layout.swift`: `Col`, `Row`, `Card`)      |
| The value types only its kinds take | `Sources/TernSDK/Kinds/<Page>Values.swift` (`LayoutValues.swift`: `CardVariant`) |
| Its tests                           | `Tests/TernSDKTests/<Page>PageTests.swift`                                       |

`<Page>` is the page's file name in `spec/elements/` with a capital: `Chrome`, `Data`, `El`, `Input`, `Layout`, `Lists`, `Motion`, `Text`, `Work`. A page that needs more than one file of kinds adds `Kinds/<Page>+<Topic>.swift`, still its own.

Adding or changing a kind does not edit what the pages share: `AGENTS.md`, another page's files, `Answering.swift`, `BuilderCoverageTests.swift`, `docs/index.md`, `docs/log.md`, `Element.swift`, `ElementBuilder.swift`, `Handlers.swift`, `Modifiers.swift`, `Package.swift`, `Page.swift`, `PropValues.swift`, `RecordedPage.swift` or `Spans.swift`. What a kind needs there (a shared value, a common modifier, a fix to the helper) is a change to that file for every page that needs it, made on its own; until then the prop is set with `.prop("<name>", <json>)`.

A kind outside the reference's pages is the exception to `AGENTS.md` and `docs/log.md`: `AGENTS.md` and this guide name each such kind, and it gets its line in `docs/log.md`.

## The type

1. Declare `public struct <Kind><Action>: Element` with one stored property, `public var anyElement: AnyElement<Action>`. Nothing else is stored: every prop, child and handler lives in `anyElement`.
2. Make the node in each initializer: `AnyElement(kind: "<kind>")`, or with `children:` from an `@ElementBuilder<Action> content` closure, and with `slots:` for a prop that holds a node's id ([Slots](#slots)). Set each prop with `anyElement.set("<prop>", value)`, which leaves a `nil` value out.
3. Give the initializer the prop the kind cannot go without (a button's label, a text's string) as an unlabeled first argument, and every other prop a label SwiftUI uses for the same thing (`alignment:`, `spacing:`) or the reference's name.
4. Write a modifier for each remaining prop of this kind alone: `public func <name>(_ value: …) -> Self { setting("<prop>", value) }`. A prop every kind takes (`id`, `tone`, `mark`, `hidden`, `frame`, `help`, `link`, `role`, `gestures`) is already a modifier on `Element` in `Modifiers.swift`; `.prop(_:_:)` sets any prop the SDK has no modifier for. A `nil` removes a prop, given to a typed modifier (`.mark(nil)`) or to `.prop(name, nil)`. A kind whose `actions` prop is its own list (`attachment`, `message`, `picker`) keeps it against `gestures(…)`, which leaves a list as it is.
5. A prop takes a type that conforms to `PropValue`, the module's internal protocol of a value as the wire carries it (`json`): `Bool`, `Double`, `Int`, `String`, `JSONValue` and an array of these already do. A prop whose values are a closed list of names is a `NamedValue` that also conforms to `PropValue` (`struct Tone: NamedValue, PropValue`), with a static property for each name the reference lists; a name the reference does not list is written `init(rawValue:)`, so a new name from the terminal is still a value. Its name is never a kind's name, since each kind is a type of the same module: check it against `spec/elements/index.md` (a card's `status` is `WorkStatus`, as `status` is a kind). Of the named values, only `Act` and `SpanToken` take a string literal, since the program or the theme makes their names up; every other `NamedValue` takes a static member or `init(rawValue:)`, `IconName` too (a static member for each of the 190 icons the SDKs name, `app(_:)`, which takes an `AppIcon` that lists the 18 programs, `material(_:)` and `provider(_:)` for the other open families, and `init(rawValue:)` for any other name). A value type a page alone takes is named `<Kind><Prop>`, after the kind and the prop that take it (`AvatarSize`, `CardVariant`, `MeterSize`, `OverlaySize`, `TabsVariant`), never a bare `Size` or `Variant`, which another page would need too; the type of one element of a list takes the prop's singular (`PickerAction` for one of a picker's `actions`, `TabsItem` for one of a `tabs`'s `items`); two kinds of one page that share it take the first one's name (`meter` and `chart`: `MeterSize`).
6. A prop value is plain data: every public prop-value type is `Hashable` and `Sendable` (`NamedValue` refines both), so a program can compare, keep and send the values it builds a view from. A value may hold a `JSONValue`, which is `Hashable` (`TernWire/JSONValue.swift`): it hashes without recursion, from a scalar's kind and value or an array's or object's kind and count, two levels deep at most, and apart from an object's key order, so equal values hash alike and values that differ only below the second level hash alike too. Such a value takes its `Hashable` by synthesis (`CardPreview`, `ToolPreview`), with no equality or hash of its own. Only nodes, pages, the rendering and the handler table promise nothing ([What no kind promises](#what-no-kind-promises)).
7. A value that is an object on the wire (a `MenuItem` row, a `TabsItem`) builds its `json` field by field, setting a field only when it has one. Never write `condition ? .bool(true) : nil` into a `[String: JSONValue]`: `JSONValue` is `ExpressibleByNilLiteral`, so that `nil` is JSON `null` and the field goes out inside the value, where nothing removes it. Write `if condition { fields["danger"] = .bool(true) }`, or `optional.map(JSONValue.string)`.
8. The SDK declares no public protocol a program could conform its own type to for a kind's modifiers: a conforming type would take them, and the SDK promises no conformance. A modifier several kinds share (`cursor` and `readonly` on `Editor` and `Input`, `earliest` on `CalendarView` and `DateView`, `class` and `data` on `El` and `ElInput`) is declared on each kind, with its own documentation comment, and its body may live once in an internal helper (`AnyElement.setAttribute` for the `el` attributes). A build-failure case holds that a program's own type takes none of them (`own-type-with-text-field-modifiers.swift`, `el-modifiers-on-own-element.swift`).

Every public declaration has a documentation comment that names the prop or kind it sets in backticks, in the protocol's terms.

Inside an extension of `Array`, `Sequence` or `Collection`, `Element` names the collection's element, not the protocol: write `TernSDK.Element` there, as a helper that turns a list of models into a view must (`extension Array where Element == Build { func view() -> some TernSDK.Element<AppAction> }`), and `Self.Element` for the collection's (`PropValues.swift`). The protocol's documentation comment says so.

## Spans

Text made of styled runs (`spec/elements/text.md`, "Spans") is written with `TextSpan`, in `Spans.swift`:
<!-- not compiled: the forms a span is written in, with `{ … }` for a card's content -->

``` swift
Text(TextSpan("2 min", .muted), " ago")
Text(TextSpan("+12", .ins, .num), " lines")
Text(TextSpan("prod", .strong).link("https://example.com"), TextSpan("fact").cite(Citation("https://a")))
Card([TextSpan("Notes", .strong), "  draft"], meta: "updated 5 min ago") { … }
Card(item.title, meta: item.notes) { … }
```

- `TextSpan(text, tokens…)` is a run with its style tokens (`SpanToken`, the reference's list as static members; any theme or program token as a string literal), written `{"t", "s"}` with the tokens space-separated in order. `.effect(_:)` sets `fx` (`SpanEffect`), `.link(_:)` sets `href`, `.cite(_:)` adds `Citation`s (one goes out as an object, more as a list). A span with no token, effect, link or citation is a plain run, a bare string element of its list however its text is written: a literal (`" ago"`), an interpolation (`" of \(total)"`) or `TextSpan(word)`.
- A prop the reference types as "a string or spans" takes `some SpansConvertible`, declared once: `_ title: some SpansConvertible` in an initializer, `_ label: some SpansConvertible` in a modifier, and `(any SpansConvertible)? = nil` when it may be left out. `String`, `Substring`, `TextSpan`, `[TextSpan]` and `Spans` conform, so a literal, an interpolation, a `String` or `Substring` variable, one span, an array literal of spans and strings, and a `[TextSpan]` variable all go in as written. The kind sets the prop with `anyElement.set("<prop>", label.spans)` (`label?.spans` for an optional one), and it goes out in the form it was written: a `String`, `Substring`, literal or interpolation as the string; anything made of `TextSpan`s (one `TextSpan` alone, an array of one, `Spans` of runs) as a list, in which an unstyled run is a bare string element. So `Card("Files")` sends `"Files"` and `Card(TextSpan("Files"))` sends `["Files"]`, as the work page records a `tool`'s `meta` as `["+8 −1"]`. A value type with a spans field (a table cell, a `kv` value) takes `some SpansConvertible` in its initializer, stores `Spans` and writes its `json`.
- `Spans` is the stored and lowered form, and the type a helper returns when its text is a string in one case and spans in another (`func head(_ build: Build) -> Spans`); it takes a string literal, an interpolation or an array literal of spans, and `Spans(_:)` takes a string or spans.
- `Text` takes spans as arguments (`spans`), or any `SpansConvertible`: plain text as `text`, anything made of spans as `spans`, even one plain run (`Text(TextSpan("Some formulas:"))` sends `spans: ["Some formulas:"]`, as the text page records it).
- A mistake in a span is reported where it is written, on Swift 6.3 and 6.4: a misspelled token as "type 'SpanToken' has no member", a number as text as a conversion of `Int` to `String` at the argument, a number where a spans prop belongs (`Card(42)`) as "requires that 'Int' conform to 'SpansConvertible'", spans where a kind takes only a string as a conversion of `TextSpan` to `String`.

## Keys

What a `keys` prop goes out as depends on what the reference types it as, so look it up before writing the overloads. Where it allows a string or a list (a menu row's `keys`, an `input`'s), it goes out in the form it was given, as the recordings hold both: a `String` as the string, an array as a list even of one key, and two or more keys written one by one as a list. `MenuItem` and `Input` are the pattern: `.keyboardShortcut("esc")` sends `"esc"`, `.keyboardShortcut(["D"])` sends `["D"]` and `.keyboardShortcut("cmd", "enter")` sends `["cmd", "enter"]`. Where it allows only a list (a `button`'s, and the buttons of a `table`, `picker`, `tool`, `suggestions` and an `editor`, which the views read as a list and show no keycap for a string), the same three overloads exist, all of them send a list, and none is left out: `.keyboardShortcut("esc")` sends `["esc"]`, so the string is a way to write a list of one. `Button` is the pattern.

## Shared values

The value types more than one page takes are written once, in `PropValues.swift` and `Spans.swift`. A kind uses them and never declares a second type for the same values; one that is missing, or a name a type lacks, is added there for every page that takes it, and the prop is set with `.prop` until then. So when a page and another need the same value type that neither file has, neither declares it: the type goes to `PropValues.swift` and both pages use it. A value set only its page takes is its own, in `<Page>Values.swift`, named `<Kind><Prop>`, even when two of its kinds take it (`meter` and `chart` share `MeterSize`).

| Type                                                                           | The prop                                                | Pages                                                                            |
| ------------------------------------------------------------------------------ | ------------------------------------------------------- | -------------------------------------------------------------------------------- |
| `Act`                                                                          | an act a handler answers                                | all                                                                              |
| `Alignment`, `Justification`, `Spacing`                                        | `align`, `justify`, `gap`                               | layout, and the kinds that lay out children                                      |
| `Basis`, `Extent`                                                              | `basis`; `min`/`max` (`frame(minWidth:…)`)              | all; also an `image`'s, `media`'s or `ansi`'s bounds, so no `Bounds` type exists |
| `ButtonVariant`                                                                | a button's `variant`                                    | input, lists (`menu` trigger), data (`table` buttons)                            |
| `Chip`                                                                         | `{text, tone?, title?}`                                 | work (`tool`, `agent` `badges`), lists (`picker` items)                          |
| `Citation`, `TextSpan`, `SpanEffect`, `SpanToken`, `Spans`, `SpansConvertible` | spans                                                   | chrome, data, input, layout, lists, text, work                                   |
| `ControlSize`                                                                  | a control's `size`, `sm` or `md`                        | input, lists                                                                     |
| `IconAct`                                                                      | `{act, icon?, title?}`                                  | data (`attachment.actions`), work (`message.actions`)                            |
| `IconName`                                                                     | `icon`                                                  | all                                                                              |
| `Mark`, `Tone`                                                                 | `mark`, `tone`                                          | all                                                                              |
| `MenuItem`                                                                     | a menu's rows (`items`, `actions.menu`, `actions.hold`) | lists (`menu`, `menubar`), all (right-click and hold menus)                      |
| `MeterPart`, `Thresholds`                                                      | a meter's `parts`, `thresholds`                         | motion (`meter`), data (`table` meter cell)                                      |
| `Truncation`                                                                   | `truncate`                                              | text (`text`), data (`table` column)                                             |
| `WorkStatus`                                                                   | a piece of work's `status`                              | layout (`card`), work (`tool`, `trace`)                                          |

The sizes are not one type: `ControlSize` is `sm|md`, an `avatar`'s adds `xs` and `lg`, a `meter`'s and a `chart`'s are `sm|md|lg`, an `overlay`'s adds `full` and a number, and a `picker`'s is `md|lg|screen`. A `spacer`'s is `Spacing` (`none|xs|sm|md|lg`), the layout page's shared type, since the set is the same. Each other set is its page's own.

### The agent's status

An `agent`'s `status` is `AgentStatus`, the work page's own value in `WorkValues.swift` and not a shared one: `pending`, `running`, `done`, `failed`, `aborted`, `idle` and `parked`. The reference's "see above" points at the `tool` statuses (`pending` to `cancelled`, and `ask`), but the recording `tern-sdk-0.2.0-elements-work` sends all seven of `AgentStatus` and none of `error`, `cancelled` or `ask`, and both the TypeScript SDK's `AgentStatus` and the Rust SDK's (`agent_statuses_have_their_own_vocabulary`) list the same seven. A recording wins over the reference.

## Handlers

What a handler sends is the program's `Action`. A handler is never stored in a node's props: `anyElement.handle(trigger, reaction)` records it beside the node, and `Page.render()` returns the nodes and a table of handlers keyed by the reconciler's ids.

- A kind without children may take `action:` in its initializer (`Button("Refresh", action: .refresh)`), as `.click` with `.send(action)`.

- A kind with children takes a handler only as a modifier (`.onClick(.refresh)` on a `Card`), never as an initializer argument, so its closure handler is an overload of the modifier and not a second trailing closure beside `content`.

- Every handler that takes an action has a twin that takes a closure, marked `@_disfavoredOverload` so that an action wins wherever both fit (a page whose action is a function takes its closures as actions): `.onClick(.refresh)` sends, `.onClick { model.refresh() }` runs. Both call one private body that takes a `Response` (`Answering.swift`): `.send(action)` or `.run(body)`. The read loop calls the closure in its caller's isolation when it hands the event on, as `SessionInput.closureRan(from:)`, and never on its own. A new handler adds both overloads, with its kind's case in `Tests/BuildFailures/closure-handlers-page.swift`.

- Every kind already takes `onClick`, `onDoubleClick`, `onMenu(_:label:action:)`, `onHold(_:label:action:)` and `onAction(_:action:)` (`Modifiers.swift`). A kind adds a modifier for each event of its own the reference lists: `on<Event>` named as SwiftUI names it where it has one (`onSelect`, `onChange`, `onToggle`, `onSubmit`).

- An event that carries a value takes a function from that value to an action, or a closure of that value, built with `answering` (`Answering.swift`), which every page's handlers use: `answering(_:_:_:)` for an event, `answering(act:_:_:)` for the `action` event of an act, `answering(_:_:_:)` with a `Trigger` for the `action` event a click or a double click answers, and `answeringCollapsed(_:)` for the `onToggle` of each kind that folds (the event's `collapsed`). Each takes the `Response` and a function that gets the decoded `Event` (`TernWire`), picks its case and fields, and returns `nil` for any other, and then nothing is sent or run. `JSONValue.asDouble` reads a number the terminal wrote as an integer or not. `Tabs.onSelect` is the pattern:
  <!-- snippet: Sources/TernSDK/Kinds/Lists.swift#tabs-on-select -->

  ``` swift
  /// These tabs sending what `action` makes of the id of the tab the user picks (the
  /// `select` event's `item`). The later of two handlers for one event wins.
  public func onSelect(_ action: @escaping (String) -> Action) -> Self {
    onSelect(.send(action))
  }

  /// These tabs running `action` with the id of the tab the user picks, where the
  /// overload above sends an action made of it.
  @_disfavoredOverload
  public func onSelect(_ action: @escaping (String) -> Void) -> Self {
    onSelect(.run(action))
  }

  /// The body of both `onSelect`s.
  private func onSelect(_ response: Response<String, Action>) -> Self {
    answering(.select, response) { event in
      guard case .select(let selection) = event, case .string(let id) = selection.item
      else {
        return nil
      }
      return id
    }
  }
  ```

  The payloads are `ItemEvent` (`select`, `activate`: `item`, `values`), `ToggleEvent` (`collapsed`, `open`, `key`, `item`), `ChangeEvent` (`value`, `checked`, `name`, `values`, `item`, `on`, `text`), `ActionEvent` (`act`, `value`, `item`, `modifiers`, `checked`, `values`), `EditEvent` and the others in `TernWire/Event.swift`. A modifier hands the action function the field the reference says the event is for, typed (`String`, `Bool`, `[String]`), not the whole event, unless the event carries several the program needs.

- Of two handlers on one node for the same event or act, the later wins: a kind's own `action:` is a handler given first, so a modifier after it replaces it, and a later `onMenu` or `onHold` of the same act puts its row in the first's place. Each handler modifier says so in its documentation comment.

- The acts the terminal runs itself never reach a handler of the `action` event: `copy`, `open` and `zoom` send no event, and `toggle`, `select` and `activate` send events of their own names (the table in `protocol/input.md`). A modifier that answers one of these names answers its own event, as `Tabs.onSelect` answers `select`.

### Events whose id is another node

A handler answers an event on the node whose id the event carries, so where that is another node than the one a reader expects, the handler is a modifier of the node the event names, and its documentation comment says so:

| Kind                 | Event                | Its `id`                | The item                                         |
| -------------------- | -------------------- | ----------------------- | ------------------------------------------------ |
| `checklist`          | `activate`           | the checklist           | `item` is the literal `"hud"`                    |
| `item` (in a `list`) | `select`, `activate` | the `list`              | `item` is the item's id: the handler is `List`'s |
| `menu`               | `action`             | the menu                | `act` is the row's id                            |
| `menu`, `menubar`    | `toggle`             | the menu or the menubar | `item` is the menu's id                          |
| `menubar`            | `action`             | the menubar             | `act` the row, `item` the menu                   |
| `nav`                | `select`             | the nav                 | `item` an item's or a sub-item's id              |
| `stacktrace`         | `select`             | the stacktrace          | `item` is the frame's index, a number            |
| `table`              | `select`, `activate` | the table               | `item` is the row's id: the handler is `Table`'s |
| `trace`              | `toggle`             | the trace               | `item` is the line's id                          |
| `tree`               | `toggle`             | the tree                | `key` is the item's id                           |

## Slots

A prop that holds a child's id is a slot: the child is passed to `AnyElement(…, slots: ["<prop>": nodes])`, keyed by the slot's name, and the prop is set to its id. A kind with slots takes each as a trailing `@ElementBuilder` closure after `content`, named as the prop (`Card { … } end: { … }`), and lists its slot names in its type's documentation comment, as keys its children may not take ([Ids](#ids)). Several nodes in one slot go out as one `row` with no gap, keyed by the slot's name; a page that wants a gap writes its own `Row(spacing:)` in the slot. A prop given later under a slot's name (`.prop("head", "Plain")`) replaces the slot's node, and its child is dropped. The reference has seven:

| Kind      | Slot          | Also takes                                                                                    |
| --------- | ------------- | --------------------------------------------------------------------------------------------- |
| `card`    | `end`         |                                                                                               |
| `card`    | `head`        | spans: an initializer with `_ title: some SpansConvertible`, another with a `header:` closure |
| `message` | `avatar`      |                                                                                               |
| `overlay` | `end`, `foot` |                                                                                               |
| `rule`    | `end`         |                                                                                               |
| `section` | `head`        | spans, as `card`                                                                              |

## Ids

A node's id is its parent's id, a `.`, and its key, else its place among its siblings: `SurfaceRegions.childID`, the reconciler's own rule. Sibling ids must differ, and the reconciler reports two that do not (`duplicateID`); `TernSDK` adds no check of its own, and `id(_:)` says what collides in its documentation comment:

- A key that is a slot's name: a slot's child is keyed by its slot's name, so a kind's slot names are keys its children may not take (`card`: `end` and `head`).
- A key that is an unkeyed sibling's place: `.id(0)`, or `.id("0")`, beside an unkeyed first child.
- Two siblings with the same key.

A key holding a `.` reads as more than one component of an id, so `"a.b"` beside a sibling keyed `a` with a child keyed `b` gives two nodes the same id, which no check finds, and the later node's handlers answer the events of both. Neither the TypeScript SDK nor the reference refuses a `.` in a key, so `TernSDK` does not either, and `id(_:)` says so.

## HTML elements

The `el` kind is one type, `El`, made by 42 lowercase free functions in `Kinds/El+Tags.swift`, one per tag of the reference's table, each named as its tag: `div { … }`, `p { "Saved" }`, `li { "item" }.onClick(.open(1))`. `input(type:name:value:)` makes an `ElInput`, the checkbox or radio, and `hr()` takes no content. A tag the SDK has no function for is written `El("video") { … }`; the terminal draws it as a `div` and reports it. One type for every tag but `input` lets `if flag { p { … } } else { div { … } }`, `let x: El<Action>` and an array of tags hold any of them.

- Content: a tag's closure (`ElBuilder`) holds strings and elements of any kind (`p { Text(…) }`, `div { Button(…) }`). The strings before the first element join into the tag's `text`; each string after an element goes out as a `span` of its own.
- No spans: a tag takes no `TextSpan` and no `Spans`, as the TypeScript SDK refuses them. A styled run goes in a `Text` child: `p { "Deployed to "; Text(TextSpan("prod", .strong)) }`. A span in a tag's content fails with "no exact matches in call to static method 'buildExpression'" on its own line (`el-given-a-span.swift`). No unavailable overload names spans there: one moves a misspelled action in a tag's handler onto the wrong line (`misspelled-action-in-tag.swift`).
- Handlers: a tag's handlers send the page's action type. A tag inside another tag whose handler sends another action type fails on its line ("no exact matches in call") and on the line of the tag that holds it, which names `El<OtherAction>` (`el-handler-of-another-action.swift`).
- `input`'s type: `ElType` is a `NamedValue` with `.checkbox` and `.radio`, the two the terminal draws. Any other member (`.text`) is a missing member of `ElType` (`el-input-type-outside-el-type.swift`); a type the SDK does not name yet is written `input(type: .init(rawValue: "range"))`.
- Attributes: `.class(_:)` sets `class`; `.data(_:_:)`, `.aria(_:_:)` and `.attribute(_:_:)` set one name of `attrs` (with the `data-` or `aria-` prefix for the first two) to a `String`, `Int`, `Double` or `Bool` (`ElAttr`), a literal or a variable, and `nil` removes it. `.ariaRole(_:)` sets the ARIA `role` in `attrs`, beside the common `.role(_:)`, which the terminal draws as `data-role` for the program's selectors. `.colspan(_:)` and `.rowspan(_:)` go on a table's cells.
- Shared modifiers: `El` and `ElInput` each declare `class`, `data`, `aria` and `attribute`, as rule 8 of [The type](#the-type) has it; a program's own element type has none of them.
- Forms: `form { … }` scopes radio groups and form values. `button { … }.onSubmit { values in … }` sends on the button's click with the values of its form; `input(…).onChange { checked, values in … }` sends on the control's flip. Both carry a `FormValues`, which reads a radio group's pick (`choice("size")`), a lone checkbox (`isChecked("notify")`) and a group of checkboxes (`checkedValues("tags")`). `onChange` declines a `change` without `checked`.

### Names a tag meets

A tag function is a global function named as an HTML tag, so a name in scope can hide it, and `TernSDK.<tag> { … }` gets past every case below.

- A local or a parameter named as a tag hides the tag in its scope: `for i in 0..<3 { i { "x" } }`, `let p = "note"; p { … }`, or `b`, `em`, `code`, `label`, `table`, `form`, `section` or `header` as a variable. The error is "cannot call value of non-function type 'Int'", and it does not name the tag. Name locals so they do not shadow a tag called in the same scope.
- A local holding an element named as its tag (`let label: El<Action> = label { … }`, with `Action` the page's action type) hides the function from then on: a second `label { … }` fails with "cannot call value of non-function type 'El<Action>'". Name the local by its role (`notice`), not its tag.
- A method or property of the enclosing type named as a tag, such as `form()` in a type that builds a page, `var header`, or `mark(_:)` in an extension of an `Element`, fails with "use of 'form' refers to instance method rather than global function 'form(content:)' in module 'TernSDK'" and the note "use 'TernSDK.'".
- `main { … }` in a file with top-level code compiles and calls the tag; inside an `@main` type, whose `main()` is a method, it fails as a method of the type does.
- `div { … }` beside Foundation's C `div(_:_:)` compiles and calls the tag: the C function takes two integers and no closure.
- A tag with no action context, `let note = p { "x" }` with no type, fails with "generic parameter 'Action' could not be inferred", as every kind does. Give the local a type, `let note: El<Action> = p { "x" }`, or build it inside a page.

## What no kind promises

No kind conforms to `Codable`, `Equatable`, `Hashable` or `Sendable`, and nothing asks any of these of `Action`: a closure handler holds a closure, and none of these conformances survives one. A test compares the lowered nodes (`Page.render().regions`) and the action a handler gives for an event (`Rendering.action(for:)`), never two kinds.

## Text among children

A string among a node's children is a `text` child. `ElementBuilder` takes it as `some StringProtocol`, never as `String`: with a concrete `String` overload, a misspelled action in a container's handler modifier is reported on a correct node higher in the page, as a conversion to `String`, on Swift 6.3 and 6.4.

## Its test

A page's test rebuilds the page of the reference with the SDK's builders and compares it with what the TypeScript program sent. `RecordedPage("<page>")` replays the recording `tern-sdk-0.2.0-elements-<page>` (`Tests/TernWireTests/Fixtures/`) frame by frame into the regions, and keeps the regions after each frame. The program sends each screen of the page (`{ name, main, dock, layer, next }` in `<page>.ts`, `next` its later frames, each with its own `main`, `dock` and `layer`) as a `rule` keyed `<key>-rule` and a `col` keyed `<key>`, `gap` `sm`, holding the frame's `main` nodes, where the key is the screen's name lowercased with each run of other characters a `-`; a later frame of a screen replaces its nodes, and `dock` and `layer` are each frame's own.
<!-- not compiled: a page's test cut down to show its parts; `LayoutPageTests.swift` holds the whole -->

``` swift
@Suite(.timeLimit(.minutes(1)))
struct LayoutPageTests {
  let page: RecordedPage
  init() throws { page = try RecordedPage("layout") }

  @Test func card() {
    page.expect(screen: "card") {          // the screen's col; its last state by default
      Col(spacing: .md) {
        Card("Services", icon: .server, meta: "18 · 3 slow") {
          Text("queue, mailer, cache and 15 more").id("list")
        }
        .id("services")
      }
    }
  }

  @Test func `a line the second frame adds`() {
    page.expect(node: "main.scroll-stick.log.l6", state: 1) { Text("deploy: start").id("l6") }
  }
}
```

- `expect(screen:state:)` compares a screen's whole `col`; `state: 0` is its own frame, `1` the next, by default its last. `expect(node:screen:state:)` compares one subtree by its id, so a screen with kinds not yet written is compared a node at a time; `expect(dock:)` and `expect(layer:)` compare those regions. `states(of:)` lists a screen's states.
- Both sides are reconciled from nothing, so the ids compare: give each node the key the `.ts` source gives it (`key: 'services'` is `.id("services")`), and leave unkeyed what it leaves unkeyed. Prop order does not count; an integer and the same number written as a decimal are equal; a span holding only its text (`{ t: 'Commits ' }`, as a few screens write a plain run) is equal to that string, and a span with any other field is not.
- A failure names the node and what differs: `main.card.notes: prop head is [{"t":"Notes","s":"strong"},{"t":"  draft","s":"muted"}], the SDK's […]`, or `main.card: children [ids…], the SDK's [ids…]`, and goes on to the children both have. A screen the recording lacks is reported with the recording's screens, and a node id it lacks with the ids beside it (its parent's children).
- Handlers send `SampleAction`, a string literal (`action: "refresh"`), since a recording carries acts, not a program's actions; a handler's acts are in the node's `actions` and compare with it.
- What the builders cannot write yet is written with `.prop("<name>", <json>)` and named in the report, never left out of the comparison.

### Coverage

`BuilderCoverageTests` holds the reference's 74 kinds by page, the kinds of `Kind.reference` (the list the terminal offers in its `hello` reply), and fails when a page's kind is neither written nor listed as not written. Each page's list is in its own file, as `KindCoverage.<page>` at the top of `<Page>PageTests.swift`:
<!-- snippet: Tests/TernSDKTests/LayoutPageTests.swift#kind-coverage -->

``` swift
extension KindCoverage {
  /// The layout page's kinds: each written kind's sample, and the kinds not written yet.
  static var layout: PageKinds {
    PageKinds(unwritten: []) {
      Col {}
      Row {}
      Card("Deploy") {}
      Section("Env") {}
      Split {}
      Scroll {}
      Empty()
      Rule()
      Spacer()
    }
  }
}
```

Each page holds a node of every kind it has a type for, and names in `unwritten` a kind of the reference it has none for, which is empty for every page. The test fails when a kind is in both, in neither, or a sample or an `unwritten` name is of another page's kind or of none. Each list is in its page's file, so the lists of two pages never share one.

### The checks

While a kind is being written, these run with no other build running and the first field of `sysctl -n vm.loadavg` under 10, and before the change lands the whole gate does, which also builds with Swift 6.4 (`AGENTS.md`, "The gate"):

- `mise exec -- swift test --filter TernSDKTests`, which runs its page, the coverage and the render tests;
- `mise exec -- swift test --filter ImportBoundaryTests`;
- `mise exec -- hk check --all`, fixing what `hk fix` fixes.
