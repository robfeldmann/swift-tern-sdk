// An optional Boolean field is absent, `true` or `false` on the wire, and absent means
// the reference's default.
// swiftlint:disable discouraged_optional_boolean

/// Opening a surface (`o`): `{"id": surface, "mode": …, …}`.
public struct Open: JSONRepresentable {
  /// The program's name for the surface (`id`), which frames and events carry as `sf`.
  public var id: String
  /// How the surface sits in the pane (`mode`); absent means `inline`.
  public var mode: SurfaceMode?
  /// The pane's name until the program sets its own title (`title`).
  public var title: String?
  /// The surface's name for stylesheets (`role`), its regions' `data-surface`.
  public var role: String?
  /// Whether this reopens a closed inline surface (`adopt`); absent means `false`.
  public var adopt: Bool?
  /// Whether the program reads its input (`listen`); absent means `true`. A surface that
  /// does not listen hears no acks, events or errors.
  public var listen: Bool?
  /// Whether closing the pane loses nothing, so it closes without asking (`closable`);
  /// absent means `false`.
  public var closable: Bool?
  /// The surface's base face (`font`, feature `font`); absent means `mono`.
  public var font: SurfaceFont?
  /// The message's fields other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The message as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("id", id)
    writer.set("mode", mode?.rawValue)
    writer.set("title", title)
    writer.set("role", role)
    writer.set("adopt", adopt)
    writer.set("listen", listen)
    writer.set("closable", closable)
    writer.set("font", font?.rawValue)
    return writer.json
  }

  /// Opening the surface `id`.
  public init(
    id: String, mode: SurfaceMode? = nil, title: String? = nil, role: String? = nil,
    adopt: Bool? = nil, listen: Bool? = nil, closable: Bool? = nil,
    font: SurfaceFont? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.id = id
    self.mode = mode
    self.title = title
    self.role = role
    self.adopt = adopt
    self.listen = listen
    self.closable = closable
    self.font = font
    self.otherFields = otherFields
  }

  /// Reads an `o` message's body.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "body")
    id = try reader.string("id")
    mode = try reader.optionalString("mode").map(SurfaceMode.init(rawValue:))
    title = try reader.optionalString("title")
    role = try reader.optionalString("role")
    adopt = try reader.optionalBool("adopt")
    listen = try reader.optionalBool("listen")
    closable = try reader.optionalBool("closable")
    font = try reader.optionalString("font").map(SurfaceFont.init(rawValue:))
    otherFields = reader.others
  }
}

/// How a surface sits in the pane: `inline`, `screen` or `flow`, or a newer name, which a
/// terminal rejects.
public struct SurfaceMode: Hashable, RawRepresentable, Sendable {
  /// `flow`: at the cursor row among the output around it, kept in the scrollback like
  /// output (feature `flow`).
  public static let flow = Self(rawValue: "flow")
  /// `inline`: at the cursor row, owning the pane while live; the default.
  public static let inline = Self(rawValue: "inline")
  /// `screen`: over the whole pane, like the alternate screen.
  public static let screen = Self(rawValue: "screen")

  /// The mode's name on the wire.
  public var rawValue: String

  /// The mode named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A surface's base face: `sans`, the UI face, or `mono`, the terminal's; any other name
/// reads as `mono`.
public struct SurfaceFont: Hashable, RawRepresentable, Sendable {
  /// `mono`: the terminal's face; the default.
  public static let mono = Self(rawValue: "mono")
  /// `sans`: the UI face.
  public static let sans = Self(rawValue: "sans")

  /// The face's name on the wire.
  public var rawValue: String

  /// The face named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// Closing a surface (`x`): `{"id": surface, "keep": bool}`.
public struct Close: JSONRepresentable {
  /// The surface to close (`id`).
  public var id: String
  /// Whether the surface's `main` stays in the scrollback (`keep`); absent means `true`.
  /// A screen surface is discarded whatever it says.
  public var keep: Bool?
  /// The message's fields other than `id` and `keep`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The message as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("id", id)
    writer.set("keep", keep)
    return writer.json
  }

  /// Closing the surface `id`.
  public init(id: String, keep: Bool? = nil, otherFields: [String: JSONValue] = [:]) {
    self.id = id
    self.keep = keep
    self.otherFields = otherFields
  }

  /// Reads an `x` message's body.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "body")
    id = try reader.string("id")
    keep = try reader.optionalBool("keep")
    otherFields = reader.others
  }
}

/// A stylesheet (`s`, feature `styles`): installs or replaces a surface's sheet `name`.
public struct Stylesheet: JSONRepresentable {
  /// The surface the sheet belongs to (`sf`); absent means the live surface.
  public var surface: String?
  /// The sheet's name (`name`).
  public var name: String
  /// The sheet's CSS (`css`); absent, `null` or empty removes the sheet.
  public var css: String?
  /// The message's fields other than `sf`, `name` and `css`, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The message as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("sf", surface)
    writer.set("name", name)
    writer.set("css", css)
    return writer.json
  }

  /// The sheet `name` of `surface`.
  public init(
    surface: String? = nil, name: String, css: String?,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.surface = surface
    self.name = name
    self.css = css
    self.otherFields = otherFields
  }

  /// Reads an `s` message's body.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "body")
    surface = try reader.optionalString("sf")
    name = try reader.string("name")
    css = try reader.optionalString("css")
    otherFields = reader.others
  }
}

// swiftlint:enable discouraged_optional_boolean
