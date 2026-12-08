public import TernWire

/// A value a prop takes, as the wire carries it.
protocol PropValue {
  /// The value as the wire carries it.
  var json: JSONValue { get }
}

extension Bool: PropValue {
  var json: JSONValue { .bool(self) }
}

extension Double: PropValue {
  var json: JSONValue { .number(self) }
}

extension Int: PropValue {
  var json: JSONValue { .integer(self) }
}

extension JSONValue: PropValue {
  var json: JSONValue { self }
}

extension String: PropValue {
  var json: JSONValue { .string(self) }
}

extension Array: PropValue where Self.Element: PropValue {
  var json: JSONValue { .array(map { $0.json }) }
}

/// A prop whose values are names. A name the reference lists is a static member, except
/// where a type says otherwise (`IconName` takes its open families as functions); any
/// other name is `init(rawValue:)`, which the terminal reads as its default when it does
/// not know the name.
public protocol NamedValue: Hashable, RawRepresentable, Sendable
where RawValue == String {
  /// The value named `rawValue`.
  init(rawValue: String)
}

extension NamedValue {
  /// The name, as the wire carries it.
  var json: JSONValue { .string(rawValue) }
}

/// Where a `row`'s or `col`'s children line up across it (`align`).
public struct Alignment: NamedValue, PropValue {
  /// Along their baselines.
  public static let baseline = Self(rawValue: "baseline")
  /// Centered.
  public static let center = Self(rawValue: "center")
  /// At the end.
  public static let end = Self(rawValue: "end")
  /// At the start.
  public static let start = Self(rawValue: "start")
  /// Stretched across it.
  public static let stretch = Self(rawValue: "stretch")

  /// The name.
  public let rawValue: String

  /// The alignment named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The space between a `row`'s or `col`'s children (`gap`).
public struct Spacing: NamedValue, PropValue {
  /// Large.
  public static let lg = Self(rawValue: "lg")
  /// Medium.
  public static let md = Self(rawValue: "md")
  /// None.
  public static let none = Self(rawValue: "none")
  /// Small, what the reference's builders give.
  public static let sm = Self(rawValue: "sm")
  /// Extra small.
  public static let xs = Self(rawValue: "xs")

  /// The name.
  public let rawValue: String

  /// The spacing named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// How a `row` or `col` spreads its children along it (`justify`).
public struct Justification: NamedValue, PropValue {
  /// The free space between the children.
  public static let between = Self(rawValue: "between")
  /// The children at the end.
  public static let end = Self(rawValue: "end")

  /// The name.
  public let rawValue: String

  /// The justification named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The semantic color of a node's chrome (`tone`).
public struct Tone: NamedValue, PropValue {
  /// The accent.
  public static let accent = Self(rawValue: "accent")
  /// An error.
  public static let error = Self(rawValue: "error")
  /// Information.
  public static let info = Self(rawValue: "info")
  /// Muted.
  public static let muted = Self(rawValue: "muted")
  /// No meaning.
  public static let neutral = Self(rawValue: "neutral")
  /// Waiting.
  public static let pending = Self(rawValue: "pending")
  /// A success.
  public static let success = Self(rawValue: "success")
  /// The user's own.
  public static let user = Self(rawValue: "user")
  /// A warning.
  public static let warning = Self(rawValue: "warning")

  /// The name.
  public let rawValue: String

  /// The tone named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A transient selection drawn over a node (`mark`).
public struct Mark: NamedValue, PropValue {
  /// Dimmed, as a node being dragged.
  public static let drop = Self(rawValue: "drop")
  /// An accent bar at the node's left.
  public static let pick = Self(rawValue: "pick")

  /// The name.
  public let rawValue: String

  /// The mark named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A button's look (`variant`): a `button`'s, a `menu` trigger's, a `table`'s button
/// cells' and bar actions'. Any other name reads as the default.
public struct ButtonVariant: NamedValue, PropValue {
  /// For what destroys.
  public static let danger = Self(rawValue: "danger")
  /// The default look.
  public static let `default` = Self(rawValue: "default")
  /// For the view's main action.
  public static let primary = Self(rawValue: "primary")
  /// Without chrome.
  public static let quiet = Self(rawValue: "quiet")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A control's size (`size`).
public struct ControlSize: NamedValue, PropValue {
  /// The default.
  public static let md = Self(rawValue: "md")
  /// Small.
  public static let sm = Self(rawValue: "sm")

  /// The name.
  public let rawValue: String

  /// The size named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The state of a piece of work (`status`), drawn as a `card`'s chip and as the glyph and
/// tint of a `tool` or a `trace`; each kind's page lists the states it draws. An
/// `agent`'s states are its own.
public struct WorkStatus: NamedValue, PropValue {
  /// Waiting for the person's approval: a `tool` draws its approval panel; a `card`
  /// shows no chip.
  public static let ask = Self(rawValue: "ask")
  /// Cancelled.
  public static let cancelled = Self(rawValue: "cancelled")
  /// Done.
  public static let done = Self(rawValue: "done")
  /// Failed.
  public static let error = Self(rawValue: "error")
  /// Waiting to start.
  public static let pending = Self(rawValue: "pending")
  /// Running.
  public static let running = Self(rawValue: "running")

  /// The name.
  public let rawValue: String

  /// The state named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The name of an icon in Tern's set (`icon`). The protocol's reference lists 208 icons;
/// this type has a static member for each of the 190 the SDKs name, and the other 18, the
/// `app-*` ones, come from `app(_:)`, which takes an `AppIcon`. Two more open families,
/// which the reference describes without listing, are `material(_:)` for Material Icon
/// Theme's file and folder glyphs and `provider(_:)` for a model provider's logo. Of the
/// three, only the apps are listed, as `AppIcon`'s members; `material(_:)` and
/// `provider(_:)` take a string, since the reference gives the first about a thousand
/// glyphs and the second any provider id. The reference's aliases (omp's symbol names
/// and common words, such as `success` for `check` and `git` for `branch`) resolve in
/// Tern when no icon has that name, but they are not members: an alias, like any other
/// name the reference does not list, is `init(rawValue:)`. A name Tern does not know
/// draws an empty box (an `avatar` or a picker `mark` falls back to its initials).
public struct IconName: NamedValue, PropValue {
  /// The `activity` icon, in the development and system group.
  public static let activity = Self(rawValue: "activity")
  /// The `align-center` icon, in the text and editing group.
  public static let alignCenter = Self(rawValue: "align-center")
  /// The `align-justify` icon, in the text and editing group.
  public static let alignJustify = Self(rawValue: "align-justify")
  /// The `align-left` icon, in the text and editing group.
  public static let alignLeft = Self(rawValue: "align-left")
  /// The `align-right` icon, in the text and editing group.
  public static let alignRight = Self(rawValue: "align-right")
  /// The `arrow-down` icon, in the arrows and navigation group.
  public static let arrowDown = Self(rawValue: "arrow-down")
  /// The `arrow-left` icon, in the arrows and navigation group.
  public static let arrowLeft = Self(rawValue: "arrow-left")
  /// The `arrow-right` icon, in the arrows and navigation group.
  public static let arrowRight = Self(rawValue: "arrow-right")
  /// The `arrow-up` icon, in the arrows and navigation group.
  public static let arrowUp = Self(rawValue: "arrow-up")
  /// The `back` icon, in the arrows and navigation group.
  public static let back = Self(rawValue: "back")
  /// The `bell` icon, in the status and alerts group.
  public static let bell = Self(rawValue: "bell")
  /// The `binary` icon, in the development and system group.
  public static let binary = Self(rawValue: "binary")
  /// The `blur` icon, in the text and editing group.
  public static let blur = Self(rawValue: "blur")
  /// The `bold` icon, in the text and editing group.
  public static let bold = Self(rawValue: "bold")
  /// The `bolt` icon, in the people and misc group.
  public static let bolt = Self(rawValue: "bolt")
  /// The `box` icon, in the layout and windows group.
  public static let box = Self(rawValue: "box")
  /// The `braces` icon, in the development and system group.
  public static let braces = Self(rawValue: "braces")
  /// The `brain` icon, in the people and misc group.
  public static let brain = Self(rawValue: "brain")
  /// The `branch` icon, in the version control group.
  public static let branch = Self(rawValue: "branch")
  /// The `broadcast` icon, in the development and system group.
  public static let broadcast = Self(rawValue: "broadcast")
  /// The `bug` icon, in the development and system group.
  public static let bug = Self(rawValue: "bug")
  /// The `canvas` icon, in the layout and windows group.
  public static let canvas = Self(rawValue: "canvas")
  /// The `cart` icon, in the people and misc group.
  public static let cart = Self(rawValue: "cart")
  /// The `chart` icon, in the development and system group.
  public static let chart = Self(rawValue: "chart")
  /// The `check` icon, in the status and alerts group.
  public static let check = Self(rawValue: "check")
  /// The `cherry` icon, in the version control group.
  public static let cherry = Self(rawValue: "cherry")
  /// The `chev` icon, in the arrows and navigation group.
  public static let chev = Self(rawValue: "chev")
  /// The `chev-r` icon, in the arrows and navigation group.
  public static let chevR = Self(rawValue: "chev-r")
  /// The `chev-up` icon, in the arrows and navigation group.
  public static let chevUp = Self(rawValue: "chev-up")
  /// The `clipboard` icon, in the files and documents group.
  public static let clipboard = Self(rawValue: "clipboard")
  /// The `clock` icon, in the status and alerts group.
  public static let clock = Self(rawValue: "clock")
  /// The `code` icon, in the development and system group.
  public static let code = Self(rawValue: "code")
  /// The `columns` icon, in the layout and windows group.
  public static let columns = Self(rawValue: "columns")
  /// The `commit` icon, in the version control group.
  public static let commit = Self(rawValue: "commit")
  /// The `compass` icon, in the arrows and navigation group.
  public static let compass = Self(rawValue: "compass")
  /// The `copy` icon, in the playback and actions group.
  public static let copy = Self(rawValue: "copy")
  /// The `corner-down-right` icon, in the arrows and navigation group.
  public static let cornerDownRight = Self(rawValue: "corner-down-right")
  /// The `cpu` icon, in the development and system group.
  public static let cpu = Self(rawValue: "cpu")
  /// The `cursor` icon, in the text and editing group.
  public static let cursor = Self(rawValue: "cursor")
  /// The `database` icon, in the development and system group.
  public static let database = Self(rawValue: "database")
  /// The `diagram` icon, in the layout and windows group.
  public static let diagram = Self(rawValue: "diagram")
  /// The `diff` icon, in the version control group.
  public static let diff = Self(rawValue: "diff")
  /// The `doc` icon, in the files and documents group.
  public static let doc = Self(rawValue: "doc")
  /// The `dock-down` icon, in the layout and windows group.
  public static let dockDown = Self(rawValue: "dock-down")
  /// The `dock-left` icon, in the layout and windows group.
  public static let dockLeft = Self(rawValue: "dock-left")
  /// The `dock-right` icon, in the layout and windows group.
  public static let dockRight = Self(rawValue: "dock-right")
  /// The `dock-up` icon, in the layout and windows group.
  public static let dockUp = Self(rawValue: "dock-up")
  /// The `download` icon, in the playback and actions group.
  public static let download = Self(rawValue: "download")
  /// The `eraser` icon, in the text and editing group.
  public static let eraser = Self(rawValue: "eraser")
  /// The `expand` icon, in the arrows and navigation group.
  public static let expand = Self(rawValue: "expand")
  /// The `eye` icon, in the layout and windows group.
  public static let eye = Self(rawValue: "eye")
  /// The `eye-off` icon, in the layout and windows group.
  public static let eyeOff = Self(rawValue: "eye-off")
  /// The `fast-forward` icon, in the playback and actions group.
  public static let fastForward = Self(rawValue: "fast-forward")
  /// The `fetch` icon, in the version control group.
  public static let fetch = Self(rawValue: "fetch")
  /// The `file` icon, in the files and documents group.
  public static let file = Self(rawValue: "file")
  /// The `file-code` icon, in the files and documents group.
  public static let fileCode = Self(rawValue: "file-code")
  /// The `file-image` icon, in the files and documents group.
  public static let fileImage = Self(rawValue: "file-image")
  /// The `file-pdf` icon, in the files and documents group.
  public static let filePdf = Self(rawValue: "file-pdf")
  /// The `file-plus` icon, in the files and documents group.
  public static let filePlus = Self(rawValue: "file-plus")
  /// The `files` icon, in the files and documents group.
  public static let files = Self(rawValue: "files")
  /// The `fit` icon, in the arrows and navigation group.
  public static let fit = Self(rawValue: "fit")
  /// The `flame` icon, in the people and misc group.
  public static let flame = Self(rawValue: "flame")
  /// The `flow` icon, in the layout and windows group.
  public static let flow = Self(rawValue: "flow")
  /// The `folder` icon, in the files and documents group.
  public static let folder = Self(rawValue: "folder")
  /// The `folder-go` icon, in the files and documents group.
  public static let folderGo = Self(rawValue: "folder-go")
  /// The `folder-minus` icon, in the files and documents group.
  public static let folderMinus = Self(rawValue: "folder-minus")
  /// The `folder-open` icon, in the files and documents group.
  public static let folderOpen = Self(rawValue: "folder-open")
  /// The `folder-plus` icon, in the files and documents group.
  public static let folderPlus = Self(rawValue: "folder-plus")
  /// The `footprints` icon, in the people and misc group.
  public static let footprints = Self(rawValue: "footprints")
  /// The `forward` icon, in the arrows and navigation group.
  public static let forward = Self(rawValue: "forward")
  /// The `frame-next` icon, in the playback and actions group.
  public static let frameNext = Self(rawValue: "frame-next")
  /// The `frame-prev` icon, in the playback and actions group.
  public static let framePrev = Self(rawValue: "frame-prev")
  /// The `funnel` icon, in the development and system group.
  public static let funnel = Self(rawValue: "funnel")
  /// The `funnel-x` icon, in the development and system group.
  public static let funnelX = Self(rawValue: "funnel-x")
  /// The `gauge` icon, in the development and system group.
  public static let gauge = Self(rawValue: "gauge")
  /// The `gear` icon, in the development and system group.
  public static let gear = Self(rawValue: "gear")
  /// The `globe` icon, in the development and system group.
  public static let globe = Self(rawValue: "globe")
  /// The `grid` icon, in the layout and windows group.
  public static let grid = Self(rawValue: "grid")
  /// The `grip` icon, in the arrows and navigation group.
  public static let grip = Self(rawValue: "grip")
  /// The `hash` icon, in the development and system group.
  public static let hash = Self(rawValue: "hash")
  /// The `help` icon, in the status and alerts group.
  public static let help = Self(rawValue: "help")
  /// The `history` icon, in the version control group.
  public static let history = Self(rawValue: "history")
  /// The `image` icon, in the files and documents group.
  public static let image = Self(rawValue: "image")
  /// The `inbox` icon, in the files and documents group.
  public static let inbox = Self(rawValue: "inbox")
  /// The `info` icon, in the status and alerts group.
  public static let info = Self(rawValue: "info")
  /// The `ink` icon, in the text and editing group.
  public static let ink = Self(rawValue: "ink")
  /// The `italic` icon, in the text and editing group.
  public static let italic = Self(rawValue: "italic")
  /// The `kanban` icon, in the layout and windows group.
  public static let kanban = Self(rawValue: "kanban")
  /// The `key` icon, in the status and alerts group.
  public static let key = Self(rawValue: "key")
  /// The `keyboard` icon, in the development and system group.
  public static let keyboard = Self(rawValue: "keyboard")
  /// The `key-round` icon, in the status and alerts group.
  public static let keyRound = Self(rawValue: "key-round")
  /// The `laptop` icon, in the development and system group.
  public static let laptop = Self(rawValue: "laptop")
  /// The `layers` icon, in the layout and windows group.
  public static let layers = Self(rawValue: "layers")
  /// The `lightbulb` icon, in the people and misc group.
  public static let lightbulb = Self(rawValue: "lightbulb")
  /// The `link` icon, in the development and system group.
  public static let link = Self(rawValue: "link")
  /// The `list` icon, in the development and system group.
  public static let list = Self(rawValue: "list")
  /// The `list-checks` icon, in the development and system group.
  public static let listChecks = Self(rawValue: "list-checks")
  /// The `lock` icon, in the status and alerts group.
  public static let lock = Self(rawValue: "lock")
  /// The `log-in` icon, in the people and misc group.
  public static let logIn = Self(rawValue: "log-in")
  /// The `logo` icon, in the apps and brands group.
  public static let logo = Self(rawValue: "logo")
  /// The `log-out` icon, in the people and misc group.
  public static let logOut = Self(rawValue: "log-out")
  /// The `markdown` icon, in the files and documents group.
  public static let markdown = Self(rawValue: "markdown")
  /// The `merge` icon, in the version control group.
  public static let merge = Self(rawValue: "merge")
  /// The `message` icon, in the people and misc group.
  public static let message = Self(rawValue: "message")
  /// The `mic` icon, in the playback and actions group.
  public static let mic = Self(rawValue: "mic")
  /// The `minimize` icon, in the arrows and navigation group.
  public static let minimize = Self(rawValue: "minimize")
  /// The `minus` icon, in the status and alerts group.
  public static let minus = Self(rawValue: "minus")
  /// The `monitor` icon, in the development and system group.
  public static let monitor = Self(rawValue: "monitor")
  /// The `moon` icon, in the people and misc group.
  public static let moon = Self(rawValue: "moon")
  /// The `more` icon, in the arrows and navigation group.
  public static let more = Self(rawValue: "more")
  /// The `newspaper` icon, in the files and documents group.
  public static let newspaper = Self(rawValue: "newspaper")
  /// The `note` icon, in the files and documents group.
  public static let note = Self(rawValue: "note")
  /// The `open` icon, in the playback and actions group.
  public static let open = Self(rawValue: "open")
  /// The `palette` icon, in the text and editing group.
  public static let palette = Self(rawValue: "palette")
  /// The `path-insert` icon, in the text and editing group.
  public static let pathInsert = Self(rawValue: "path-insert")
  /// The `pause` icon, in the playback and actions group.
  public static let pause = Self(rawValue: "pause")
  /// The `peek` icon, in the layout and windows group.
  public static let peek = Self(rawValue: "peek")
  /// The `pen` icon, in the text and editing group.
  public static let pen = Self(rawValue: "pen")
  /// The `pi-mark` icon, in the apps and brands group.
  public static let piMark = Self(rawValue: "pi-mark")
  /// The `pin` icon, in the development and system group.
  public static let pin = Self(rawValue: "pin")
  /// The `pip` icon, in the layout and windows group.
  public static let pip = Self(rawValue: "pip")
  /// The `pip-bl` icon, in the layout and windows group.
  public static let pipBl = Self(rawValue: "pip-bl")
  /// The `pip-exit` icon, in the layout and windows group.
  public static let pipExit = Self(rawValue: "pip-exit")
  /// The `pip-tl` icon, in the layout and windows group.
  public static let pipTl = Self(rawValue: "pip-tl")
  /// The `pip-tr` icon, in the layout and windows group.
  public static let pipTr = Self(rawValue: "pip-tr")
  /// The `play` icon, in the playback and actions group.
  public static let play = Self(rawValue: "play")
  /// The `plug` icon, in the development and system group.
  public static let plug = Self(rawValue: "plug")
  /// The `plus` icon, in the status and alerts group.
  public static let plus = Self(rawValue: "plus")
  /// The `power` icon, in the playback and actions group.
  public static let power = Self(rawValue: "power")
  /// The `prompt` icon, in the text and editing group.
  public static let prompt = Self(rawValue: "prompt")
  /// The `pull` icon, in the version control group.
  public static let pull = Self(rawValue: "pull")
  /// The `push` icon, in the version control group.
  public static let push = Self(rawValue: "push")
  /// The `puzzle` icon, in the development and system group.
  public static let puzzle = Self(rawValue: "puzzle")
  /// The `rebase` icon, in the version control group.
  public static let rebase = Self(rawValue: "rebase")
  /// The `redo` icon, in the playback and actions group.
  public static let redo = Self(rawValue: "redo")
  /// The `reel` icon, in the playback and actions group.
  public static let reel = Self(rawValue: "reel")
  /// The `repeat` icon, in the playback and actions group.
  public static let `repeat` = Self(rawValue: "repeat")
  /// The `revert` icon, in the version control group.
  public static let revert = Self(rawValue: "revert")
  /// The `rewind` icon, in the playback and actions group.
  public static let rewind = Self(rawValue: "rewind")
  /// The `rocket` icon, in the people and misc group.
  public static let rocket = Self(rawValue: "rocket")
  /// The `run` icon, in the playback and actions group.
  public static let run = Self(rawValue: "run")
  /// The `save` icon, in the files and documents group.
  public static let save = Self(rawValue: "save")
  /// The `scale` icon, in the people and misc group.
  public static let scale = Self(rawValue: "scale")
  /// The `scissors` icon, in the playback and actions group.
  public static let scissors = Self(rawValue: "scissors")
  /// The `search` icon, in the development and system group.
  public static let search = Self(rawValue: "search")
  /// The `selection` icon, in the text and editing group.
  public static let selection = Self(rawValue: "selection")
  /// The `send` icon, in the playback and actions group.
  public static let send = Self(rawValue: "send")
  /// The `server` icon, in the development and system group.
  public static let server = Self(rawValue: "server")
  /// The `share` icon, in the playback and actions group.
  public static let share = Self(rawValue: "share")
  /// The `shield` icon, in the status and alerts group.
  public static let shield = Self(rawValue: "shield")
  /// The `shield-alert` icon, in the status and alerts group.
  public static let shieldAlert = Self(rawValue: "shield-alert")
  /// The `shrink` icon, in the arrows and navigation group.
  public static let shrink = Self(rawValue: "shrink")
  /// The `sidebar` icon, in the layout and windows group.
  public static let sidebar = Self(rawValue: "sidebar")
  /// The `slash` icon, in the status and alerts group.
  public static let slash = Self(rawValue: "slash")
  /// The `slash-circle` icon, in the status and alerts group.
  public static let slashCircle = Self(rawValue: "slash-circle")
  /// The `sliders` icon, in the development and system group.
  public static let sliders = Self(rawValue: "sliders")
  /// The `sort-x` icon, in the development and system group.
  public static let sortX = Self(rawValue: "sort-x")
  /// The `sparkle` icon, in the people and misc group.
  public static let sparkle = Self(rawValue: "sparkle")
  /// The `split` icon, in the version control group.
  public static let split = Self(rawValue: "split")
  /// The `split-down` icon, in the version control group.
  public static let splitDown = Self(rawValue: "split-down")
  /// The `stack` icon, in the layout and windows group.
  public static let stack = Self(rawValue: "stack")
  /// The `stash` icon, in the version control group.
  public static let stash = Self(rawValue: "stash")
  /// The `stethoscope` icon, in the development and system group.
  public static let stethoscope = Self(rawValue: "stethoscope")
  /// The `stop` icon, in the playback and actions group.
  public static let stop = Self(rawValue: "stop")
  /// The `sun` icon, in the people and misc group.
  public static let sun = Self(rawValue: "sun")
  /// The `swap` icon, in the development and system group.
  public static let swap = Self(rawValue: "swap")
  /// The `tabs-h` icon, in the layout and windows group.
  public static let tabsH = Self(rawValue: "tabs-h")
  /// The `tabs-v` icon, in the layout and windows group.
  public static let tabsV = Self(rawValue: "tabs-v")
  /// The `tag` icon, in the development and system group.
  public static let tag = Self(rawValue: "tag")
  /// The `terminal` icon, in the development and system group.
  public static let terminal = Self(rawValue: "terminal")
  /// The `tern` icon, in the apps and brands group.
  public static let tern = Self(rawValue: "tern")
  /// The `timer` icon, in the status and alerts group.
  public static let timer = Self(rawValue: "timer")
  /// The `trash` icon, in the files and documents group.
  public static let trash = Self(rawValue: "trash")
  /// The `tree` icon, in the layout and windows group.
  public static let tree = Self(rawValue: "tree")
  /// The `type` icon, in the text and editing group.
  public static let type = Self(rawValue: "type")
  /// The `underline` icon, in the text and editing group.
  public static let underline = Self(rawValue: "underline")
  /// The `undo` icon, in the playback and actions group.
  public static let undo = Self(rawValue: "undo")
  /// The `unified` icon, in the version control group.
  public static let unified = Self(rawValue: "unified")
  /// The `user` icon, in the people and misc group.
  public static let user = Self(rawValue: "user")
  /// The `users` icon, in the people and misc group.
  public static let users = Self(rawValue: "users")
  /// The `vector` icon, in the text and editing group.
  public static let vector = Self(rawValue: "vector")
  /// The `vibrate` icon, in the playback and actions group.
  public static let vibrate = Self(rawValue: "vibrate")
  /// The `wand` icon, in the text and editing group.
  public static let wand = Self(rawValue: "wand")
  /// The `warn` icon, in the status and alerts group.
  public static let warn = Self(rawValue: "warn")
  /// The `wave` icon, in the playback and actions group.
  public static let wave = Self(rawValue: "wave")
  /// The `wrench` icon, in the development and system group.
  public static let wrench = Self(rawValue: "wrench")
  /// The `x` icon, in the status and alerts group.
  public static let x = Self(rawValue: "x")
  /// The `x-circle` icon, in the status and alerts group.
  public static let xCircle = Self(rawValue: "x-circle")
  /// The `zoom-in` icon, in the arrows and navigation group.
  public static let zoomIn = Self(rawValue: "zoom-in")
  /// The `zoom-out` icon, in the arrows and navigation group.
  public static let zoomOut = Self(rawValue: "zoom-out")

  /// The name.
  public let rawValue: String

  /// The icon named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }

  /// The icon of a program Tern knows: `app-` and the program's name, such as `app-vim`
  /// for `app(.vim)`.
  public static func app(_ program: AppIcon) -> Self {
    Self(rawValue: "app-" + program.rawValue)
  }

  /// A file or folder glyph from Material Icon Theme, filled: `mi-` and the theme's icon
  /// id, such as `mi-rust`, `mi-typescript`, `mi-docker`, `mi-folder-src` or
  /// `mi-folder-src-open`. These are the glyphs the Files pane picks by name; the
  /// reference counts about a thousand.
  public static func material(_ id: String) -> Self {
    Self(rawValue: "mi-" + id)
  }

  /// A model provider's logo, drawn in the brand's colors, the current text color, or
  /// both, from omp's provider id as it is: `provider:` and the id, such as
  /// `provider:anthropic` or `provider:llama.cpp`. Tern turns each character that is not
  /// a letter or digit into `-` (`provider:llama.cpp` is `provider-llama-cpp`), and a
  /// provider without a logo of its own shows its brand's (`apple` shows
  /// `provider-apple-intelligence`). A provider Tern has no logo for names no icon.
  /// `provider:<id>` names a provider's logo wherever an icon name goes.
  public static func provider(_ id: String) -> Self {
    Self(rawValue: "provider:" + id)
  }
}

/// A program Tern has an icon for (`app-*`, the `app-` icon names): its name in Tern's
/// catalog without the prefix, so `vim` for `app-vim`. The members are the 18 programs the
/// protocol's reference lists, which follow the programs Tern knows; a program Tern adds
/// later is `init(rawValue:)`. `IconName.app(_:)` takes one and returns its icon.
public struct AppIcon: Hashable, RawRepresentable, Sendable {
  /// The `app-btop` icon.
  public static let btop = Self(rawValue: "btop")
  /// The `app-bun` icon.
  public static let bun = Self(rawValue: "bun")
  /// The `app-claude` icon.
  public static let claude = Self(rawValue: "claude")
  /// The `app-codex` icon.
  public static let codex = Self(rawValue: "codex")
  /// The `app-deno` icon.
  public static let deno = Self(rawValue: "deno")
  /// The `app-docker` icon.
  public static let docker = Self(rawValue: "docker")
  /// The `app-go` icon.
  public static let go = Self(rawValue: "go")
  /// The `app-hammer` icon.
  public static let hammer = Self(rawValue: "hammer")
  /// The `app-helix` icon.
  public static let helix = Self(rawValue: "helix")
  /// The `app-hermes` icon.
  public static let hermes = Self(rawValue: "hermes")
  /// The `app-htop` icon.
  public static let htop = Self(rawValue: "htop")
  /// The `app-java` icon.
  public static let java = Self(rawValue: "java")
  /// The `app-node` icon.
  public static let node = Self(rawValue: "node")
  /// The `app-omp` icon.
  public static let omp = Self(rawValue: "omp")
  /// The `app-python` icon.
  public static let python = Self(rawValue: "python")
  /// The `app-ruby` icon.
  public static let ruby = Self(rawValue: "ruby")
  /// The `app-rust` icon.
  public static let rust = Self(rawValue: "rust")
  /// The `app-vim` icon.
  public static let vim = Self(rawValue: "vim")

  /// The program's name, without `app-`.
  public let rawValue: String

  /// The program named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A name a handler answers: the `act` of the `action` event the terminal sends when a
/// node's pointer action or menu row runs it. `copy` and `open` are the terminal's own.
/// A program names its own acts, so an act is also written with a string literal.
public struct Act: ExpressibleByStringLiteral, NamedValue {
  /// Copies the node's text, or its `href`; the terminal runs it.
  public static let copy = Self(rawValue: "copy")
  /// Opens the node's `href`; the terminal runs it.
  public static let open = Self(rawValue: "open")

  /// The name.
  public let rawValue: String

  /// The act named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }

  /// The act named `value`.
  public init(stringLiteral value: String) {
    self.init(rawValue: value)
  }
}

/// A flex basis (`basis`).
public enum Basis: Hashable, PropValue, Sendable {
  /// The node's own size, without shrinking.
  case content
  /// This fraction of the parent (`0.5` is half).
  case fraction(Double)

  var json: JSONValue {
    switch self {
    case .content: .string("content")
    case .fraction(let fraction): .number(fraction)
    }
  }
}

/// A size bound (`min.w`, `max.h`): never in pixels, so a view scales with the font.
public enum Extent: Hashable, PropValue, Sendable {
  /// This many character cells (`"44ch"`).
  case characters(Int)
  /// This fraction of the parent (`0.5` is half).
  case fraction(Double)
  /// This many lines of text (`"3lines"`).
  case lines(Int)

  var json: JSONValue {
    switch self {
    case .characters(let count): .string(String(count) + "ch")
    case .fraction(let fraction): .number(fraction)
    case .lines(let count): .string(String(count) + "lines")
    }
  }
}

/// A row of a menu: a `menu`'s, a `menubar`'s, a node's right-click menu (`actions.menu`)
/// or its hold menu (`actions.hold`). A row runs an act; the separator and a header run
/// none.
public struct MenuItem: ExpressibleByStringLiteral, Hashable, Sendable {
  /// What the entry is.
  private enum Entry: Hashable, Sendable {
    /// A row running an act, written as its name.
    case act(Act)
    /// A section's title.
    case header(String)
    /// A row with its fields: `id` and the others given.
    case row(Act, Row)
    /// A line between groups of rows.
    case separator
  }

  /// A row's fields other than its act.
  private struct Row: Hashable, Sendable {
    var checked: Bool?  // swiftlint:disable:this discouraged_optional_boolean
    var danger = false
    var detail: String?
    var disabled = false
    var disabledReason: String?
    var icon: IconName?
    var items: [MenuItem] = []
    var keys: Keys?
    var label: String?
    var radio: String?
  }

  /// A row's keys, in the form it was given them: a string as a string, a list as a list.
  private enum Keys: Hashable, Sendable {
    case one(String)
    case several([String])

    var json: JSONValue {
      switch self {
      case .one(let key): .string(key)
      case .several(let keys): .array(keys.map(JSONValue.string))
      }
    }
  }

  /// A line between groups of rows (`"-"`).
  public static let separator = Self(entry: .separator)

  /// The entry.
  private let entry: Entry

  /// The act the row runs, or nil for the separator and a header.
  var act: Act? {
    switch entry {
    case .act(let act), .row(let act, _): act
    case .header, .separator: nil
    }
  }

  /// The entry, as the wire carries it.
  var json: JSONValue {
    switch entry {
    case .act(let act): return .string(act.rawValue)
    case .header(let title): return .object(["header": .string(title)])
    case .separator: return .string("-")
    case .row(let act, let row):
      var fields: [String: JSONValue] = ["id": .string(act.rawValue)]
      fields["label"] = row.label.map(JSONValue.string)
      fields["icon"] = row.icon?.json
      fields["keys"] = row.keys?.json
      fields["detail"] = row.detail.map(JSONValue.string)
      fields["checked"] = row.checked.map(JSONValue.bool)
      fields["radio"] = row.radio.map(JSONValue.string)
      if let reason = row.disabledReason {
        fields["disabled"] = .string(reason)
      } else if row.disabled {
        fields["disabled"] = .bool(true)
      }
      if row.danger {
        fields["danger"] = .bool(true)
      }
      if !row.items.isEmpty {
        fields["items"] = .array(row.items.map(\.json))
      }
      return .object(fields)
    }
  }

  /// A row labeled with its act, written as its name, or the separator when written
  /// `"-"`, as the wire writes them.
  public init(stringLiteral value: String) {
    entry = value == "-" ? .separator : .act(Act(rawValue: value))
  }

  /// A row that runs `act`, labeled `label` (by default from the act: `open-file` reads
  /// "Open file") and led by `icon`.
  public init(_ act: Act, label: String? = nil, icon: IconName? = nil) {
    entry = .row(act, Row(icon: icon, label: label))
  }

  private init(entry: Entry) {
    self.entry = entry
  }

  /// A section's title, `title`, which runs nothing (`header`).
  public static func header(_ title: String) -> Self {
    Self(entry: .header(title))
  }

  /// This row with `change` made to its fields; the separator and a header have none,
  /// and a row written as its name gains them.
  private func changing(_ change: (inout Row) -> Void) -> Self {
    var row: Row
    let act: Act
    switch entry {
    case .act(let named):
      act = named
      row = Row()
    case .row(let named, let fields):
      act = named
      row = fields
    case .header, .separator:
      return self
    }
    change(&row)
    return Self(entry: .row(act, row))
  }

  /// This row showing `key` at its right, display only (`keys`, one string): `"enter"`.
  public func keyboardShortcut(_ key: String) -> Self {
    changing { $0.keys = .one(key) }
  }

  /// This row showing `keys` at its right, display only (`keys`, a list, even of one
  /// key): `["D"]`.
  public func keyboardShortcut(_ keys: [String]) -> Self {
    changing { $0.keys = .several(keys) }
  }

  /// This row showing the keys `first`, `second` and `more` at its right, display only
  /// (`keys`, a list): `"cmd", "shift", "C"` reads ⌘⇧C.
  public func keyboardShortcut(_ first: String, _ second: String, _ more: String...)
    -> Self
  {
    changing { $0.keys = .several([first, second] + more) }
  }

  /// This row with `detail` as a second line under its label (`detail`); a right-click
  /// menu shows it as the tooltip.
  public func detail(_ detail: String) -> Self {
    changing { $0.detail = detail }
  }

  /// This row as a check row, checked while `checked` (`checked`): choosing it sends the
  /// new state as the `action` event's `checked`.
  public func checked(_ checked: Bool = true) -> Self {
    changing { $0.checked = checked }
  }

  /// This row as a radio row of the group `group` (`radio`): choosing it turns the
  /// group's others off.
  public func radio(_ group: String) -> Self {
    changing { $0.radio = group }
  }

  /// This row dimmed and not choosable when `disabled` is true (`disabled`).
  public func disabled(_ disabled: Bool = true) -> Self {
    changing {
      $0.disabled = disabled
      $0.disabledReason = nil
    }
  }

  /// This row dimmed and not choosable, with `reason` as its tooltip (`disabled`).
  public func disabled(reason: String) -> Self {
    changing { $0.disabledReason = reason }
  }

  /// This row drawn in the error color, for what destroys (`danger`).
  public func danger(_ danger: Bool = true) -> Self {
    changing { $0.danger = danger }
  }

  /// This row opening `items` beside it as a submenu (`items`); the row itself then
  /// sends nothing.
  public func submenu(_ items: [Self]) -> Self {
    changing { $0.items = items }
  }
}

/// Where a text that doesn't fit is cut (`truncate`): a `text`'s, a `table` column's.
/// Any other name reads as ``end``.
public struct Truncation: NamedValue, PropValue {
  /// The end, keeping the start (`abcd…`).
  public static let end = Self(rawValue: "end")
  /// The middle, keeping both ends (`ab…yz`).
  public static let middle = Self(rawValue: "middle")
  /// The start, keeping the end (`…wxyz`).
  public static let start = Self(rawValue: "start")

  /// The name.
  public let rawValue: String

  /// The cut named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A small labeled chip (`{text, tone?, title?}`): a `tool`'s and an `agent`'s `badges`,
/// a `picker` item's.
public struct Chip: Hashable, PropValue, Sendable {
  /// The chip's text.
  let text: String
  /// Its tone.
  let tone: Tone?
  /// Its tooltip.
  let help: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["text": .string(text)]
    fields["tone"] = tone?.json
    fields["title"] = help.map(JSONValue.string)
    return .object(fields)
  }

  /// A chip reading `text` in `tone`, with `help` as its tooltip (`title`).
  public init(_ text: String, tone: Tone? = nil, help: String? = nil) {
    self.text = text
    self.tone = tone
    self.help = help
  }
}

/// An icon button that runs an act (`{act, icon?, title?}`): an `attachment`'s and a
/// `message`'s `actions`, a list rather than the common `actions` table. A click sends an
/// `action` event with the act, which a handler of the act (`onAction`) answers.
public struct IconAct: Hashable, PropValue, Sendable {
  /// The act a click runs.
  let act: Act
  /// Its icon.
  let icon: IconName?
  /// Its tooltip and accessible name.
  let help: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["act": act.json]
    fields["icon"] = icon?.json
    fields["title"] = help.map(JSONValue.string)
    return .object(fields)
  }

  /// A button running `act`, drawn as `icon` (by default the act's own), with `help` as
  /// its tooltip and accessible name (`title`; by default the act, capitalized).
  public init(_ act: Act, icon: IconName? = nil, help: String? = nil) {
    self.act = act
    self.icon = icon
    self.help = help
  }
}

/// One stacked part of a meter (`parts`): a `meter`'s, a `table` meter cell's.
public struct MeterPart: Hashable, PropValue, Sendable {
  /// The part's value.
  let value: Double
  /// The theme or span token it is filled with.
  let token: SpanToken?
  /// Its name in the tooltip.
  let label: String?
  /// Whether it is striped.
  let hatch: Bool

  var json: JSONValue {
    var fields: [String: JSONValue] = ["value": .number(value)]
    fields["token"] = token?.json
    fields["label"] = label.map(JSONValue.string)
    if hatch {
      fields["hatch"] = .bool(true)
    }
    return .object(fields)
  }

  /// A part of `value` filled with `token`, named `label` in the tooltip, striped when
  /// `hatch` is true.
  public init(
    _ value: Double, token: SpanToken? = nil, label: String? = nil, hatch: Bool = false
  ) {
    self.value = value
    self.token = token
    self.label = label
    self.hatch = hatch
  }
}

/// A meter's warning and danger levels (`thresholds`): a `meter`'s, a `table` meter
/// cell's. At or above `bad` the fill reads bad, else at or above `warn` it warns.
public struct Thresholds: Hashable, PropValue, Sendable {
  /// The warning level.
  let warn: Double?
  /// The danger level.
  let bad: Double?

  var json: JSONValue {
    var fields: [String: JSONValue] = [:]
    fields["warn"] = warn.map(JSONValue.number)
    fields["bad"] = bad.map(JSONValue.number)
    return .object(fields)
  }

  /// Levels warning at `warn` and bad at `bad`.
  public init(warn: Double? = nil, bad: Double? = nil) {
    self.warn = warn
    self.bad = bad
  }
}
