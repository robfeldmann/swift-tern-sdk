// An optional Boolean prop is absent, `true` or `false` on the wire, and absent means the
// program says nothing about it.
// swiftlint:disable discouraged_optional_boolean

/// The props of an `attachment` node: a file a message carries or a composer is about
/// to send, drawn as a chip, a tile or a pill.
///
/// A prop of another type than the reference gives it, or a `variant` or `state` the
/// reference does not name, is not an error: it stays in ``otherFields`` as it arrived
/// and reads as absent, as the terminal ignores a value it does not understand. A number
/// is written as an integer when it is one, so `"progress":1.0` is written back as `1`.
/// The common props (`role`, `title`, …) are kept in ``otherFields``.
public struct AttachmentProps: JSONRepresentable {
  /// The file name (`name`): also the tooltip and the accessible name.
  public var name: String?
  /// The look (`variant`).
  public var variant: AttachmentVariant?
  /// The extension shown and used for the file family (`ext`).
  public var ext: String?
  /// The MIME type (`mime`), which picks the family when the extension says nothing.
  public var mime: String?
  /// The size in bytes (`size`).
  public var size: Double?
  /// The meta line at rest (`meta`), replacing the default "EXT · size".
  public var meta: String?
  /// The content address of an image blob (`blob`): the thumbnail.
  public var blob: String?
  /// What a click on the attachment opens (`href`).
  public var href: String?
  /// A file a click opens when there is no `href` (`path`).
  public var path: String?
  /// The upload state (`state`).
  public var state: AttachmentState?
  /// How far the upload is, 0 to 1 (`progress`); absent while busy draws a sweeping line.
  public var progress: Double?
  /// The meta line in the `error` state (`error`).
  public var error: String?
  /// Whether the attachment has a × that sends `remove` (`removable`).
  public var removable: Bool?
  /// The action icons before the ×, in order (`actions`): a list, not the common
  /// pointer-actions table. An element that is not an action is left out.
  public var actions: [AttachmentAction]
  /// The props other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The props as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("name", name)
    writer.set("variant", variant?.rawValue)
    writer.set("ext", ext)
    writer.set("mime", mime)
    writer.set("size", size)
    writer.set("meta", meta)
    writer.set("blob", blob)
    writer.set("href", href)
    writer.set("path", path)
    writer.set("state", state?.rawValue)
    writer.set("progress", progress)
    writer.set("error", error)
    writer.set("removable", removable)
    writer.set("actions", collection: actions.map { $0.json })
    return writer.json
  }

  /// The props of an attachment called `name`.
  public init(
    name: String? = nil, variant: AttachmentVariant? = nil, ext: String? = nil,
    mime: String? = nil, size: Double? = nil, meta: String? = nil, blob: String? = nil,
    href: String? = nil, path: String? = nil, state: AttachmentState? = nil,
    progress: Double? = nil, error: String? = nil, removable: Bool? = nil,
    actions: [AttachmentAction] = [], otherFields: [String: JSONValue] = [:]
  ) {
    self.name = name
    self.variant = variant
    self.ext = ext
    self.mime = mime
    self.size = size
    self.meta = meta
    self.blob = blob
    self.href = href
    self.path = path
    self.state = state
    self.progress = progress
    self.error = error
    self.removable = removable
    self.actions = actions
    self.otherFields = otherFields
  }

  /// Reads an `attachment`'s props.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "p")
    name = reader.tolerant("name", JSONValue.readString)
    variant = reader.tolerant("variant") { value in
      JSONValue.readString(value).flatMap(AttachmentVariant.init(rawValue:))
    }
    ext = reader.tolerant("ext", JSONValue.readString)
    mime = reader.tolerant("mime", JSONValue.readString)
    size = reader.tolerant("size", JSONValue.readNumber)
    meta = reader.tolerant("meta", JSONValue.readString)
    blob = reader.tolerant("blob", JSONValue.readString)
    href = reader.tolerant("href", JSONValue.readString)
    path = reader.tolerant("path", JSONValue.readString)
    state = reader.tolerant("state") { value in
      JSONValue.readString(value).flatMap(AttachmentState.init(rawValue:))
    }
    progress = reader.tolerant("progress", JSONValue.readNumber)
    error = reader.tolerant("error", JSONValue.readString)
    removable = reader.tolerant("removable", JSONValue.readBool)
    actions =
      reader.tolerant("actions") { value in
        guard case .array(let elements) = value, !elements.isEmpty else {
          return nil
        }
        return elements.compactMap { try? AttachmentAction(json: $0) }
      } ?? []
    otherFields = reader.others
  }
}

/// The three looks of an `attachment` (`variant`).
public enum AttachmentVariant: String, Sendable {
  /// A type tile, the name over a meta line and the action icons (the default).
  case chip
  /// A capsule for a composer's tray.
  case pill
  /// A 68-point thumbnail with the name under it.
  case tile
}

/// The upload states of an `attachment` (`state`).
public enum AttachmentState: String, Sendable {
  /// Finished.
  case done
  /// Failed: ringed in red, with the `error` line and a retry button.
  case error
  /// At rest (the default).
  case idle
  /// Processing: the same, in blue.
  case processing
  /// Uploading: the name shimmers over a progress line.
  case uploading

  /// Whether the upload is under way: uploading or processing.
  public var isBusy: Bool {
    self == .uploading || self == .processing
  }
}

/// An action icon of an `attachment`: a click sends `action` with ``act``.
public struct AttachmentAction: JSONRepresentable {
  /// The action's name (`act`), which the `action` event carries.
  public var act: String
  /// The icon's name (`icon`), `act` when absent.
  public var icon: String?
  /// The tooltip and accessible name (`title`), `act` capitalized when absent.
  public var title: String?
  /// The action's fields other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The action as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("act", act)
    writer.set("icon", icon)
    writer.set("title", title)
    return writer.json
  }

  /// An action `act`.
  public init(
    act: String, icon: String? = nil, title: String? = nil,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.act = act
    self.icon = icon
    self.title = title
    self.otherFields = otherFields
  }

  /// Reads an action; one without an `act` string is an error.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "action")
    act = try reader.string("act")
    icon = reader.tolerant("icon", JSONValue.readString)
    title = reader.tolerant("title", JSONValue.readString)
    otherFields = reader.others
  }
}

extension Node {
  /// The props of an `attachment` node, or nil for a node of another kind.
  public var attachmentProps: AttachmentProps? {
    kind == .attachment ? try? AttachmentProps(json: .object(props)) : nil
  }
}

// swiftlint:enable discouraged_optional_boolean
