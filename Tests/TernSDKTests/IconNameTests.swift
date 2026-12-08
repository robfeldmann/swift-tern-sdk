import TernSDK
import TernWire
import Testing

/// The icon names: each member of `IconName` is a name the protocol's reference lists
/// under "Icon names", spelled as it spells it, and the open families add their prefix.
struct IconNameTests {
  /// Each icon the reference lists except the `app-*` ones, written out from its table:
  /// the member and the name (the reference lists 208; the other 18 are `app-*`).
  static let listed: [(IconName, String)] = [
    (.activity, "activity"),
    (.alignCenter, "align-center"),
    (.alignJustify, "align-justify"),
    (.alignLeft, "align-left"),
    (.alignRight, "align-right"),
    (.arrowDown, "arrow-down"),
    (.arrowLeft, "arrow-left"),
    (.arrowRight, "arrow-right"),
    (.arrowUp, "arrow-up"),
    (.back, "back"),
    (.bell, "bell"),
    (.binary, "binary"),
    (.blur, "blur"),
    (.bold, "bold"),
    (.bolt, "bolt"),
    (.box, "box"),
    (.braces, "braces"),
    (.brain, "brain"),
    (.branch, "branch"),
    (.broadcast, "broadcast"),
    (.bug, "bug"),
    (.canvas, "canvas"),
    (.cart, "cart"),
    (.chart, "chart"),
    (.check, "check"),
    (.cherry, "cherry"),
    (.chev, "chev"),
    (.chevR, "chev-r"),
    (.chevUp, "chev-up"),
    (.clipboard, "clipboard"),
    (.clock, "clock"),
    (.code, "code"),
    (.columns, "columns"),
    (.commit, "commit"),
    (.compass, "compass"),
    (.copy, "copy"),
    (.cornerDownRight, "corner-down-right"),
    (.cpu, "cpu"),
    (.cursor, "cursor"),
    (.database, "database"),
    (.diagram, "diagram"),
    (.diff, "diff"),
    (.doc, "doc"),
    (.dockDown, "dock-down"),
    (.dockLeft, "dock-left"),
    (.dockRight, "dock-right"),
    (.dockUp, "dock-up"),
    (.download, "download"),
    (.eraser, "eraser"),
    (.expand, "expand"),
    (.eye, "eye"),
    (.eyeOff, "eye-off"),
    (.fastForward, "fast-forward"),
    (.fetch, "fetch"),
    (.file, "file"),
    (.fileCode, "file-code"),
    (.fileImage, "file-image"),
    (.filePdf, "file-pdf"),
    (.filePlus, "file-plus"),
    (.files, "files"),
    (.fit, "fit"),
    (.flame, "flame"),
    (.flow, "flow"),
    (.folder, "folder"),
    (.folderGo, "folder-go"),
    (.folderMinus, "folder-minus"),
    (.folderOpen, "folder-open"),
    (.folderPlus, "folder-plus"),
    (.footprints, "footprints"),
    (.forward, "forward"),
    (.frameNext, "frame-next"),
    (.framePrev, "frame-prev"),
    (.funnel, "funnel"),
    (.funnelX, "funnel-x"),
    (.gauge, "gauge"),
    (.gear, "gear"),
    (.globe, "globe"),
    (.grid, "grid"),
    (.grip, "grip"),
    (.hash, "hash"),
    (.help, "help"),
    (.history, "history"),
    (.image, "image"),
    (.inbox, "inbox"),
    (.info, "info"),
    (.ink, "ink"),
    (.italic, "italic"),
    (.kanban, "kanban"),
    (.key, "key"),
    (.keyboard, "keyboard"),
    (.keyRound, "key-round"),
    (.laptop, "laptop"),
    (.layers, "layers"),
    (.lightbulb, "lightbulb"),
    (.link, "link"),
    (.list, "list"),
    (.listChecks, "list-checks"),
    (.lock, "lock"),
    (.logIn, "log-in"),
    (.logo, "logo"),
    (.logOut, "log-out"),
    (.markdown, "markdown"),
    (.merge, "merge"),
    (.message, "message"),
    (.mic, "mic"),
    (.minimize, "minimize"),
    (.minus, "minus"),
    (.monitor, "monitor"),
    (.moon, "moon"),
    (.more, "more"),
    (.newspaper, "newspaper"),
    (.note, "note"),
    (.open, "open"),
    (.palette, "palette"),
    (.pathInsert, "path-insert"),
    (.pause, "pause"),
    (.peek, "peek"),
    (.pen, "pen"),
    (.piMark, "pi-mark"),
    (.pin, "pin"),
    (.pip, "pip"),
    (.pipBl, "pip-bl"),
    (.pipExit, "pip-exit"),
    (.pipTl, "pip-tl"),
    (.pipTr, "pip-tr"),
    (.play, "play"),
    (.plug, "plug"),
    (.plus, "plus"),
    (.power, "power"),
    (.prompt, "prompt"),
    (.pull, "pull"),
    (.push, "push"),
    (.puzzle, "puzzle"),
    (.rebase, "rebase"),
    (.redo, "redo"),
    (.reel, "reel"),
    (.repeat, "repeat"),
    (.revert, "revert"),
    (.rewind, "rewind"),
    (.rocket, "rocket"),
    (.run, "run"),
    (.save, "save"),
    (.scale, "scale"),
    (.scissors, "scissors"),
    (.search, "search"),
    (.selection, "selection"),
    (.send, "send"),
    (.server, "server"),
    (.share, "share"),
    (.shield, "shield"),
    (.shieldAlert, "shield-alert"),
    (.shrink, "shrink"),
    (.sidebar, "sidebar"),
    (.slash, "slash"),
    (.slashCircle, "slash-circle"),
    (.sliders, "sliders"),
    (.sortX, "sort-x"),
    (.sparkle, "sparkle"),
    (.split, "split"),
    (.splitDown, "split-down"),
    (.stack, "stack"),
    (.stash, "stash"),
    (.stethoscope, "stethoscope"),
    (.stop, "stop"),
    (.sun, "sun"),
    (.swap, "swap"),
    (.tabsH, "tabs-h"),
    (.tabsV, "tabs-v"),
    (.tag, "tag"),
    (.terminal, "terminal"),
    (.tern, "tern"),
    (.timer, "timer"),
    (.trash, "trash"),
    (.tree, "tree"),
    (.type, "type"),
    (.underline, "underline"),
    (.undo, "undo"),
    (.unified, "unified"),
    (.user, "user"),
    (.users, "users"),
    (.vector, "vector"),
    (.vibrate, "vibrate"),
    (.wand, "wand"),
    (.warn, "warn"),
    (.wave, "wave"),
    (.wrench, "wrench"),
    (.x, "x"),
    (.xCircle, "x-circle"),
    (.zoomIn, "zoom-in"),
    (.zoomOut, "zoom-out"),
  ]

  /// The 18 programs the reference lists as `app-*`, written out from its table: the
  /// member and the name without the prefix.
  static let apps: [(AppIcon, String)] = [
    (.btop, "btop"),
    (.bun, "bun"),
    (.claude, "claude"),
    (.codex, "codex"),
    (.deno, "deno"),
    (.docker, "docker"),
    (.go, "go"),
    (.hammer, "hammer"),
    (.helix, "helix"),
    (.hermes, "hermes"),
    (.htop, "htop"),
    (.java, "java"),
    (.node, "node"),
    (.omp, "omp"),
    (.python, "python"),
    (.ruby, "ruby"),
    (.rust, "rust"),
    (.vim, "vim"),
  ]

  /// The props of the main node of a page of `element`.
  static func props(_ element: some Element<Never>) -> [String: JSONValue] {
    Page<Never>(main: element).render().regions.main?.props ?? [:]
  }

  @Test func `the table holds 190 distinct names`() {
    #expect(Self.listed.count == 190)
    #expect(Set(Self.listed.map(\.1)).count == 190)
  }

  @Test func `each member's name is the reference's`() {
    for (icon, name) in Self.listed {
      #expect(icon.rawValue == name)
    }
  }

  @Test func `each app's name is the reference's, without the prefix`() {
    #expect(Self.apps.count == 18)
    for (app, name) in Self.apps {
      #expect(app.rawValue == name)
    }
  }

  @Test func `an app is app- and its name`() {
    #expect(IconName.app(.vim).rawValue == "app-vim")
    #expect(IconName.app(.btop).rawValue == "app-btop")
    #expect(IconName.app(.init(rawValue: "zed")).rawValue == "app-zed")
  }

  @Test func `a Material Icon Theme glyph is mi- and its id`() {
    #expect(IconName.material("rust").rawValue == "mi-rust")
    #expect(IconName.material("folder-src-open").rawValue == "mi-folder-src-open")
  }

  @Test func `a provider's logo is provider: and omp's id as it is`() {
    #expect(IconName.provider("anthropic").rawValue == "provider:anthropic")
    #expect(IconName.provider("llama.cpp").rawValue == "provider:llama.cpp")
    #expect(
      IconName.provider("cloudflare-workers-ai").rawValue
        == "provider:cloudflare-workers-ai")
  }

  @Test func `a member and a family's icon reach the wire as their names`() {
    #expect(Self.props(Icon(.arrowLeft))["name"] == "arrow-left")
    #expect(Self.props(Icon(.`repeat`))["name"] == "repeat")
    #expect(Self.props(Icon(.app(.vim)))["name"] == "app-vim")
    #expect(Self.props(Icon(.material("folder-src")))["name"] == "mi-folder-src")
    #expect(Self.props(Icon(.provider("llama.cpp")))["name"] == "provider:llama.cpp")
  }
}
