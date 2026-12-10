public import TernWire

/// A small rounded pill with plain text, tinted by its tone (`badge`): the `tone`
/// modifier colors it, and without one it is a gray chip.
public struct Badge<Action>: Element {
  /// This badge, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A badge reading `text` (`text`), plain text only: spans are not read.
  public init(_ text: String) {
    anyElement = AnyElement(kind: "badge")
    anyElement.set("text", text)
  }
}

/// A key combination as keycaps, one per key (`kbd`). Modifier and named keys take
/// macOS glyphs, single letters and function keys are upper-cased and anything else
/// shows as written; the `accessibilityLabel` modifier sets the spoken name (`aria`).
/// Display only: the keys reach the program's own key handler whether or not a `Kbd`
/// shows them.
public struct Kbd<Action>: Element {
  /// These keycaps, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// Keycaps for `keys`, in order (`keys`, a list even of one key): `"cmd"`, `"shift"`,
  /// `"enter"`, `"o"`, `"f5"` or a symbol as written.
  public init(_ keys: [String]) {
    anyElement = AnyElement(kind: "kbd")
    anyElement.set("keys", keys)
  }

  /// Keycaps for the keys `first` and `more`, in order (`keys`, a list).
  public init(_ first: String, _ more: String...) {
    self.init([first] + more)
  }
}

/// One icon from Tern's set (`icon`): a 16 by 16 box holding a 14 pixel glyph in the
/// text color, or in the tone's with the `tone` modifier. Decorative unless the
/// `accessibilityLabel` modifier names it (`aria`); with a click action
/// (`onClick`) it is a compact button.
public struct Icon<Action>: Element {
  /// This icon, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The icon `name` (`name`): an icon name or alias, case-sensitive. Anything up to the
  /// last `.` is dropped, so `icon.folder` works, and an unknown name draws an empty
  /// box.
  public init(_ name: IconName) {
    anyElement = AnyElement(kind: "icon")
    anyElement.set("name", name)
  }
}

/// A small mark for a person, a bot, an organization, a repository or a model provider
/// (`avatar`): the initials of `text` on a gradient picked from `seed`, or an icon, or a
/// picture. The `help` modifier sets the tooltip and accessible name (`title`, by
/// default the text); with none of `text`, `icon` and `blob` it draws a quiet person
/// glyph.
public struct Avatar<Action>: Element {
  /// This avatar, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// An avatar standing for `text` (`text`), the first two non-space characters its
  /// initials, whose colors `seed` picks (`seed`, by default `text`: pass a stable id so
  /// renames keep them), drawn as `icon` instead of the initials (`icon`: an icon name
  /// or `provider:<id>`; an unknown name falls back to the initials), and over the face
  /// as the picture the blob id `blob` names (`blob`).
  public init(
    _ text: String? = nil, seed: String? = nil, icon: IconName? = nil,
    blob: String? = nil
  ) {
    anyElement = AnyElement(kind: "avatar")
    anyElement.set("text", text)
    anyElement.set("seed", seed)
    anyElement.set("icon", icon)
    anyElement.set("blob", blob)
  }

  /// This avatar's look (`variant`): ``AvatarVariant/circle`` for people and providers,
  /// ``AvatarVariant/square`` for bots, organizations and repositories.
  public func variant(_ variant: AvatarVariant) -> Self {
    setting("variant", variant)
  }

  /// This avatar's size (`size`), by default ``AvatarSize/md``.
  public func size(_ size: AvatarSize) -> Self {
    setting("size", size)
  }

  /// This avatar with a small dot at its bottom right in `status`'s color (`status`):
  /// `success` online, `warning` away, `error` busy, `pending` working.
  public func status(_ status: Tone?) -> Self {
    setting("status", status)
  }
}

/// An overlapping stack of avatars (`avatars`): the people on a review, the agents in a
/// run, the repos in an organization. Each avatar overlaps the previous one, and `max`
/// folds those past the first few into a `+N` chip.
public struct Avatars<Action>: Element {
  /// These avatars, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A stack of `items`, front first (`items`), showing the first `max` and a `+N` chip
  /// for the rest (`max`, by default all), each `size` (`size`, by default
  /// ``AvatarSize/md``), followed by the muted text `label`, which is also the group's
  /// accessible name (`label`, by default the names joined).
  public init(
    _ items: [AvatarsItem], max: Int? = nil, size: AvatarSize? = nil,
    label: String? = nil
  ) {
    anyElement = AnyElement(kind: "avatars")
    anyElement.set("items", items)
    anyElement.set("max", max)
    anyElement.set("size", size)
    anyElement.set("label", label)
  }
}

/// A list of key and value pairs (`kv`): a two-column grid, or one wrapping line.
public struct KV<Action>: Element {
  /// These pairs, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The pairs `items` in order (`items`), in `layout` (`layout`, by default
  /// ``KVLayout/grid``).
  public init(_ items: [KVItem], layout: KVLayout? = nil) {
    anyElement = AnyElement(kind: "kv")
    anyElement.set("items", items)
    anyElement.set("layout", layout)
  }
}

/// A row of tiles, each a label, a large value and a line under it (`stats`).
public struct Stats<Action>: Element {
  /// These tiles, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The tiles `items` in order (`items`).
  public init(_ items: [StatsItem]) {
    anyElement = AnyElement(kind: "stats")
    anyElement.set("items", items)
  }
}

/// A raw JSON value drawn as an interactive tree, the way a browser's developer tools
/// show an object (`json`). The rows are the value's top-level entries; short containers
/// stay whole, larger ones fold, and the user's clicks fold and unfold from there
/// without sending events.
public struct JSON<Action>: Element {
  /// This tree, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The JSON `value` as it is (`value`), with the first `open` levels of containers
  /// expanded (`open`, by default 0: the top-level entries, every container among them
  /// folded).
  public init(_ value: JSONValue, open: Int? = nil) {
    anyElement = AnyElement(kind: "json")
    anyElement.set("value", value)
    anyElement.set("open", open)
  }
}

/// A picture, sent as a blob or built in (`image`), which a click zooms into the
/// terminal's viewer. Its children, if any, draw over it, so a caption or a badge sits
/// on the picture: a `col` with `grow` fills it, and a `row` laid out `end` is its foot.
/// The `help` modifier sets the tooltip (`title`) and `link` the address the viewer
/// offers to open (`href`); `frame(maxWidth:maxHeight:)` bounds it (`max`), its height
/// in lines or characters.
public struct Image<Action>: Element {
  /// This image, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The picture the blob id `blob` names (`blob`: the SHA-256 the terminal's blob reply
  /// returns), with `alt` as its accessible name, its placeholder text and the viewer's
  /// title (`alt`, by default `"Image"`), and `content` drawn over it.
  public init(
    blob: String, alt: String? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "image", children: content())
    anyElement.set("blob", blob)
    anyElement.set("alt", alt)
  }

  /// The image Tern ships, `builtin`, instead of a blob (`builtin`), with `alt` as its
  /// accessible name (`alt`), and `content` drawn over it.
  public init(
    builtin: BuiltinImage, alt: String? = nil,
    @ElementBuilder<Action> content: () -> [AnyElement<Action>] = { [] }
  ) {
    anyElement = AnyElement(kind: "image", children: content())
    anyElement.set("builtin", builtin)
    anyElement.set("alt", alt)
  }

  /// This image with its natural size in pixels (`w`, `h`), where the decoded size is
  /// wrong or unknown; zero or negative is ignored.
  public func naturalSize(width: Int? = nil, height: Int? = nil) -> Self {
    modified { element in
      element.set("w", width)
      element.set("h", height)
    }
  }

  /// This image with the file `path` the zoom viewer may offer to open (`path`), after
  /// its `link` (`href`).
  public func path(_ path: String?) -> Self {
    setting("path", path)
  }
}

/// A file named by its path (`media`), which Tern reads and shows in its media viewer:
/// raster images, SVG, 3D models, PDF, video and audio. Nothing is sent but the path.
/// `frame(maxWidth:maxHeight:)` bounds it (`max`), its height in lines or characters.
public struct Media<Action>: Element {
  /// This viewer, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The file at `path` (`path`): absolute, or relative to the pane's working directory.
  /// With `rev` (`rev`: a commit-ish, or `:0` for the index) it shows the version git
  /// stores instead of the file on disk. `compare` sets the prop `link`, an id of the
  /// program's own (not the `link` modifier's address): media of one surface with the
  /// same one pan and zoom together, as a before and after pair does.
  public init(_ path: String, rev: String? = nil, compare: String? = nil) {
    anyElement = AnyElement(kind: "media")
    anyElement.set("path", path)
    anyElement.set("rev", rev)
    anyElement.set("link", compare)
  }
}

/// A file attached to a message or a composer (`attachment`): its name, its type, its
/// size and its upload state. A click opens its `link` (`href`), else its path.
///
/// An action icon, the × of ``removable(_:)`` and the retry an error adds each send an
/// `action` event: `onRemove`, `onRetry` and `onAction` answer them.
public struct Attachment<Action>: Element {
  /// This attachment, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// The file `name` (`name`), also the tooltip and accessible name, `size` bytes long
  /// (`size`, shown in decimal units in the default meta line), of the MIME type `mime`
  /// (`mime`), which picks the family when the extension says nothing.
  public init(_ name: String, size: Int? = nil, mime: String? = nil) {
    anyElement = AnyElement(kind: "attachment")
    anyElement.set("name", name)
    anyElement.set("size", size)
    anyElement.set("mime", mime)
  }

  /// This attachment's look (`variant`), by default ``AttachmentVariant-swift.struct/chip``.
  public func variant(_ variant: AttachmentVariant) -> Self {
    setting("variant", variant)
  }

  /// This attachment with `ext` as the extension it shows and uses for its file family
  /// (`ext`, a leading `.` dropped; by default the name's, else the MIME type's).
  public func fileExtension(_ ext: String?) -> Self {
    setting("ext", ext)
  }

  /// This attachment with `meta` as its meta line at rest, in place of `EXT · size`
  /// (`meta`).
  public func meta(_ meta: String?) -> Self {
    setting("meta", meta)
  }

  /// This attachment with the image blob id `blob` as its thumbnail (`blob`), for a
  /// chip or a tile of an image file.
  public func blob(_ blob: String?) -> Self {
    setting("blob", blob)
  }

  /// This attachment with the file `path` a click opens when it has no `link` (`path`).
  public func path(_ path: String?) -> Self {
    setting("path", path)
  }

  /// This attachment's upload state (`state`), by default
  /// ``AttachmentState-swift.struct/idle``: the busy states shimmer the name and draw the
  /// progress line, and ``AttachmentState-swift.struct/error`` rings it red.
  public func state(_ state: AttachmentState) -> Self {
    setting("state", state)
  }

  /// This attachment's progress while busy (`progress`), from 0 to 1 and clamped; the
  /// meta line reads "Uploading · 62%". Without it the line sweeps.
  public func progress(_ progress: Double?) -> Self {
    setting("progress", progress)
  }

  /// This attachment with `message` as its meta line and tooltip suffix in the error
  /// state (`error`, by default "Upload failed").
  public func error(_ message: String?) -> Self {
    setting("error", message)
  }

  /// This attachment with a × that sends a `remove` action, titled "Cancel upload" while
  /// busy, when `removable` is true (`removable`). `onRemove` answers it.
  public func removable(_ removable: Bool = true) -> Self {
    setting("removable", removable)
  }

  /// This attachment with the icon buttons `actions` before its ×, in order (`actions`,
  /// a list: on an attachment, not the common table of pointer actions). An error adds
  /// `retry` unless listed. Each sends an `action` event of its act, which `onAction`
  /// answers.
  public func actions(_ actions: [IconAct]) -> Self {
    setting("actions", actions)
  }

  /// This attachment sending `action` when its × is clicked: the `remove` act.
  /// The later of two handlers for one event wins.
  public func onRemove(_ action: Action) -> Self {
    onAction("remove", action: action)
  }

  /// This attachment running `action` when its × is clicked, where the overload above
  /// sends an action.
  @_disfavoredOverload
  public func onRemove(_ action: @escaping () -> Void) -> Self {
    onAction("remove", action: action)
  }

  /// This attachment sending `action` when the retry an error adds, or one listed in its
  /// `actions`, is clicked: the `retry` act.
  /// The later of two handlers for one event wins.
  public func onRetry(_ action: Action) -> Self {
    onAction("retry", action: action)
  }

  /// This attachment running `action` when its retry is clicked, where the overload
  /// above sends an action.
  @_disfavoredOverload
  public func onRetry(_ action: @escaping () -> Void) -> Self {
    onAction("retry", action: action)
  }
}

/// Slides, one shown at a time (`carousel`): images, or any other node, each as tall as
/// the carousel's `slideHeight`. The `help` modifier sets the tooltip (`title`).
public struct Carousel<Action>: Element {
  /// This carousel, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A carousel of the slides `content`, showing the one at `index` (`index`, from 0 and
  /// by default 0; past the last it shows the last). A change of `index` replaces the
  /// position the user moved to.
  public init(
    index: Int? = nil, @ElementBuilder<Action> content: () -> [AnyElement<Action>]
  ) {
    anyElement = AnyElement(kind: "carousel", children: content())
    anyElement.set("index", index)
  }

  /// This carousel's look (`variant`), by default ``CarouselVariant/peek``.
  public func variant(_ variant: CarouselVariant) -> Self {
    setting("variant", variant)
  }

  /// This carousel wrapping around past either end when `loop` is true (`loop`); off,
  /// the ends stop and their buttons are disabled.
  public func loop(_ loop: Bool = true) -> Self {
    setting("loop", loop)
  }

  /// This carousel's slides as tall as `height` (`h`, by default 200 pixels): a picture
  /// covers it, any other slide sits inside it with a margin and is clipped.
  public func slideHeight(_ height: CarouselHeight) -> Self {
    setting("h", height)
  }

  /// This carousel sending what `action` makes of the index of the slide the user moves
  /// to (the `change` event's `value`). The later of two handlers for one event wins.
  public func onChange(_ action: @escaping (Int) -> Action) -> Self {
    onChange(.send(action))
  }

  /// This carousel running `action` with the index of the slide the user moves to, where
  /// the overload above sends an action made of it.
  @_disfavoredOverload
  public func onChange(_ action: @escaping (Int) -> Void) -> Self {
    onChange(.run(action))
  }

  /// The body of both `onChange`s.
  private func onChange(_ response: Response<Int, Action>) -> Self {
    answering(.change, response) { event in
      guard case .change(let change) = event else {
        return nil
      }
      switch change.value {
      case .integer(let index): return index
      case .number(let index): return Int(index)
      default: return nil
      }
    }
  }
}

/// A tree of items that fold (`tree`): files, folders, anything nested. Only an item's
/// chevron toggles it; a click on its label does nothing of its own.
public struct Tree<Action>: Element {
  /// This tree, as a node of any kind.
  public var anyElement: AnyElement<Action>

  /// A tree of the top-level items `nodes` (`nodes`).
  public init(_ nodes: [TreeNode]) {
    anyElement = AnyElement(kind: "tree")
    anyElement.set("nodes", nodes)
  }

  /// This tree sending what `action` makes of the id of the item whose chevron the user
  /// clicks and whether it is now folded (the `toggle` event's `key` and `collapsed`).
  /// The event's `id` is the tree: the handler is the tree's, not an item's.
  /// The later of two handlers for one event wins.
  public func onToggle(_ action: @escaping (String, Bool) -> Action) -> Self {
    onToggle(.send { action($0.key, $0.collapsed) })
  }

  /// This tree running `action` with the id of the item whose chevron the user clicks
  /// and whether it is now folded, where the overload above sends an action made of them.
  @_disfavoredOverload
  public func onToggle(_ action: @escaping (String, Bool) -> Void) -> Self {
    onToggle(.run { action($0.key, $0.collapsed) })
  }

  /// The body of both `onToggle`s.
  private func onToggle(_ response: Response<(key: String, collapsed: Bool), Action>)
    -> Self
  {
    answering(.toggle, response) { event in
      guard case .toggle(let toggle) = event, let key = toggle.key,
        let collapsed = toggle.collapsed
      else {
        return nil
      }
      return (key, collapsed)
    }
  }
}
