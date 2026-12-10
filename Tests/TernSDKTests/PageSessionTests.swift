import CustomDump
import TernCore
import TernSDK
import TernWire
import Testing

/// A ``PageSession`` driven by the bytes a terminal writes: the frames a page renders
/// into, the action each handler gives for the event it takes, the events no handler
/// takes, and the surfaces marked as needing a render.
struct PageSessionTests {
  /// What the counter, a child feature, sends.
  enum CounterAction: Equatable {
    case increment
  }

  /// What the page sends.
  enum AppAction: Equatable {
    case counter(CounterAction)
    case item(String)
    case log(String)
    case open
    case refresh
    case rename
    case retry
    case tab(String)
    case values([String: JSONValue])
    case wrap(checked: Bool)
  }

  /// What a test sees of an input.
  enum Seen: Equatable {
    /// A handler took the event on `node` and gave `action`.
    case action(AppAction, node: String?)
    /// A handler took the event on `node` and gave its closure.
    case closure(node: String?)
    /// Any other input.
    case input(ProgramSessionInput)
  }

  // MARK: Helpers, copied from TernCoreTests' ProgramSessionSurfaceTests

  private static func reply(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;r;\(body)\u{1B}\\".utf8)
  }

  private static func hello(credits: Int) -> [UInt8] {
    reply(
      #"{"r":"hello","v":1,"term":"tern","ver":"0.4.3","#
        + #""kinds":["button","card","col","row","tabs","text"],"#
        + #""features":["flow","styles"],"apc":65536,"credits":\#(credits),"cols":100,"#
        + #""dark":false,"reduceMotion":false}"#)
  }

  private static func event(_ body: String) -> [UInt8] {
    Array("\u{1B}_tsp;e;\(body)\u{1B}\\".utf8)
  }

  // MARK: Helpers of this suite

  /// A session whose `hello` reply granted `credits` credits.
  private static func connected(credits: Int = 8) -> PageSession<AppAction> {
    var session = PageSession<AppAction>(
      SessionConfiguration(hello: HelloQuery(versions: [1], app: "test")))
    _ = session.start()
    _ = session.read(hello(credits: credits))
    return session
  }

  /// An `action` event of `act` on `node` of `surface`, with `extra` fields.
  private static func act(
    _ act: String, on node: String, of surface: String = "s1", _ extra: String = ""
  ) -> [UInt8] {
    event(#"{"ev":"action","sf":"\#(surface)","id":"\#(node)","act":"\#(act)"\#(extra)}"#)
  }

  /// A page with a handler of each sort, a mapped child's and a slot's among them; the
  /// `Log` text sends `log`, and the tabs send their pick when `picksTabs` is true.
  static func page(log: String = "first", picksTabs: Bool = true) -> Page<AppAction> {
    let tabs = Tabs<AppAction>(
      [TabsItem("Files", id: "files"), TabsItem("Logs", id: "logs")], selection: "files")
    return Page(
      main: Col {
        picksTabs ? tabs.onSelect { .tab($0) } : tabs
        Card("Build") {
          Text("Done")
            .onDoubleClick(.open)
            .onMenu("rename", label: "Rename", action: .rename)
          Row {
            Button("+", action: CounterAction.increment)
          }
          .map(AppAction.counter)
          Text("Log: \(log)").onClick(.log(log))
          Text("Plain")
        } end: {
          Button("Refresh", action: .refresh)
        }
      },
      dock: Row {
        Button("Retry").onAction("retry", action: .retry)
        Button("Wrap")
          .gestures(click: "wrap")
          .onAction("wrap") { .wrap(checked: $0.checked == true) }
      })
  }

  /// What a test sees of `response`'s inputs.
  private static func seen(_ response: PageSessionResponse<AppAction>) -> [Seen] {
    response.inputs.map { input in
      switch input {
      case .action(let action, let event): .action(action, node: event.node)
      case .closure(_, let event): .closure(node: event.node)
      case .input(let input): .input(input)
      }
    }
  }

  /// The actions of `response`, nil for each event no handler took; other inputs left
  /// out.
  private static func actions(_ response: PageSessionResponse<AppAction>) -> [AppAction?]
  {
    response.inputs.compactMap { input -> AppAction?? in
      switch input {
      case .action(let action, _): action
      case .closure, .input(.event): .some(nil)
      case .input: nil
      }
    }
  }

  /// The frames `response` writes.
  private static func frames(_ response: PageSessionResponse<AppAction>) -> [Frame] {
    var decoder = ProgramStreamDecoder()
    return decoder.feed(response.bytes).compactMap { item in
      if case .message(.frame(let frame)) = item { frame } else { nil }
    }
  }

  // MARK: Rendering

  @Test
  func `a page renders into frames whose nodes are its rendering's`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()

    let response = try session.render(Self.page(), on: surface)

    let frames = Self.frames(response)
    #expect(frames.map(\.surface) == ["s1"])
    let added = frames.flatMap(\.operations).compactMap { operation -> (String, Node)? in
      if case .add(let id, _, _, let node) = operation { (id, node) } else { nil }
    }
    let regions = Self.page().render().regions
    #expect(added.map(\.0) == ["main", "dock"])
    expectNoDifference(added.map(\.1), [regions.main, regions.dock].compactMap(\.self))
  }

  /// A `null` prop is never sent, so a prop a page sent and the next one drops is deleted
  /// by a `set` of it to `null`, which the protocol reads as a deletion.
  @Test
  func `a prop a page sent and the next drops is deleted by a null in the next frame`()
    throws
  {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()

    let first = Self.frames(
      try session.render(Page(main: Text("x").tone(.accent).prop("hint", 1)), on: surface)
    )
    let second = Self.frames(
      try session.render(Page(main: Text("x").prop("hint", nil)), on: surface))
    let sent = first.flatMap(\.operations).compactMap { operation -> Node? in
      if case .add(_, _, _, let node) = operation { node } else { nil }
    }

    expectNoDifference(sent.first?.props, ["text": "x", "tone": "accent", "hint": 1])
    expectNoDifference(
      second.flatMap(\.operations),
      [.set(id: "main", props: ["tone": .null, "hint": .null])])
  }

  /// The session is pure: a closure a handler gives comes back for its owner to call, in
  /// order with the other inputs, and is never called by the session itself.
  @Test
  func `a closure handler's event comes back as its closure, uncalled`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    var clicks = 0
    _ = try session.render(
      Page(
        main: Col { Text("Go").onClick { clicks += 1 }.onMenu("rerun", action: .refresh) }
      ),
      on: surface)

    let response = session.read(
      Self.act("click", on: "main.0") + Self.act("rerun", on: "main.0"))

    expectNoDifference(
      Self.seen(response), [.closure(node: "main.0"), .action(.refresh, node: "main.0")])
    #expect(clicks == 0)
    for case .closure(let body, _) in response.inputs {
      body()
    }
    #expect(clicks == 1)
  }

  // MARK: Handled events

  @Test
  func `each handler gives its action for its event, in order with the other inputs`()
    throws
  {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.page(), on: surface)

    let response = session.read(
      Self.event(#"{"ev":"select","sf":"s1","id":"main.0","item":"logs"}"#)
        + Self.act("dblclick", on: "main.1.0")
        + Self.act("rename", on: "main.1.0")
        + Array("q".utf8)
        + Self.act("click", on: "main.1.1.0")
        + Self.act("click", on: "main.1.2")
        + Self.act("click", on: "main.1.end")
        + Self.act("retry", on: "dock.0")
        + Self.act("wrap", on: "dock.1", #","checked":true"#))

    expectNoDifference(
      Self.seen(response),
      [
        .action(.tab("logs"), node: "main.0"),
        .action(.open, node: "main.1.0"),
        .action(.rename, node: "main.1.0"),
        .input(.bytes(Array("q".utf8))),
        .action(.counter(.increment), node: "main.1.1.0"),
        .action(.log("first"), node: "main.1.2"),
        .action(.refresh, node: "main.1.end"),
        .action(.retry, node: "dock.0"),
        .action(.wrap(checked: true), node: "dock.1"),
      ])
  }

  /// Follows the TypeScript SDK's test that handlers take their events and that keys and
  /// other events reach the loop in order: a click, a menu row and a hold row, and a form's
  /// values, between the bytes of two keys and an event no handler takes. The bytes are
  /// asserted as they come; the keys' names wait for slice 10.
  @Test
  func `handlers take their events while keys and other events reach the loop in order`()
    throws
  {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    let page = Page<AppAction>(
      main: Col {
        Button("Go")
          .onClick(.log("go"))
          .onMenu("rerun", action: .rename)
          .onHold("copy", action: .retry)
        Button("Pick")
          .gestures(click: "pick")
          .onAction("pick") { .values($0.values) }
      })

    let frame = Self.frames(try session.render(page, on: surface))
    let added = frame.flatMap(\.operations).compactMap { operation -> Node? in
      if case .add(_, _, _, let node) = operation { node } else { nil }
    }
    expectNoDifference(
      added.first?.children.first?.props["actions"],
      ["click": "click", "hold": ["copy"], "menu": ["rerun"]])

    let response = session.read(
      Array("a".utf8)
        + Self.act("click", on: "main.0", #","values":{"size":"l"}"#)
        + Self.act("rerun", on: "main.0")
        + Self.act("copy", on: "main.0")
        + Self.act("other", on: "main.0")
        + Self.act("pick", on: "main.1", #","values":{"size":"l","n":2}"#)
        + Array("b".utf8))

    expectNoDifference(
      Self.seen(response),
      [
        .input(.bytes(Array("a".utf8))),
        .action(.log("go"), node: "main.0"),
        .action(.rename, node: "main.0"),
        .action(.retry, node: "main.0"),
        .input(
          .event(
            RoutedEvent(
              surface: surface, node: "main.0",
              event: .action(ActionEvent(surface: "s1", id: "main.0", act: "other"))))),
        .action(.values(["size": "l", "n": 2]), node: "main.1"),
        .input(.bytes(Array("b".utf8))),
      ])
  }

  @Test
  func `a close can still be refused after a second start`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.page(), on: surface)
    session.markStale(surface)

    let closed = try session.closeSurface(surface)
    _ = session.start()
    _ = session.writeRefused(try #require(closed.writes.first).id)
    let response = session.read(Self.act("click", on: "main.1.2"))

    #expect(Self.actions(response) == [.log("first")])
    #expect(session.staleSurfaces == [surface])
  }

  @Test
  func `a handled event comes back with the action and the event it answered`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.page(), on: surface)

    let response = session.read(Self.act("click", on: "main.1.end"))

    let input = try #require(response.inputs.first)
    guard case .action(let action, let event) = input else {
      Issue.record("the click was not handled")
      return
    }
    #expect(action == .refresh)
    #expect(event.surface == surface)
    #expect(event.node == "main.1.end")
  }

  @Test
  func `a click and a double click whose acts carry values answer those values`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(
      Page(
        main: Col {
          Text("open")
            .gestures(click: "open=one=two", doubleClick: "open=other")
            .onClick(.log("click"))
            .onDoubleClick(.log("double"))
            .onAction("fallback", action: .log("fallback"))
        }),
      on: surface)

    let response = session.read(
      Self.act("open", on: "main.0", #","value":"one=two""#)
        + Self.act("open", on: "main.0", #","value":"other""#)
        + Self.act("open", on: "main.0", #","value":"wrong""#)
        + Self.act("open", on: "main.0")
        + Self.act("wrong", on: "main.0", #","value":"one=two""#)
        + Self.act("fallback", on: "main.0", #","value":"anything""#))

    #expect(
      Self.actions(response) == [
        .log("click"), .log("double"), nil, nil, nil, .log("fallback"),
      ])
  }

  @Test
  func `an act written with a value answers that value only as a string`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(
      Page(main: Col { Text("sort").onAction("sort=name", action: .log("name")) }),
      on: surface)

    let response = session.read(
      Self.act("sort", on: "main.0", #","value":"name""#)
        + Self.act("sort", on: "main.0", #","value":{"col":"name"}"#))

    #expect(Self.actions(response) == [.log("name"), nil])
  }

  /// Follows the Rust test that table row actions route with the row as the item, on a
  /// `Text` keyed `jobs`, since no `Table` is built yet: the event's `item` reaches the
  /// action, and an event without one leaves it to the closure.
  @Test
  func `an action event's item reaches the action its handler makes`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(
      Page(
        main: Col {
          Text("jobs").id("jobs").onAction("retry") { .item($0.item ?? "") }
        }),
      on: surface)

    let response = session.read(
      Self.act("retry", on: "main.jobs", #","item":"r7""#)
        + Self.act("retry", on: "main.jobs"))

    #expect(Self.actions(response) == [.item("r7"), .item("")])
  }

  // MARK: Unhandled events

  @Test
  func `an event no handler takes comes back as the program's session gives it`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.page(), on: surface)

    let response = session.read(
      Self.act("click", on: "main.1.3")
        + Self.act("click", on: "main.1.0")
        + Self.act("other", on: "dock.0")
        + Self.act("click", on: "main.9")
        + Self.act("click", on: "main.1.end", of: "s9"))

    #expect(Self.actions(response) == [nil, nil, nil, nil, nil])
    let unhandled = response.inputs.compactMap { input -> RoutedEvent? in
      if case .input(.event(let event)) = input { event } else { nil }
    }
    #expect(
      unhandled.map(\.node) == ["main.1.3", "main.1.0", "dock.0", "main.9", "main.1.end"])
    #expect(unhandled.map(\.surface) == [surface, surface, surface, surface, nil])
  }

  @Test
  func `a refused close leaves the page answering and its mark in place`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.page(), on: surface)
    session.markStale(surface)

    let closed = try session.closeSurface(surface)
    let whileClosed = session.staleSurfaces
    _ = session.writeRefused(try #require(closed.writes.first).id)
    let response = session.read(Self.act("click", on: "main.1.2"))

    #expect(whileClosed.isEmpty)
    #expect(Self.actions(response) == [.log("first")])
    #expect(session.staleSurfaces == [surface])
  }

  @Test
  func `a close kept past the next call drops its mark for good`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.page(), on: surface)
    session.markStale(surface)

    let closed = try session.closeSurface(surface, keep: true)
    let response = session.read(Self.act("click", on: "main.1.2"))
    _ = session.writeRefused(try #require(closed.writes.first).id)

    #expect(Self.actions(response) == [nil])
    let open = session.program.isOpen(surface)
    #expect(!open)
    #expect(session.staleSurfaces.isEmpty)
    #expect(session.takeStaleSurfaces().isEmpty)
  }

  @Test
  func `a surface that adopts a kept one answers nothing until its first render`() throws
  {
    var session = Self.connected()
    let (kept, _) = try session.openSurface(.init(id: "s1", keep: true))
    _ = try session.render(Self.page(), on: kept)
    _ = try session.closeSurface(kept)

    let (adopted, _) = try session.openSurface(.init(id: "s1", adopt: true))
    let before = session.read(Self.act("click", on: "main.1.2"))
    _ = try session.render(Self.page(log: "adopted"), on: adopted)
    let after = session.read(Self.act("click", on: "main.1.2"))

    #expect(adopted != kept)
    #expect(Self.actions(before) == [nil])
    #expect(Self.actions(after) == [.log("adopted")])
  }

  @Test
  func `a gone surface answers the events read before it and not those after`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.page(), on: surface)
    session.markStale(surface)

    let response = session.read(
      Self.act("click", on: "main.1.2")
        + Self.event(#"{"ev":"gone","sf":"s1","ids":["s1"]}"#)
        + Self.act("click", on: "main.1.2"))

    let seen = Self.seen(response)
    #expect(
      Array(seen.prefix(2)) == [
        .action(.log("first"), node: "main.1.2"), .input(.surfaceGone(surface)),
      ])
    guard case .input(.event(let after)) = seen.last, seen.count == 4 else {
      Issue.record("expected the gone event, then the last event unanswered: \(seen)")
      return
    }
    #expect(after.node == "main.1.2" && after.surface == nil)
    #expect(session.staleSurfaces.isEmpty)
  }

  @Test
  func `a session that assumed Tern and is not keeps no mark of its surfaces`() throws {
    let assumed = TerminalCapabilities(
      HelloReply(version: 1, terminal: "tern", kinds: nil, credits: 8))
    var session = PageSession<AppAction>(
      SessionConfiguration(
        hello: HelloQuery(versions: [1], app: "test"),
        start: .assuming(assumed, timeout: .seconds(1))))
    _ = session.start()
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.page(), on: surface)
    session.markStale(surface)

    let failed = session.timeOut(.helloReply)

    #expect(Self.seen(failed).contains(.input(.handshake(.notTern(.unanswered)))))
    #expect(session.staleSurfaces.isEmpty)
    #expect(session.takeStaleSurfaces().isEmpty)
  }

  @Test
  func `an event split across two reads is answered on the second`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.page(), on: surface)
    let bytes = Self.act("click", on: "main.1.2")

    let first = session.read(Array(bytes[..<20]))
    let second = session.read(Array(bytes[20...]))

    #expect(first.inputs.isEmpty)
    #expect(Self.actions(second) == [.log("first")])
  }

  // MARK: Tables

  @Test
  func `a second render replaces the surface's handlers`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.page(), on: surface)

    _ = try session.render(Self.page(log: "second", picksTabs: false), on: surface)
    let response = session.read(
      Self.event(#"{"ev":"select","sf":"s1","id":"main.0","item":"logs"}"#)
        + Self.act("click", on: "main.1.2"))

    #expect(Self.actions(response) == [nil, .log("second")])
  }

  @Test
  func `a render held for credit answers with the new page before it goes out`() throws {
    var session = Self.connected(credits: 1)
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.page(), on: surface)

    let held = try session.render(Self.page(log: "second"), on: surface)
    let response = session.read(Self.act("click", on: "main.1.2"))

    let blocked = session.program.isBlocked(surface)
    #expect(blocked)
    #expect(Self.frames(held).isEmpty)
    #expect(Self.actions(response) == [.log("second")])
  }

  @Test
  func `a refused frame keeps the new page's handlers`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.page(), on: surface)

    let sent = try session.render(Self.page(log: "second"), on: surface)
    _ = session.writeRefused(try #require(sent.writes.first).id)
    let response = session.read(Self.act("click", on: "main.1.2"))

    #expect(Self.actions(response) == [.log("second")])
  }

  @Test
  func `a render that throws keeps the last page's handlers`() throws {
    var session = Self.connected()
    let (surface, _) = try session.openSurface()
    _ = try session.render(Self.page(), on: surface)
    let clash = Page<AppAction>(
      main: Col {
        Text("Log").id("x").onClick(.log("clash"))
        Text("Log").id("x")
      })

    #expect(throws: ProgramSessionError.self) {
      try session.render(clash, on: surface)
    }
    let response = session.read(
      Self.act("click", on: "main.1.2") + Self.act("click", on: "main.x"))
    let again = try session.render(Self.page(), on: surface)

    #expect(Self.actions(response) == [.log("first"), nil])
    #expect(again.writes.isEmpty)
  }

  @Test
  func `two surfaces keep their handlers apart`() throws {
    var session = Self.connected()
    let (first, _) = try session.openSurface()
    let (second, _) = try session.openSurface()
    _ = try session.render(Self.page(log: "first"), on: first)
    _ = try session.render(Self.page(log: "second"), on: second)

    let response = session.read(
      Self.act("click", on: "main.1.2", of: "s2") + Self.act("click", on: "main.1.2"))

    expectNoDifference(
      response.inputs.compactMap { input -> String? in
        if case .action(.log(let log), let event) = input {
          "\(event.surface.map(\.wireID) ?? "none") \(log)"
        } else {
          nil
        }
      },
      ["s2 second", "s1 first"])
  }

  // MARK: Stale surfaces

  @Test
  func `marked surfaces are taken once, in the order first marked`() throws {
    var session = Self.connected()
    let (first, _) = try session.openSurface()
    let (second, _) = try session.openSurface()

    session.markStale(second)
    session.markStale(first)
    session.markStale(second)

    #expect(session.staleSurfaces == [second, first])
    #expect(session.takeStaleSurfaces() == [second, first])
    #expect(session.staleSurfaces.isEmpty)
    #expect(session.takeStaleSurfaces().isEmpty)
  }

  @Test
  func `a render clears its surface's mark, and one that throws keeps it`() throws {
    var session = Self.connected()
    let (first, _) = try session.openSurface()
    let (second, _) = try session.openSurface()
    session.markStale(first)
    session.markStale(second)
    let clash = Page<AppAction>(
      main: Col {
        Text("a").id("x")
        Text("b").id("x")
      })

    _ = try session.render(Self.page(), on: first)
    _ = try? session.render(clash, on: second)

    #expect(session.staleSurfaces == [second])
  }

  @Test
  func `a closed surface is not marked and loses its mark`() throws {
    var session = Self.connected()
    let (first, _) = try session.openSurface()
    let (second, _) = try session.openSurface()
    let (third, _) = try session.openSurface()
    session.markStale(first)
    session.markStale(second)

    _ = try session.closeSurface(first)
    _ = session.read(Self.event(#"{"ev":"gone","sf":"s2","ids":["s2"]}"#))
    _ = try session.closeSurface(third)
    session.markStale(third)

    #expect(session.staleSurfaces.isEmpty)
  }
}
