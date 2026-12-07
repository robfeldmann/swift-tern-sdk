import TernCore
import TernSDK
import TernWire
import Testing

extension KindCoverage {
  /// The text page's kinds: each written kind's sample, and the kinds not written yet.
  static var text: PageKinds {
    PageKinds(unwritten: []) {
      Text("Saved")
      Md("## Release")
      Math("e^{i\\pi} + 1 = 0")
      Ansi("\u{1b}[32mok\u{1b}[0m")
      Rows(["name  size"])
      Diff("@@ -1 +1 @@\n-a\n+b\n")
      Code("let x = 1")
    }
  }
}

/// The reference's text page, rebuilt with the SDK's builders, against the recording of
/// the page as Tern's TypeScript SDK sent it.
@Suite(.timeLimit(.minutes(1)))
struct TextPageTests {
  /// The Markdown source of the `md` screen's document, as its program writes it.
  static let document: String = [
    "## Release\n\n# Overview\n\n### Details\n\n##### Small heading\n\n",
    "###### Smallest heading\n\n",
    "> [!WARNING]\n> Tag only from `main`.\n\n",
    "> [!NOTE]\n> Read the **notes** first.\n\n",
    "> [!TIP]\n> Use `--dry-run` to preview.\n\n",
    "> [!IMPORTANT]\n> Keep the lock file.\n\n",
    "> [!CAUTION]\n> This drops the cache.\n\n",
    "- [x] changelog, see [notes](https://example.com)\n- [ ] tag `v1.4.0`\n\n",
    "| Check | Risk |\n| --- | :---: |\n| Migrations | high |\n",
    "| Docs | medium |\n| Badge | Low |\n\n",
    "Some *emphasis*, **strong**, ~~old~~ text, and https://example.com/docs. ",
    "Mail ada@example.com.\n",
    "A second line of the same paragraph, with a hard break  \n",
    "and a backslash break\\\nthird line.\n\n",
    #"Energy: $E = mc^2$, or \(a^2 + b^2 = c^2\) inline."#, "\n\n",
    #"$$\int_0^1 x^2\,dx = \frac{1}{3}$$"#, "\n\n",
    #"\[ \sum_{k=1}^{n} k \]"#, "\n\n",
    #"\begin{aligned} a &= b \\ c &= d \end{aligned}"#, "\n\n",
    "Accent `#7c5cff`, the file `src/routes/users.ts:42` and `crates/x/y.rs:10-20`.\n\n",
    "Nerd icon \u{f07b} folder, and raw <kbd>html</kbd> stays literal.\n\n",
    "![Build graph](graph.png)\n\n1. first\n2. second\n   - nested\n\n",
    "> A quoted line.\n\n---\n\n",
    "```rust\nfn main() { println!(\"ship\"); }\n```\n\n",
    "```sh\nmake test\n```\n\n",
    "```mermaid\ngraph LR\n  A[Build] --> B[Test]\n```\n",
  ].joined()

  /// The recording, replayed.
  let page: RecordedPage

  init() throws {
    page = try RecordedPage("text")
  }

  @Test func `text`() {
    page.expect(screen: "text") {
      Text("Plain text: one unstyled span, used when spans is absent.").id("plain")
      Text(
        "Word wrap breaks between words, and a word longer than the line breaks by ",
        "character: abcdefghijklmnopqrstuvwxyz0123456789."
      )
      .wrap(.word)
      .id("word")
      Text(
        """
        Character wrap breaks anywhere, even inside \
        abcdefghijklmnopqrstuvwxyz0123456789\u{20}
        """,
        "and paths like src/routes/users.ts."
      )
      .wrap(.char)
      .id("char")
      Text(TextSpan("First line, kept on one line.\nSecond line, also kept whole."))
        .wrap(.none)
        .id("none")
      Text(
        """
        A paragraph of prose is easier to read when its lines stop at a \
        comfortable length,\u{20}
        """,
        """
        so this one is set with the prose measure and wraps well before the edge of a \
        wide pane.
        """
      )
      .measure(.prose)
      .wrap(.word)
      .help("A paragraph capped at the prose measure")
      .id("prose")
      Text(
        "Edited ", TextSpan("app/src/routes/users.ts", .path), " ",
        TextSpan("+12", .ins, .num), " ", TextSpan("-3", .del, .num), " in ",
        TextSpan("two files", .strong), "."
      )
      .id("spans")
      Text(TextSpan("Double-click to open", .accent))
        .gestures(doubleClick: .open)
        .id("action")
    }
  }

  @Test func `text fit`() {
    let scanning = "Scanning the project for symbols and imports"
    page.expect(screen: "text fit") {
      Text(TextSpan("end    ", .dim), TextSpan(scanning)).truncationMode(.end).id("end")
      Text(TextSpan("start  ", .dim), TextSpan(scanning)).truncationMode(.start).id(
        "start")
      Text(TextSpan("middle ", .dim), TextSpan(scanning)).truncationMode(.middle).id(
        "middle")
      Text(
        TextSpan("path   ", .dim), TextSpan("Edited ", .muted),
        TextSpan("app/server/src/routes/users.ts", .path), TextSpan(" +12", .ins, .num)
      )
      .truncationMode(.middle)
      .id("path")
      Text(
        TextSpan("lines=2 ", .dim),
        TextSpan(
          "Scanning the project for symbols and imports, "
            + "then rebuilding the type cache for each open file.")
      )
      .lineLimit(2)
      .id("lines")
      Text(
        TextSpan(
          "lines=0 is no clamp: this sentence keeps every word it has, "
            + "however far it wraps across the line.")
      )
      .lineLimit(0)
      .id("lines-zero")
      Text(
        TextSpan(
          "wrap none, cut at the end: Scanning the project for symbols and imports")
      )
      .wrap(.none)
      .truncationMode(.end)
      .id("one-line")
      Text(
        TextSpan(
          "lines=1 keeps one line, cut at the start: "
            + "Scanning the project for symbols and imports")
      )
      .lineLimit(1)
      .truncationMode(.start)
      .id("lines-one")
    }
  }

  @Test func `text tokens`() {
    page.expect(screen: "text tokens") {
      Text(
        TextSpan("muted", .muted), " ", TextSpan("dim", .dim), " ",
        TextSpan("strong", .strong), " ", TextSpan("em", .em), " ",
        TextSpan("accent", .accent), " ", TextSpan("link", .link), " ",
        TextSpan("mark", .mark), " ", TextSpan("typo", .typo)
      )
      .id("tones")
      Text(
        TextSpan("success", .success), " ", TextSpan("warning", .warning), " ",
        TextSpan("error", .error), " ", TextSpan("info", .info), " ",
        TextSpan("pending", .pending), " ", TextSpan("bold alert", .strong, .error), " ",
        TextSpan("faint trail", .muted, .path)
      )
      .id("states")
      Text(
        TextSpan("title", .title), " ", TextSpan("code", .code), " ",
        TextSpan("mono 1,024", .mono), " ", TextSpan("num 42", .num), " ",
        TextSpan("path", .path), " ", TextSpan("+added", .ins), " ",
        TextSpan("-removed", .del), " ", TextSpan("hidden", .hide), "visible"
      )
      .id("code")
      Text(
        TextSpan("ctrl+r", .key), " ", TextSpan("shift+enter", .key), " ",
        TextSpan("f5", .key), " ", TextSpan("Tab to accept", .key)
      )
      .id("keys")
      Text(
        TextSpan("\u{f07b}", .icon), "folder", " ", "\u{f121} build", " ",
        TextSpan("\u{f00c}", .icon, .success), " done"
      )
      .id("icons")
      Text(
        TextSpan("syntaxKeyword", "syntaxKeyword"), " ", TextSpan("mdLink", "mdLink"),
        " ",
        TextSpan("toolDiffAdded", "toolDiffAdded"), " ",
        TextSpan("thinkingXhigh", "thinkingXhigh"), " ",
        TextSpan("statusLinePath", "statusLinePath"), " ",
        TextSpan("mdCodeBlock", "mdCodeBlock"), " ", TextSpan("bashMode", "bashMode"),
        " ",
        TextSpan("myTone", "myTone")
      )
      .id("programs")
    }
  }

  @Test func `linked text`() {
    page.expect(screen: "linked text") {
      Text(
        "See ", TextSpan("the docs", .link).link("https://example.com/docs"),
        " or write to ", TextSpan("ada@example.com").link("mailto:ada@example.com"), "."
      )
      .id("web")
      Text(
        "Open ", TextSpan("main.ts", .path).link("file:///home/dev/acme/src/main.ts"),
        " from the tree."
      )
      .id("file")
      Text(
        TextSpan("src/main.ts:12", .path).link("src/main.ts:12"), " ",
        TextSpan("src/app.rs#L10-L20", .path).link("src/app.rs#L10-L20"), " ",
        TextSpan("./README.md", .path).link("./README.md"), " ",
        TextSpan("~/notes.md", .path).link("~/notes.md")
      )
      .id("relative")
      Text(
        TextSpan("Edited ", .muted),
        TextSpan("app/server/src/routes/users.ts", .path)
          .link("file:///home/dev/acme/app/server/src/routes/users.ts")
      )
      .truncationMode(.middle)
      .id("path")
    }
  }

  @Test func `text citations`() {
    let reference = Citation(
      "https://pnpm.io/cli/install", title: "Install command reference")
    let failures = Citation(
      "https://github.com/pnpm/pnpm/issues/7019", title: "Frozen install failures")
    page.expect(screen: "text citations") {
      Text(
        TextSpan("The lockfile is behind the manifest").cite(
          Citation(
            "https://pnpm.io/cli/install", title: "pnpm install - frozen lockfile",
            snippet: "The job exits non-zero if lock entries need rewriting.")),
        TextSpan(" after the upgrade, and "),
        TextSpan("the frozen install step fails").cite(failures, reference),
        TextSpan(".")
      )
      .cite(.chip)
      .sources()
      .id("chip")
      Text(
        TextSpan("The lockfile is behind the manifest").cite(reference, failures),
        TextSpan(" after the upgrade.")
      )
      .cite(.pill)
      .id("pill")
      Text(
        TextSpan("The lock entries are stale").cite(
          Citation(
            "https://pnpm.io/cli/install", title: "Install command reference", number: 4,
            site: "pnpm.io")),
        TextSpan(" after the upgrade, and "),
        TextSpan("").cite(Citation("https://example.com/changelog", title: "Changelog")),
        TextSpan("the frozen install step fails.")
      )
      .cite(.note)
      .id("note")
    }
  }

  @Test func `text effects`() {
    page.expect(screen: "text effects") {
      Text(TextSpan("Working...", .muted).effect(.shimmer)).id("shimmer")
      Text(TextSpan("Awaiting your review", .pending).effect(.pulse)).id("pulse")
      Text(TextSpan("Still text", .strong).effect(.none)).id("none")
    }
  }

  @Test func `text streamed`() {
    let texts = [
      "Scanning the project", "Scanning the project for symbols",
      "Scanning the project for symbols and imports: done.",
    ]
    for (state, text) in texts.enumerated() {
      page.expect(screen: "text streamed", state: state) {
        Text(text).id("progress")
      }
    }
  }

  @Test func `md`() {
    page.expect(screen: "md") {
      Md(Self.document).stream(false).id("doc")
    }
  }

  @Test func `md streamed`() {
    let open = "Checking the build.\n\n- [x] lint\n- [ ] test\n\n"
    let closed = open + "```mermaid\ngraph LR\n  A --> B\n```\n\n"
    let steps: [(String, Bool)] = [
      (open + "```mermaid\ngraph LR\n  A --> B\n", true),
      (closed + "All checks run in `ci.yml`. Next: ", true),
      (
        closed + "All checks run in `ci.yml`. Next: tag `v1.4.0` after $E = mc^2$.\n\n"
          + "> [!TIP]\n> Re-run with `--retry`.", true
      ),
      (
        closed + "All checks run in `ci.yml`. Next: tag `v1.4.0` after $E = mc^2$.\n\n"
          + "> [!TIP]\n> Re-run with `--retry`.", false
      ),
    ]
    for (state, step) in steps.enumerated() {
      page.expect(screen: "md streamed", state: state) {
        Md(step.0).stream(step.1).id("answer")
      }
    }
  }

  @Test func `a plain string of marks goes out as a list`() {
    let word = "review"
    let built: [Md<Never>] = [
      Md("a").marks("review"), Md("a").marks(word), Md("a").marks(TextSpan("review")),
    ]
    for element in built {
      let node = Page<Never>(main: element).render().regions.main
      #expect(node?.props["marks"] == .array([.string("review")]))
    }
  }

  @Test func `md marks`() {
    page.expect(screen: "md marks") {
      Md("Ask @ada to run ship-it on main, then review the notes. See the review skill.")
        .marks([TextSpan("@ada", .accent), TextSpan("ship-it", .code), "review"])
        .id("prompt")
    }
  }

  @Test func `code`() {
    page.expect(screen: "code") {
      Code(
        "local M = {}\n\nfunction M.start(cfg)\n"
          + "  local sockt = socket.bind(cfg.host, cfg.port)\n"
          + "  log(\"bound \" .. cfg.port)\n  return sockt\nend\n\nreturn M\n"
      )
      .language("lua")
      .numbers()
      .start(40)
      .marks([
        CodeMark(line: 43, tone: .error, ranges: [8..<13]),
        CodeMark(line: 45, tone: .warning),
      ])
      .id("lua")
      Code(
        "local server = require(\"server\")\n"
          + "server.start({ host = \"127.0.0.1\", port = 8080, tls = false, retries = 3, "
          + "timeout = 30 })\n"
      )
      .path("src/server.lua")
      .numbers()
      .wrap()
      .id("path")
      Code("no grammar here\n").id("plain")
      Code(
        "const a = 1\nconst b = 2\nconst c = 3\nconst d = 4\nconst e = 5\nconst f = 6\n"
      )
      .language("ts")
      .numbers()
      .start(1)
      .marks([
        CodeMark(line: 1, tone: .success), CodeMark(line: 2, tone: .info),
        CodeMark(line: 3, tone: .pending), CodeMark(line: 4, tone: .muted),
        CodeMark(line: 5, tone: .user), CodeMark(line: 6, tone: .neutral),
      ])
      .id("tones")
    }
  }

  @Test func `code scored`() {
    page.expect(screen: "code scored") {
      Code(
        "local score = 0.9\nlocal cutoff = 1\nlocal rows = load_rows()\n"
          + "for _, row in ipairs(rows) do\n  row.hot = row.heat > cutoff\nend\n"
          + "local kept = filter(rows)\nreturn kept\n"
      )
      .language("lua")
      .numbers()
      .start(1)
      .overview()
      .marks([
        CodeMark(line: 1, tone: .accent, heat: 0.9, wash: [0.9, 0.3]),
        CodeMark(line: 2, heat: 0.2, wash: [0.2, 0.6]),
        CodeMark(line: 7, heat: 0.7),
        CodeMark(line: 8, tone: .warning, ranges: [0..<6]),
      ])
      .folds([
        CodeFold(
          from: 3, to: 6, label: "... [lines 3-6]", note: "4 lines below the cutoff",
          tone: .error,
          hovercard: Text<Never>(TextSpan("Line 5 scored 0.9, under the cutoff of 1"))
            .id("hint"))
      ])
      .id("scored")
      Code("a = 1\nb = 2\nc = 3\nd = 4\ne = 5\nf = 6\ng = 7\nh = 8\ni = 9\n")
        .language("lua")
        .numbers()
        .start(10)
        .folds([
          CodeFold(
            from: 11, to: 13, note: [TextSpan("generated", .muted)], tone: .info
          ).open(),
          CodeFold(from: 17, to: 17, label: "... [line 17]", note: "one line"),
        ])
        .id("folds")
    }
  }

  @Test func `code preview`() {
    page.expect(screen: "code preview") {
      Code(
        "fn serve() {\n    let cfg = Config::load();\n"
          + "    let server = Server::new(cfg);\n    server.run();\n"
          + "    println!(\"done\");\n}\n"
      )
      .language("rust")
      .numbers()
      .preview(lines: 3)
      .id("clamped")
      Code("let a = 1;\nlet b = 2;\nlet c = 3;\nlet d = 4;\nlet e = 5;\n")
        .language("rust")
        .nums([3, 4, 5, 20, 21])
        .marks([CodeMark(line: 20, tone: .accent, ranges: [4..<9])])
        .id("excerpt")
    }
  }

  @Test func `diff`() {
    let hunk =
      "@@ -3,4 +3,4 @@ function start(cfg)\n local port = cfg.port\n"
      + "-local host = cfg.host\n"
      + "+local host = cfg.host or \"127.0.0.1\"\n log(\"on \" .. port)\n"
    page.expect(screen: "diff") {
      Diff(
        hunk + " return serve(host, port)\n@@ -20,2 +20,3 @@ return {\n start = start,\n"
          + "+stop = stop,\n }\n"
      )
      .path("src/app.lua")
      .mode(.unified)
      .id("unified")
      Diff(hunk + " return serve(host, port)\n")
        .path("src/app.lua")
        .mode(.split)
        .id("split")
      Diff(hunks: [
        DiffHunk(
          oldStart: 1, newStart: 1,
          lines: [
            "-local retries = 1", "+local retries = 3", " local timeout = 30",
            "\\ No newline at end of file",
          ]),
        DiffHunk(oldStart: 40, newStart: 42, lines: [" end", "+return M"]),
      ])
      .language("lua")
      .mode(.auto)
      .id("hunks")
      Diff("").id("empty")
    }
  }

  @Test func `ansi`() {
    let esc = "\u{1b}"
    page.expect(screen: "ansi") {
      Ansi(
        "\(esc)[1;32m   Compiling\(esc)[0m tern-core v0.9.2\n"
          + "\(esc)[1;32m   Compiling\(esc)[0m tern-ui v0.9.2\n"
          + "\(esc)[1;33mwarning\(esc)[0m\(esc)[1m: unused variable: `port`\(esc)[0m\n"
          + "  \(esc)[34m-->\(esc)[0m src/server.rs:42:9\n"
          + "\(esc)[1;31merror[E0308]\(esc)[0m\(esc)[1m: mismatched types\(esc)[0m\n"
          + "  \(esc)[34m-->\(esc)[0m src/app.rs:17:5\n"
          + "\(esc)[2mFor more information, see\(esc)[0m "
          + "\(esc)]8;;https://doc.rust-lang.org/error_codes/E0308.html\(esc)\\E0308"
          + "\(esc)]8;;\(esc)\\\n"
          + "\(esc)[1;31merror\(esc)[0m: could not compile `tern-ui`"
      )
      .preview(lines: 7)
      .id("cargo")
      Ansi(
        "\(esc)[1mbold\(esc)[0m \(esc)[2mdim\(esc)[0m \(esc)[3mitalic\(esc)[0m "
          + "\(esc)[4munderline\(esc)[0m \(esc)[7mreverse\(esc)[0m "
          + "\(esc)[9mstrike\(esc)[0m\n"
          + "\(esc)[31mred\(esc)[0m \(esc)[32mgreen\(esc)[0m \(esc)[33myellow\(esc)[0m "
          + "\(esc)[34mblue\(esc)[0m \(esc)[35mmagenta\(esc)[0m \(esc)[36mcyan\(esc)[0m\n"
          + "\(esc)[90mbright black\(esc)[0m \(esc)[92mbright green\(esc)[0m "
          + "\(esc)[43m\(esc)[30m on yellow \(esc)[0m\n"
          + "\(esc)[38;5;208m256-color orange\(esc)[0m "
          + "\(esc)[38;2;255;128;0mtruecolor\(esc)[0m\n"
          + "carriage\rover\nabc\u{8}\u{8}XY\n"
      )
      .cols(48)
      .id("styles")
      Ansi(
        "Building tern-ui\ncompile 10%\rcompile 60%\rcompile 100%\nlinking\n"
          + "see \(esc)]8;;https://example.com/build\(esc)\\the build log"
          + "\(esc)]8;;\(esc)\\ for details\n"
          + "step 1 done\nstep 2 done\nstep 3 done\nstep 4 done\nstep 5 done\n"
          + "step 6 done\nstep 7 done\nfinished in 4.2s\n"
      )
      .follow()
      .frame(maxHeight: .lines(6))
      .id("follow")
    }
  }

  @Test func `rows`() {
    let esc = "\u{1b}"
    page.expect(screen: "rows") {
      Rows([
        "\(esc)[1mname\(esc)[0m    size", "app.conf  12", "b.log   4096", "c.md     980",
      ])
      .cols(40)
      .id("table")
      Rows(["\(esc)[32mok\(esc)[0m  build passed in 4.2s"]).id("default-width")
    }
  }

  @Test func `math`() {
    page.expect(screen: "math") {
      Text(TextSpan("Some formulas:")).id("intro")
      Math("F_{n} = F_{n-1} + F_{n-2}").display().id("identity")
      Math("\\sum_{k=1}^{n} k^2 = \\frac{n(n+1)(2n+1)}{6}").display(false).id("sum")
      Math("\\begin{aligned} a &= b \\\\ c &= d \\end{aligned}").display().id("aligned")
      Math("\\frac{1").display(false).id("broken")
    }
  }
}
