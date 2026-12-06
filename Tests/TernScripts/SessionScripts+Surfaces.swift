package import TernCore
package import TernWire

extension SessionScripts {
  /// Plays a surface call of a script: `open`, `render`, `closeSurface`, `focus`,
  /// `reveal`, `send`, `stylesheet`, `scroll`, `settle`, `suspend` or `resume`.
  ///
  /// A call the value refuses has the result the ports gave it: `SurfaceClosed` for a
  /// surface that is closed, `DuplicateId` for a view in which two siblings derive one
  /// id. An `open` of an id that is still open is not played: the ports let a second
  /// surface take the id, and the value refuses it.
  package static func playSurfaceCall(
    _ call: [String: JSONValue], on session: inout ProgramSession, state: inout PlayState
  ) -> CallPlay {
    guard case .string(let name)? = call["call"] else {
      return .notPlayable("a call without a name")
    }
    do throws(ProgramSessionError) {
      if name == "open" {
        guard case .object(let fields)? = call["surface"] else {
          return .notPlayable("an open without surface options")
        }
        let options = try surfaceOptions(fields)
        let (surface, response) = try session.openSurface(options)
        state.surfaces.append(surface)
        return .played(result: .string(surface.wireID), response: response)
      }
      guard case .integer(let index)? = call["surface"],
        state.surfaces.indices.contains(index)
      else {
        return .notPlayable("a surface call that names no opened surface")
      }
      let surface = state.surfaces[index]
      let response: ProgramSessionResponse
      switch name {
      case "render":
        guard let view = call["view"],
          let regions = try? ReconcilerVectors.view(regions(view))
        else {
          return .notPlayable("a view the player cannot read")
        }
        response = try session.render(regions, on: surface)
      case "closeSurface":
        if case .bool(let keep)? = call["keep"] {
          response = try session.closeSurface(surface, keep: keep)
        } else {
          response = try session.closeSurface(surface)
        }
      case "focus":
        response = try session.focus(string("id", in: call), on: surface)
      case "reveal":
        guard let node = string("id", in: call), let at = string("at", in: call) else {
          return .notPlayable("a reveal without a node and a position")
        }
        response = try session.reveal(node, at: RevealPosition(rawValue: at), on: surface)
      case "scroll":
        guard let node = string("id", in: call), let by = string("by", in: call) else {
          return .notPlayable("a scroll without a node and an amount")
        }
        response = try session.scroll(node, by: ScrollAmount(rawValue: by), on: surface)
      case "settle":
        guard let node = string("id", in: call) else {
          return .notPlayable("a settle without a node")
        }
        response = try session.settle(node, on: surface)
      case "suspend":
        response = try session.suspend(on: surface)
      case "resume":
        response = try session.resume(on: surface)
      case "send":
        guard case .array(let operations)? = call["ops"] else {
          return .notPlayable("a send without operations")
        }
        response = try session.send(
          operations.map(FrameOperation.init(json:)), on: surface)
      case "stylesheet":
        guard let sheet = string("name", in: call) else {
          return .notPlayable("a stylesheet without a name")
        }
        response = try session.setStylesheet(
          sheet, to: string("css", in: call), on: surface)
      default:
        return .notPlayable("\(name) is not a surface call")
      }
      return .played(result: .null, response: response)
    } catch {
      switch error {
      case .surfaceClosed:
        return .played(
          result: ["error": "SurfaceClosed"], response: ProgramSessionResponse())
      case .view:
        return .played(
          result: ["error": "DuplicateId"], response: ProgramSessionResponse())
      case .surfaceAlreadyOpen:
        return .notPlayable("the ports let a second surface take an id that is open")
      default:
        return .notPlayable("the value refused the call: \(error)")
      }
    }
  }

  /// The text under `key`, if the fields have one.
  private static func string(_ key: String, in fields: [String: JSONValue]) -> String? {
    if case .string(let text)? = fields[key] { text } else { nil }
  }

  /// What an `open` call's `surface` fields name; a field not given is the value's
  /// default.
  package static func surfaceOptions(
    _ fields: [String: JSONValue]
  ) throws(ProgramSessionError) -> ProgramSession.SurfaceOptions {
    var options = ProgramSession.SurfaceOptions()
    options.id = string("id", in: fields)
    if let mode = string("mode", in: fields) {
      options.mode = SurfaceMode(rawValue: mode)
    }
    options.title = string("title", in: fields)
    options.role = string("role", in: fields)
    if case .bool(let listen)? = fields["listen"] { options.listen = listen }
    if case .bool(let adopt)? = fields["adopt"] { options.adopt = adopt }
    if case .bool(let keep)? = fields["keep"] { options.keep = keep }
    if case .bool(let closable)? = fields["closable"] { options.closable = closable }
    if case .bool(let chat)? = fields["chat"] { options.chat = chat }
    options.font = string("font", in: fields).map(SurfaceFont.init(rawValue:))
    return options
  }

  // MARK: Views

  /// A view as a script writes it, as ``ReconcilerVectors/view(_:)`` reads it: a region
  /// that is a list of nodes is a `col` of them, and a node's `on` handlers become the
  /// `actions` the SDKs send (`click` and `dblclick` the action of the same name unless
  /// the node's props name one; `menu:` and `hold:` handlers each add the name after the
  /// colon to the list of that gesture), the other handlers staying with the program.
  private static func regions(_ view: JSONValue) -> JSONValue {
    guard case .object(var regions) = view else {
      return view
    }
    for (name, region) in regions {
      if case .array = region {
        regions[name] = attach(["k": "col", "c": region])
      } else {
        regions[name] = attach(region)
      }
    }
    return .object(regions)
  }

  private static func attach(_ node: JSONValue) -> JSONValue {
    guard case .object(var fields) = node else {
      return node
    }
    if case .array(let children)? = fields["c"] {
      fields["c"] = .array(children.map(attach))
    }
    guard case .object(let handlers)? = fields.removeValue(forKey: "on") else {
      return .object(fields)
    }
    var props: [String: JSONValue] = [:]
    if case .object(let given)? = fields["p"] { props = given }
    var actions: [String: JSONValue] = [:]
    if case .object(let given)? = props["actions"] { actions = given }
    for (event, _) in handlers.sorted(by: { $0.key < $1.key }) {
      if event == "click" || event == "dblclick" {
        if actions[event] == nil { actions[event] = .string(event) }
      } else if let colon = event.firstIndex(of: ":"),
        ["menu", "hold"].contains(String(event[..<colon]))
      {
        let gesture = String(event[..<colon])
        var names: [JSONValue] = []
        if case .array(let given)? = actions[gesture] { names = given }
        names.append(.string(String(event[event.index(after: colon)...])))
        actions[gesture] = .array(names)
      }
    }
    if !actions.isEmpty { props["actions"] = .object(actions) }
    fields["p"] = .object(props)
    return .object(fields)
  }
}
